#!/usr/bin/env python3
"""Makes the app's font files in assets/fonts from the Anek fonts.

    npm install --ignore-scripts @fontsource-variable/anek-malayalam \
        @fontsource-variable/anek-devanagari @fontsource-variable/anek-tamil
    pip install fonttools brotli
    python3 tools/fonts/make_anek_fonts.py node_modules assets/fonts

Every file has width 95. The app asks for weight 300, 400 or 700, and WEIGHTS
says how heavy the letters in that file really are. The files carry the asked
weight as their label, so that phones don't thicken the letters artificially.
Anek is narrower than most fonts, so SIZE makes the letters a little bigger
than the text size asked for, without making the lines taller.
"""
import sys
import tempfile
from pathlib import Path

from fontTools.merge import Merger
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

WIDTH = 95
WEIGHTS = {300: 400, 400: 500, 700: 700}
SIZE = 1.06
LINE_UP, LINE_DOWN = 2035, 830  # of Anek Malayalam, in 2000ths of the text size
STYLES = {300: 'Light', 400: 'Regular', 700: 'Bold'}
# English letters and numbers come from the Malayalam font in every language.
FONTS = {
    'malayalam': ['latin', 'latin-ext', 'malayalam'],
    'devanagari': ['devanagari'],
    'tamil': ['tamil'],
}


def make(modules: Path, script: str, label: int, weight: int, scratch: Path) -> TTFont:
    parts = []
    for subset in FONTS[script]:
        source = modules / f'@fontsource-variable/anek-{script}/files/anek-{script}-{subset}-wdth-normal.woff2'
        font = TTFont(source)
        font.flavor = None
        font = instantiateVariableFont(font, {'wght': weight, 'wdth': WIDTH})
        parts.append(scratch / f'{script}-{subset}-{label}.ttf')
        font.save(parts[-1])
    font = Merger().merge([str(p) for p in parts]) if len(parts) > 1 else TTFont(parts[0])

    # Same line height in every language, or Hindi sits too high in its buttons.
    font['head'].unitsPerEm = round(2000 / SIZE)
    up, down = round(LINE_UP / SIZE), round(LINE_DOWN / SIZE)
    font['hhea'].ascent, font['hhea'].descent, font['hhea'].lineGap = up, -down, 0
    os2 = font['OS/2']
    os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = up, -down, 0
    os2.usWinAscent, os2.usWinDescent = up, down

    family = f'Anek {script.title()}'
    font['OS/2'].usWeightClass = label
    font['OS/2'].usWidthClass = 5
    bold = label == 700
    font['OS/2'].fsSelection = (font['OS/2'].fsSelection & ~0x61) | (0x20 if bold else 0x40)
    font['head'].macStyle = 1 if bold else 0
    for name_id, text in {
        1: family, 2: STYLES[label], 4: f'{family} {STYLES[label]}',
        6: f'Anek{script.title()}-{STYLES[label]}', 16: family, 17: STYLES[label],
    }.items():
        font['name'].setName(text, name_id, 3, 1, 0x409)
    return font


def main() -> None:
    modules, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as scratch:
        for script in FONTS:
            for label, weight in WEIGHTS.items():
                font = make(modules, script, label, weight, Path(scratch))
                font.save(out / f'Anek{script.title()}-{STYLES[label]}.ttf')


if __name__ == '__main__':
    main()
