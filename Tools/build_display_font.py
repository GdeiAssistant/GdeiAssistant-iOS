#!/usr/bin/env python3
"""Build the display font that the app bundles for titles and key numbers.

Usage: python3 Tools/build_display_font.py <NotoSerifSC[wght].ttf>   (needs fonttools)

iOS draws Chinese in a sans face when an app asks for the system serif design, so the app carries
Noto Serif SC Black. The subset holds every GB 2312 character, which covers names and course titles,
plus every character in the app's own strings and kana. Anything else, such as Hangul, falls back to
the system font.
"""

import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

RESOURCES = Path(__file__).resolve().parent.parent / "GdeiAssistant-iOS/Resources"


def characters():
    chars = {chr(code) for code in range(0x20, 0x7F)} | set("·—–…“”‘’《》〈〉「」『』【】、。，；：？！（）％￥¥～")
    chars |= {chr(code) for code in range(0x3041, 0x30FF)}
    for high in range(0xB0, 0xF8):
        for low in range(0xA1, 0xFF):
            try:
                chars.add(bytes((high, low)).decode("gb2312"))
            except UnicodeDecodeError:
                pass
    for strings in RESOURCES.glob("*.lproj/Localizable.strings"):
        chars |= set(strings.read_text(encoding="utf-8"))
    return {char for char in chars if char.isprintable()}


def main():
    font = instancer.instantiateVariableFont(TTFont(sys.argv[1]), {"wght": 900}, updateFontNames=True)
    options = subset.Options()
    options.layout_features = ["kern", "tnum", "lnum", "pnum", "palt", "locl", "ccmp"]
    options.name_IDs = [0, 1, 2, 3, 4, 5, 6, 13, 14, 16, 17]
    options.hinting = False
    options.notdef_outline = True
    subsetter = subset.Subsetter(options)
    subsetter.populate(text="".join(sorted(characters())))
    subsetter.subset(font)
    target = RESOURCES / "NotoSerifSC-Black.ttf"
    font.save(target)
    names = {record.nameID: str(record) for record in font["name"].names}
    print(f"{names[6]}: {len(font.getBestCmap())} characters, {target.stat().st_size / 1024 / 1024:.1f} MB")


if __name__ == "__main__":
    main()
