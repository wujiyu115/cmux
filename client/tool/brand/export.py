"""Export PNG masters and iOS launch images from the KiteTerm vector mark.

Requires resvg-py and Pillow. Run tool/sync_app_icons.dart and both splash generators next.
"""
from pathlib import Path
from xml.etree import ElementTree as ET

import resvg_py
from PIL import Image

HERE = Path(__file__).resolve().parent
CLIENT = HERE.parents[1]
ICONS = CLIENT / 'assets/icons'
LAUNCH = CLIENT / 'ios/Runner/Assets.xcassets/LaunchImage.imageset'
ET.register_namespace('', 'http://www.w3.org/2000/svg')
mark = ET.parse(ICONS / 'icon.svg').getroot()
assert mark.attrib['viewBox'] == '0 0 100 100'
paths = ''.join(ET.tostring(child, encoding='unicode') for child in mark)


def export(path, size, scale=1, plate=''):
    offset = 50 * (1 - scale)
    body = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 100 100">
      <defs><linearGradient id="night" x2="100%" y2="100%">
        <stop stop-color="#15233B"/><stop offset="1" stop-color="#0B1220"/>
      </linearGradient></defs>
      {plate}
      <g transform="translate({offset} {offset}) scale({scale})">{paths}</g>
    </svg>'''
    path.write_bytes(resvg_py.svg_to_bytes(svg_string=body))


export(ICONS / 'icon.png', 512)
export(ICONS / 'icon_bg.png', 1024, .76,
       '<rect width="100" height="100" fill="url(#night)"/>')
# Account for the additional 16% inset in Android's adaptive icon XML.
export(ICONS / 'icon_fg.png', 432, .70)
export(HERE / 'android12.png', 1152, 512 / 1152)
export(HERE / 'desktop.png', 1024, .72,
       '<rect x="3" y="3" width="94" height="94" rx="22" '
       'fill="url(#night)" stroke="#294478" stroke-width="1.2"/>')
# Include native-resolution frames for title bars, taskbars and Explorer.
with Image.open(HERE / 'desktop.png') as desktop:
    desktop.save(CLIENT / 'windows/runner/resources/app_icon.ico',
                 sizes=[(n, n) for n in (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)])

# AppKit draws the image in a transparent window and centers it in overlay mode.
canvas = Image.new('RGB', (2760, 1920), '#0B1220')
with Image.open(ICONS / 'icon.png') as source:
    glyph = source.resize((256, 256), Image.Resampling.LANCZOS)
    canvas.paste(glyph, (1252, 832), glyph)
canvas.save(HERE / 'macos-splash.png')

for factor, suffix in enumerate(('', '@2x', '@3x'), start=1):
    export(LAUNCH / f'LaunchImage{suffix}.png', 128 * factor)
