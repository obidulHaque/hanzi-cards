"""Convert the deck's displayed Mandarin reading to tone-numbered spoken syllables.

Requires pypinyin 0.55.0. The dictionary supplies candidate syllable boundaries
for each Hanzi. The card supplies the reading, including its neutral tones.
"""

import argparse
import json
import re
import unicodedata
from functools import lru_cache
from itertools import groupby
from pathlib import Path

from pypinyin.pinyin_dict import pinyin_dict


PUNCTUATION = {",": "，", ".": "。", "?": "？", "!": "！"}
TONE_MARKS = {"\u0304": 1, "\u0301": 2, "\u030c": 3, "\u0300": 4}

# In a longer chain of lexical third tones, choose the prosodic grouping of
# this deck's sentence. Dots divide constituents; they do not insert silence.
THIRD_TONE_GROUPS = {
    phrase.replace(".", ""): tuple(map(len, phrase.split(".")))
    for phrase in """
    影.很好 请.等五 请.给我 狗.很可 有.几口 我.九点 我.可以 我.有两 我.想买 请写.你
    你.想买.哪本 我.很好 请.洗手 里.有很 午.有两 午.五点 我.也喜 果.给你 你.可以
    口.等你 我.懂你 你.可以走 请.给我两 我.早点 体.很好 手表.很 所以.我 里.很远 请.往左走
    水里.有 种鸟.很 我.给老 法.很好 语.很感 给我.打 给我.讲 里.有好 请.给我讲 脚.有点
    口.有两 我想.了解 口.左转 匹马.跑 里.五百米 我.有点 里.有两 里.有水 小狗.有点
    午.有体 影.挺好 腿.有点 晚.有晚 水果.很 里.可以 你想.选哪 典.很有 几种.语
    你.想怎 只有.努 哪种.水果 好.早点
    """.split()
}


def unpack_tone(syllable):
    decomposed = unicodedata.normalize("NFD", syllable.lower())
    marks = [TONE_MARKS[c] for c in decomposed if c in TONE_MARKS]
    base = unicodedata.normalize("NFC", "".join(c for c in decomposed if c not in TONE_MARKS))
    return base, (marks[0] if marks else 5)


@lru_cache(maxsize=None)
def candidate_readings(hanzi):
    readings = pinyin_dict.get(ord(hanzi), "")
    return {unpack_tone(reading) for reading in readings.split(",") if reading}


def align(hanzi, reading):
    # Slash-separated variants occur on 谁. Its example uses the first reading, shéi.
    source = unicodedata.normalize("NFC", reading).lower().partition("/")[0].strip()
    chunks = [piece for piece in re.split(r"([,.?!])|[\s’'\-]+", source) if piece]

    @lru_cache(maxsize=None)
    def match(char_index, chunk_index, offset):
        if char_index == len(hanzi):
            return (0, ()) if chunk_index == len(chunks) else None
        if chunk_index == len(chunks):
            return None
        char = hanzi[char_index]
        chunk = chunks[chunk_index]
        if chunk in PUNCTUATION:
            if char != PUNCTUATION[chunk]:
                return None
            rest = match(char_index + 1, chunk_index + 1, 0)
            return (rest[0], ((char, char, 0),) + rest[1]) if rest is not None else None

        readings = candidate_readings(char)
        bases = {base for base, tone in readings}
        if char == "儿" and offset:
            bases.add("r")
        best = None
        for base in sorted(bases):
            end = offset + len(base)
            candidate, tone = unpack_tone(chunk[offset:end])
            if candidate != base:
                continue
            at_boundary = end == len(chunk)
            rest = match(char_index + 1, chunk_index + int(at_boundary), 0 if at_boundary else end)
            if rest is None:
                continue
            # If multiple alignments consume all text, prefer the dictionary tone
            # for breaking ties. A neutral or changed tone in the deck is valid.
            cost = rest[0] + int((base, tone) not in readings and base != "r")
            if best is None or cost < best[0]:
                best = cost, ((char, base, tone),) + rest[1]
        return best

    result = match(0, 0, 0)
    if result is None:
        raise ValueError(f"Mandarin reading does not align with the text: {hanzi!r}, {reading!r}")
    return result[1]


def spoken_pinyin(hanzi, reading):
    """Return syllables with tone 1–5 (5 = neutral), and original punctuation."""
    syllables = []
    for char, base, tone in align(hanzi, reading):
        if base == "r":
            syllables[-1][1] += "r"  # 哪儿 nǎr vs. 女儿 nǚ'ér
        else:
            syllables.append([char, base, tone])

    # The source already marks the sandhi for 一 and 不. Apply only third-tone
    # sandhi here. Punctuation and other tones break the run automatically.
    for is_third, run in groupby(syllables, key=lambda item: item[2] == 3):
        if not is_third:
            continue
        members = list(run)
        chars = "".join(item[0] for item in members)
        start = 0
        for length in THIRD_TONE_GROUPS.get(chars, (len(members),)):
            for member in members[start : start + length - 1]:
                member[2] = 2
            start += length
    return [base + str(tone) if tone else base for _, base, tone in syllables]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="Destination JSON with pronunciations keyed by card ID")
    args = parser.parse_args()
    deck_file = Path(__file__).resolve().parents[1] / "web" / "cards.js"
    source = deck_file.read_text(encoding="utf-8")
    deck = json.loads(source.partition("=")[2].strip().removesuffix(";"))
    result = {
        str(card["id"]): {
            "word": spoken_pinyin(card["word"], card["pinyin"]),
            "sentence": spoken_pinyin(card["exampleChinese"], card["examplePinyin"]),
        }
        for card in deck
    }
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
