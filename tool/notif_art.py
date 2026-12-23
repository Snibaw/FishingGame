"""Les images des notifications Android (android/…/Push.kt), à relancer depuis la racine du dépôt.

La petite icône vient de tool/notif/icone.png (blanc sur transparent), le logo rond de tool/notif/logo.png :
les remplacer suffit pour en changer.
Les portraits reprennent le cadrage de lib/ui/portrait.dart : à relancer quand un skin de marin arrive.
"""
import re
from PIL import Image, ImageDraw

RES = 'android/app/src/main/res'
NODPI = f'{RES}/drawable-nodpi'


def icon():
    src = Image.open('tool/notif/icone.png').convert('RGBA')
    for name, px in [('mdpi', 24), ('hdpi', 36), ('xhdpi', 48), ('xxhdpi', 72), ('xxxhdpi', 96)]:
        out = Image.new('RGBA', (px, px), (255, 255, 255, 0))
        out.putalpha(src.resize((px, px), Image.LANCZOS).getchannel('A'))
        out.save(f'{RES}/drawable-{name}/ic_notif.png')


def gradient(w, h, top, bottom):
    line = Image.new('RGBA', (1, h))
    for y in range(h):
        line.putpixel((0, y), tuple(round(a + (b - a) * y / (h - 1)) for a, b in zip(top, bottom)) + (255,))
    return line.resize((w, h))


def portraits(d=192):
    bodies = {m[0]: [float(v) for v in m[1:]] for m in re.findall(
        r"'(\w+)': \(Rect\.fromLTRB\((\d+), (\d+), \d+, \d+\), Size\((\d+), (\d+)\)\)", open('lib/game/boat_painter.dart').read())}
    faces = {m[0]: [float(v) for v in m[1:]] for m in re.findall(
        r"'(\w+)': \((\d+), (\d+), (\d+)\),", open('lib/ui/portrait.dart').read())}
    for name, (left, top, fw, fh) in bodies.items():
        x, y, side = faces.get(name, (60, 48, 114))
        image = Image.open(f'assets/sprites/persos/{name}.webp').convert('RGBA').resize((int(fw), int(fh)), Image.LANCZOS)
        box = (left + x - side / 2, top + y - side / 2, left + x + side / 2, top + y + side / 2)
        face = image.transform((d, d), Image.EXTENT, box, Image.BICUBIC)
        out = gradient(d, d, (0xD9, 0xF6, 0xFB), (0x7F, 0xCB, 0xE0))
        out.alpha_composite(face)
        out.save(f'{NODPI}/visage_{name.lower()}.webp', lossless=True)


def logo(d=192):
    """L'icône du jeu en rond, pour les notifications sans visage ni fanion."""
    im = Image.open('tool/notif/logo.png').convert('RGBA').resize((d, d), Image.LANCZOS)
    mask = Image.new('L', (d * 4, d * 4), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, d * 4 - 1, d * 4 - 1), fill=255)
    im.putalpha(mask.resize((d, d), Image.LANCZOS))
    im.save(f'{NODPI}/ic_jeu.png')


icon()
portraits()
logo()
