"""Generate the bundled Mandarin speech. See AUDIO.md for setup and source credits."""

import argparse
import hashlib
import json
import multiprocessing
import os
import re
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import lameenc
import numpy as np
import onnxruntime as ort
import soundfile as sf


ROOT = Path(__file__).resolve().parents[1]
MODEL_BASE = ("https://huggingface.co/csukuangfj/vits-melo-tts-zh_en/resolve/"
              "a0d5c6a264c0ef92d70d8661d8cc502d79627cd6/")
PHONE_MAP_URL = ("https://raw.githubusercontent.com/myshell-ai/MeloTTS/"
                 "209145371cff8fc3bd60d7be902ea69cbdb7965a/melo/text/opencpop-strict.txt")
ASSETS = {
    "model.onnx": (MODEL_BASE + "model.onnx", "bf30582eb1b012250a35b1a4a80e7dfbcf8485e7bb9de0d95efbbeef0e4ad86d"),
    "tokens.txt": (MODEL_BASE + "tokens.txt", "d18664a7e12bd7ea1022ddaf951e534e136815016c5a809d6b64156bffb4369d"),
    "opencpop-strict.txt": (PHONE_MAP_URL, "d66bbb1380a8ebf17d7ace5bf4b459f3728a469eea2aaeae2aeb3969b88223ff"),
}
PUNCTUATION = {"。": ".", "！": "!", "？": "?", "，": ","}
# A small phrase break makes the request clear. The isolated 请 keeps its
# third tone. The greeting uses a gentle falling ending.
SENTENCE_PROSODY = {
    # Keep 点 and 外卖 distinct in this frequently misheard sentence.
    ("jin1", "tian1", "wo3", "men5", "dian3", "wai4", "mai4", "ba5", "。"):
        ("jin1", "tian1", "wo3", "men5", "dian3", "，", "wai4", "mai4", "ba5", "。"),
    ("qing2", "da3", "kai1", "deng1", "。"): ("qing3", "，", "da3", "kai1", "deng1", "。"),
    ("qing2", "wang3", "nan2", "zou3", "。"): ("qing3", "，", "wang3", "nan2", "zou3", "。"),
    ("a1", "yi2", "，", "nin2", "hao3", "！"): ("a1", "yi2", "，", "nin2", "hao3", "。"),
    ("wo2", "ke3", "le5", "，", "xiang3", "he1", "shui3", "。"):
        ("wo2", "ke3", "le5", "。", "，", "xiang3", "he1", "shui3", "。"),
}


def verify_asset(path, digest):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest() == digest


def fetch_asset(target, url, digest):
    if target.is_file() and verify_asset(target, digest):
        return target
    target.parent.mkdir(parents=True, exist_ok=True)
    partial = target.with_suffix(f".{os.getpid()}.part")
    try:
        for attempt in range(3):
            try:
                with urllib.request.urlopen(url, timeout=90) as source, partial.open("wb") as destination:
                    while block := source.read(1024 * 1024):
                        destination.write(block)
                if not verify_asset(partial, digest):
                    raise ValueError(f"Checksum mismatch for {target.name}")
                partial.replace(target)
                return target
            except (TimeoutError, urllib.error.URLError):
                if attempt == 2:
                    raise
                time.sleep(2 ** attempt)
    finally:
        partial.unlink(missing_ok=True)


def prepare_model(directory):
    for name, (url, digest) in ASSETS.items():
        fetch_asset(directory / name, url, digest)


class Voice:
    def __init__(self, directory):
        options = ort.SessionOptions()
        options.intra_op_num_threads = 1
        options.inter_op_num_threads = 1
        options.add_session_config_entry("session.intra_op.allow_spinning", "0")
        self.model = ort.InferenceSession(str(directory / "model.onnx"), options,
                                          providers=["CPUExecutionProvider"])
        meta = self.model.get_modelmeta().custom_metadata_map
        self.rate = int(meta["sample_rate"])
        self.speaker = np.array([int(meta["speaker_id"])], dtype=np.int64)
        self.phones = {}
        for line in (directory / "opencpop-strict.txt").read_text(encoding="utf-8").splitlines():
            syllable, *phones = line.split()
            self.phones[syllable] = phones
        self.vocabulary = {}
        for line in (directory / "tokens.txt").read_text(encoding="utf-8").splitlines():
            phone, number = line.rsplit(maxsplit=1)
            self.vocabulary[phone] = int(number)

    def synthesize(self, syllables, length_scale=1.12):
        phones = ["_"]
        tones = [0]
        for token in syllables:
            if token in PUNCTUATION:
                phones.append(PUNCTUATION[token])
                tones.append(0)
                continue
            match = re.fullmatch(r"([a-zü]+)([1-5])", token)
            if not match:
                raise ValueError(f"Unsupported pinyin token {token!r}")
            syllable, tone = match.group(1).replace("ü", "v"), int(match.group(2))
            rhotic = syllable.endswith("r") and syllable != "er"
            segments = self.phones[syllable[:-1] if rhotic else syllable]
            phones.extend(segments)
            tones.extend([tone] * len(segments))
            if rhotic:
                # Attach the rhotic vowel without the EE onset of an independent ér.
                phones.append("er")
                tones.append(5)
        if syllables[-1] not in PUNCTUATION:
            phones.append(".")
            tones.append(0)
        phones.append("_")
        tones.append(0)
        x = np.zeros((1, len(phones) * 2 + 1), dtype=np.int64)
        x[0, 1::2] = [self.vocabulary[p] for p in phones]
        tone_ids = np.zeros_like(x)
        tone_ids[0, 1::2] = tones
        inputs = {
            "x": x, "tones": tone_ids, "x_lengths": np.array([x.shape[1]], dtype=np.int64),
            "sid": self.speaker,
            "noise_scale": np.array([0.55], dtype=np.float32),
            "noise_scale_w": np.array([0.6], dtype=np.float32),
            "length_scale": np.array([length_scale], dtype=np.float32),
        }
        return self.model.run(["y"], inputs)[0][0, 0]


def encode_mp3(samples, rate, studio=False):
    if samples.size < rate // 8 or not np.isfinite(samples).all():
        raise ValueError("Voice returned incomplete audio")
    peak = float(np.max(np.abs(samples)))
    if peak < 0.001:
        raise ValueError("Voice returned inaudible audio")
    # Room noise in the original recordings can resemble speech in one sample.
    # Look at window energy there and keep margins for quiet consonants.
    if studio:
        window = round(rate * 0.01)
        frames = np.pad(samples, (0, (-samples.size) % window)).reshape(-1, window)
        energy = np.sqrt(np.mean(frames ** 2, axis=1))
        active_frames = np.flatnonzero(energy >= energy.max() * 0.032)
        start = max(0, int(active_frames[0]) * window - round(rate * 0.075))
        stop = min(samples.size, (int(active_frames[-1]) + 1) * window + round(rate * 0.10))
    else:
        edges = np.flatnonzero(np.abs(samples) >= max(peak * 0.007, 0.0001))
        start = max(0, int(edges[0]) - round(rate * 0.055))
        stop = min(samples.size, int(edges[-1]) + 1 + round(rate * 0.095))
    samples = samples[start:stop]
    # Normalize using voiced frames, leaving peak headroom for MP3 encoding.
    active = samples[np.abs(samples) >= peak * 0.025]
    rms = float(np.sqrt(np.mean(active * active)))
    samples = samples * min(0.14 / rms, 0.78 / peak)
    if studio:
        fade = min(round(rate * 0.004), samples.size // 2)
        ramp = np.linspace(0, 1, fade, dtype=samples.dtype)
        samples[:fade] *= ramp
        samples[-fade:] *= ramp[::-1]
    pcm = np.round(samples * 32767).astype("<i2")
    encoder = lameenc.Encoder()
    encoder.set_channels(1)
    encoder.set_in_sample_rate(rate)
    encoder.set_out_sample_rate(32000)
    encoder.set_bit_rate(64)
    encoder.set_quality(2)
    return bytes(encoder.encode(pcm.tobytes()) + encoder.flush())


def start_worker(directory, recording_cache, revision):
    global model_dir, masters, source_revision, voice
    model_dir, masters, source_revision, voice = directory, recording_cache, revision, None


def make_clip(job):
    global voice
    output, syllables, recording = job
    try:
        if recording:
            path = recording["path"]
            url = recording.get("url") or (
                f"https://raw.githubusercontent.com/hugolpz/audio-cmn/{source_revision}/{urllib.parse.quote(path)}"
            )
            original = fetch_asset(masters / path, url, recording["sha256"])
            channels, rate = sf.read(original, dtype="float32", always_2d=True)
            samples = channels.mean(axis=1)
            if "start_seconds" in recording:
                start = round(recording["start_seconds"] * rate)
                end = round(recording["end_seconds"] * rate)
                # A rounded endpoint may be one sample beyond the decoded file.
                if end == len(samples) + 1:
                    end = len(samples)
                if not 0 <= start < end <= len(samples):
                    raise ValueError(f"Invalid excerpt for {path}")
                samples = np.pad(samples[start:end], (round(rate * 0.06), 0))
        else:
            if voice is None:
                voice = Voice(model_dir)
            for attempt in range(4):
                samples = voice.synthesize(syllables)
                if np.isfinite(samples).all() and float(np.max(np.abs(samples))) >= 0.001:
                    break
            rate = voice.rate
        encoded = encode_mp3(samples, rate, studio=recording is not None)
        temporary = output.with_suffix(f".{os.getpid()}.tmp")
        temporary.write_bytes(encoded)
        temporary.replace(output)
    except Exception as error:
        raise RuntimeError(f"Could not generate {output.name} from {syllables}") from error
    return output.stat().st_size


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model-dir", type=Path, required=True, help="Build-time model cache")
    parser.add_argument("--recording-cache", type=Path, help="Native recording cache (default: under model-dir)")
    parser.add_argument("--output", type=Path, default=ROOT / "web" / "audio")
    parser.add_argument("--ids", type=int, nargs="+", help="Regenerate only these card IDs")
    parser.add_argument("--jobs", type=int, default=2, help="Parallel voice instances")
    parser.add_argument("--plan", type=Path, help="Optional plan produced by mandarin_readings.py")
    parser.add_argument("--kind", choices=["word", "sentence"], help="Build a single kind of clip")
    parser.add_argument("--skip-existing", action="store_true", help="Resume a partial build")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    raw = (ROOT / "web" / "cards.js").read_text(encoding="utf-8")
    cards = json.loads(raw.split("=", 1)[1].strip().removesuffix(";"))
    cards = [card for card in cards if card["level"] <= 3]
    if args.ids:
        wanted = set(args.ids)
        cards = [card for card in cards if card["id"] in wanted]
        if len(cards) != len(wanted):
            parser.error("Requested card ID is outside HSK 1–3. Use generate_google_sentence_audio.py for HSK 4.")
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    if args.plan:
        plan = json.loads(args.plan.read_text(encoding="utf-8"))
    else:
        from mandarin_readings import spoken_pinyin
        plan = {
            str(c["id"]): {"word": spoken_pinyin(c["word"], c["pinyin"]),
                           "sentence": spoken_pinyin(c["exampleChinese"], c["examplePinyin"])}
            for c in cards
        }
    kinds = (args.kind,) if args.kind else ("word", "sentence")
    catalog = json.loads(Path(__file__).with_name("human_words.json").read_text(encoding="utf-8"))
    sentence_file = Path(__file__).with_name("human_sentences.json")
    sentences = json.loads(sentence_file.read_text(encoding="utf-8"))["sentences"] if sentence_file.is_file() else {}
    recordings = {"word": catalog["words"], "sentence": sentences}
    jobs = []
    for card in cards:
        number = str(card["id"])
        for kind in kinds:
            output = args.output / f"{card['id']:04d}-{kind}.mp3"
            if args.skip_existing and output.is_file():
                continue
            recording = recordings[kind].get(number)
            text_field, pinyin_field = ("word", "pinyin") if kind == "word" else ("exampleChinese", "examplePinyin")
            # A changed text or reading needs a new recording.
            if recording and (card[text_field], card[pinyin_field]) != (recording["word"], recording["pinyin"]):
                recording = None
            reading = plan[number][kind]
            if kind == "sentence":
                reading = SENTENCE_PROSODY.get(tuple(reading), reading)
            jobs.append((output, reading, recording))
    if not jobs:
        return
    if any(recording is None for _, _, recording in jobs):
        prepare_model(args.model_dir)
    recording_cache = args.recording_cache or args.model_dir / "recordings"
    with ProcessPoolExecutor(max_workers=args.jobs, initializer=start_worker,
                             initargs=(args.model_dir, recording_cache, catalog["revision"]),
                             mp_context=multiprocessing.get_context("spawn")) as pool:
        total = 0
        for count, size in enumerate(pool.map(make_clip, jobs, chunksize=4), 1):
            total += size
            if count % 100 == 0 or count == len(jobs):
                print(f"{count}/{len(jobs)} clips; {total / 1e6:.2f} MB", flush=True)


if __name__ == "__main__":
    main()
