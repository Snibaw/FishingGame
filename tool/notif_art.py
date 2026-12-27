"""Les images des notifications Android (android/…/Push.kt), à relancer depuis la racine du dépôt.

La petite icône vient de tool/notif/icone.png (blanc sur transparent) : la remplacer suffit pour en changer.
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


def captain(d=192):
    """Le portrait du capitaine, pour les messages de Snibaw et ceux du jeu."""
    im = Image.open('assets/sprites/sailors/marin_capitaine.webp').convert('RGBA')
    side = im.width + 24
    face = im.crop((-12, 0, im.width + 12, side)).resize((d, d), Image.LANCZOS)
    out = gradient(d, d, (0xD9, 0xF6, 0xFB), (0x7F, 0xCB, 0xE0))
    out.alpha_composite(face)
    out.save(f'{NODPI}/ic_capitaine.webp', lossless=True)


# Les grandes images, propres à chaque cas, montrées quand la notification est dépliée.

def sprite(path, width):
    im = Image.open(f'assets/{path}.webp').convert('RGBA')
    return im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)


def scene():
    """Le ciel et l'eau, 644 × 322 (le format 2:1 d'une notification dépliée)."""
    sky = Image.open('assets/sprites/bg_surface.webp').convert('RGBA').resize((644, 644), Image.LANCZOS)
    return sky.crop((0, 200, 644, 522))


def water(im, y):
    im.alpha_composite(gradient(644, 322 - y, (0x3F, 0xA9, 0xCF), (0x0B, 0x4A, 0x70)), (0, y))


def invitation():
    """La porte de la coop. Celui qui invite est ajouté à gauche par le jeu (Push.kt)."""
    im = scene()
    water(im, 236)
    im.alpha_composite(sprite('sprites/coop/porte_corail', 296), (174, 6))
    # La place à prendre, en face.
    d = 132
    seat = Image.open(f'{NODPI}/visage_classique.webp').convert('L').convert('RGBA').resize((d, d), Image.LANCZOS)
    mask = Image.new('L', (d * 4, d * 4), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, d * 4 - 1, d * 4 - 1), fill=190)
    seat.putalpha(mask.resize((d, d), Image.LANCZOS))
    im.alpha_composite(seat, (488, 128))
    ring = Image.new('RGBA', (d * 4, d * 4), (0, 0, 0, 0))
    for a in range(0, 360, 24):
        ImageDraw.Draw(ring).arc((0, 0, d * 4 - 1, d * 4 - 1), a, a + 14, fill='white', width=24)
    im.alpha_composite(ring.resize((d, d), Image.LANCZOS), (488, 128))
    im.convert('RGB').save(f'{NODPI}/notif_porte.webp', lossless=True)


def port():
    """Le bateau rentré, avec le coffre et les pièces."""
    im = scene()
    water(im, 220)
    im.alpha_composite(sprite('sprites/boat', 416), (108, 28))
    im.alpha_composite(sprite('ui/icons/chest', 124), (472, 176))
    im.alpha_composite(sprite('ui/icons/coin', 76), (52, 192))
    im.convert('RGB').save(f'{NODPI}/notif_port.webp', lossless=True)


icon()
portraits()
captain()
invitation()
port()
