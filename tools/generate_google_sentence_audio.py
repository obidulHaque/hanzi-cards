"""Build offline Mandarin clips from the card text with Google Translate.

By default, refresh example sentences. To build words and sentences for
HSK 4, run this script with --level 4 --kind both.
"""

import argparse
import io
import json
import os
import random
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from threading import Lock


ROOT = Path(__file__).resolve().parents[1]
SOURCES = Path(__file__).with_name("google-recordings")
PRAAT_LOCK = Lock()
USER_AGENT = "HanziCards/1.0 (Mandarin study flashcards)"


# Google reads a character without its sentence context. Supply a homophone
# with the same initial, final and lexical tone for ambiguous isolated words.
WORD_SPEECH = {
    ("背", "bēi"): "杯",
    ("重", "chóng"): "虫",
    ("重", "zhòng"): "众",
    ("待", "dāi"): "呆",
    ("倒", "dào"): "到",
    ("干", "gān"): "甘",
    ("空", "kòng"): "控",
    ("量", "liáng"): "粮",
    ("弹", "tán"): "谈",
    ("为", "wéi"): "围",
    ("血", "xiě"): "写",
    ("种", "zhòng"): "众",
    ("数", "shù"): "树",
    ("值得", "zhídé"): "值德",
}


def speech_text(card, kind):
    if kind == "sentence":
        return card["exampleChinese"]
    return WORD_SPEECH.get((card["word"], card.get("pinyin")), card["word"])


def audio_data(card, kind, retries):
    # The isolated 着 is read zhe. In 着火 the first syllable is zháo.
    # This verified 24 kHz MP3 has a quiet boundary after 20 complete
    # 192-byte frames (480 ms). Keep the initial syllable without re-encoding.
    reading = (card["word"], card.get("pinyin"))
    if kind == "word" and reading == ("着", "zháo"):
        return (SOURCES / "zhao-huo.mp3").read_bytes()[:20 * 192]
    if reading == ("嗯", "ǹg") and (kind == "word" or card["exampleChinese"] == "嗯，好的，我知道了。"):
        with PRAAT_LOCK:
            return falling_ng((SOURCES / f"ng-{kind}.mp3").read_bytes())
    return fetch_google(speech_text(card, kind), retries)


def falling_ng(data):
    # Google uses a rising 嗯 in these two recordings. Resynthesize its pitch
    # contour with Praat, keeping the speaker, syllable and timing of the take.
    import parselmouth
    from parselmouth.praat import call
    import soundfile as sf

    samples, rate = sf.read(io.BytesIO(data))
    # Both files have a quiet interval at 650 ms, after the full nasal.
    end = round(rate * 0.65)
    sound = parselmouth.Sound(samples[:end], rate)
    manipulation = call(sound, "To Manipulation", 0.01, 75, 500)
    tier = call(manipulation, "Extract pitch tier")
    first = call(tier, "Get time from index", 1)
    last = call(tier, "Get time from index", call(tier, "Get number of points"))
    call(tier, "Remove points between", 0, sound.duration)
    for position, hz in [(0, 345), (.14, 350), (.30, 337), (.48, 308), (.65, 253), (.81, 195), (1, 165)]:
        call(tier, "Add point", first + position * (last - first), hz)
    call([tier, manipulation], "Replace pitch tier")
    samples[:end] = call(manipulation, "Get resynthesis (overlap-add)").values[0]
    target = io.BytesIO()
    sf.write(target, samples, rate, format="MP3", subtype="MPEG_LAYER_III",
             bitrate_mode="CONSTANT", compression_level=.6)
    return target.getvalue()


def google_url(text):
    query = urllib.parse.urlencode(
        {
            "ie": "UTF-8",
            "client": "tw-ob",
            "tl": "zh-CN",
            "q": text,
            "textlen": len(text),
            "total": 1,
            "idx": 0,
        }
    )
    return f"https://translate.google.com/translate_tts?{query}"


def fetch_google(text, retries):
    request = urllib.request.Request(
        google_url(text),
        headers={"User-Agent": USER_AGENT, "Accept": "audio/mpeg,*/*;q=0.8"},
    )
    for attempt in range(retries):
        try:
            with urllib.request.urlopen(request, timeout=45) as response:
                data = response.read()
                content_type = response.headers.get_content_type()
            if content_type != "audio/mpeg" or len(data) < 1000:
                raise ValueError(f"Unexpected Google response {content_type!r} ({len(data)} bytes)")
            return data
        except (OSError, ValueError):
            if attempt + 1 == retries:
                raise
            time.sleep((2**attempt) * 0.5 + random.random() * 0.25)


def download_clip(card, output, retries=5, kind="sentence"):
    data = audio_data(card, kind, retries)
    destination = output / f"{card['id']:04d}-{kind}.mp3"
    temporary = destination.with_suffix(f".{os.getpid()}.tmp")
    try:
        temporary.write_bytes(data)
        temporary.replace(destination)
    finally:
        temporary.unlink(missing_ok=True)
    return destination, len(data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "web" / "audio")
    parser.add_argument("--ids", type=int, nargs="+", help="Download only these card IDs")
    parser.add_argument("--level", type=int, help="Download only this HSK level")
    parser.add_argument("--kind", choices=("word", "sentence", "both"), default="sentence")
    parser.add_argument("--jobs", type=int, default=4, help="Concurrent Google requests")
    parser.add_argument("--skip-existing", action="store_true")
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be at least 1")

    source = (ROOT / "web" / "cards.js").read_text(encoding="utf-8")
    cards = json.loads(source.split("=", 1)[1].strip().removesuffix(";"))
    if args.ids:
        wanted = set(args.ids)
        cards = [card for card in cards if card["id"] in wanted]
        if len(cards) != len(wanted):
            parser.error("Requested card ID not found")
    if args.level is not None:
        cards = [card for card in cards if card["level"] == args.level]
        if not cards:
            parser.error("No selected cards match the requested level")
    args.output.mkdir(parents=True, exist_ok=True)
    kinds = ("word", "sentence") if args.kind == "both" else (args.kind,)
    clips = [(card, kind) for card in cards for kind in kinds
             if not args.skip_existing or not (args.output / f"{card['id']:04d}-{kind}.mp3").is_file()]
    if not clips:
        print("No clips need downloading.")
        return

    total_bytes = 0
    failures = []
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        jobs = {pool.submit(download_clip, card, args.output, kind=kind): f"{card['id']:04d}-{kind}"
                for card, kind in clips}
        for index, future in enumerate(as_completed(jobs), 1):
            name = jobs[future]
            try:
                _, size = future.result()
                total_bytes += size
                print(f"{index}/{len(clips)} {name} {size / 1000:.1f} KB", flush=True)
            except Exception as error:
                failures.append((name, str(error)))
                print(f"FAILED {name}: {error}", flush=True)
    if failures:
        raise SystemExit("Google audio download failures: " + repr(failures))
    print(f"Downloaded {len(clips)} Google clips ({total_bytes / 1e6:.2f} MB).")


if __name__ == "__main__":
    main()
