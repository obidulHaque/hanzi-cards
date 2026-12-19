"""Download consistent Mandarin example-sentence audio from Google Translate's voice.

The card text is sent as Chinese text, so pronunciation does not depend on a
separate pinyin-to-phoneme conversion. The endpoint returns a small MP3 clip
for each sentence and is used only for the bundled sentence recordings.
"""

import argparse
import json
import os
import random
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
USER_AGENT = "HanziCards/1.0 (Mandarin study flashcards)"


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


def download_clip(card, output, retries=5):
    destination = output / f"{card['id']:04d}-sentence.mp3"
    temporary = destination.with_suffix(f".{os.getpid()}.tmp")
    request = urllib.request.Request(
        google_url(card["exampleChinese"]),
        headers={"User-Agent": USER_AGENT, "Accept": "audio/mpeg,*/*;q=0.8"},
    )
    last_error = None
    try:
        for attempt in range(retries):
            try:
                with urllib.request.urlopen(request, timeout=45) as response:
                    data = response.read()
                    content_type = response.headers.get_content_type()
                if content_type != "audio/mpeg" or len(data) < 1000:
                    raise ValueError(
                        f"unexpected Google response {content_type!r} ({len(data)} bytes)"
                    )
                temporary.write_bytes(data)
                temporary.replace(destination)
                return destination, len(data)
            except (OSError, urllib.error.URLError, ValueError) as error:
                last_error = error
                if attempt + 1 == retries:
                    raise
                time.sleep((2**attempt) * 0.5 + random.random() * 0.25)
    finally:
        temporary.unlink(missing_ok=True)
    raise RuntimeError(last_error)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "web" / "audio")
    parser.add_argument("--ids", type=int, nargs="+", help="Download only these card IDs")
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
    args.output.mkdir(parents=True, exist_ok=True)
    if args.skip_existing:
        cards = [
            card
            for card in cards
            if not (args.output / f"{card['id']:04d}-sentence.mp3").is_file()
        ]
    if not cards:
        print("No sentence clips need downloading.")
        return

    total_bytes = 0
    failures = []
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        jobs = {pool.submit(download_clip, card, args.output): card for card in cards}
        for index, future in enumerate(as_completed(jobs), 1):
            card = jobs[future]
            try:
                _, size = future.result()
                total_bytes += size
                print(f"{index}/{len(cards)} {card['id']:04d} {size / 1000:.1f} KB", flush=True)
            except Exception as error:
                failures.append((card["id"], str(error)))
                print(f"FAILED {card['id']:04d}: {error}", flush=True)
    if failures:
        raise SystemExit("Google sentence download failures: " + repr(failures))
    print(f"Downloaded {len(cards)} Google sentence clips ({total_bytes / 1e6:.2f} MB).")


if __name__ == "__main__":
    main()
