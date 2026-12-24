"""La bande-son de la bulle des boss (synthèse, donc libre de droits).
Usage : python3 tool/make_bubble_sounds.py  ->  assets/sounds/bulle_*.flac (numpy et ffmpeg)

Chaque fichier se remplace à la main sans toucher au jeu, tant que son nom et sa durée restent les mêmes :
- bulle_monte_0..5 : l'attente de la coque suivante (grondement qui monte, trois battements). Elle dure STEP[i] et
  ne dépend jamais du rang qu'on aura.
- bulle_monte_6 : la dernière charge, à l'Abyssal seulement, qui finit sur un silence.
- bulle_casse_1..6 : la coque craque, l'accord monte d'un cran.
- bulle_fin_0..6 : l'explosion et la fanfare, de plus en plus riche.
La fanfare reprend les instruments et le thème de quatre notes des musiques du jeu (make_music.py).
"""
import os
import subprocess

import numpy as np

from make_music import SR, bell, brass, drum, hz, pad

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'sounds')
# Les mêmes durées que dans le jeu (lib/game/prize.dart).
STEP = [1.0, 1.2, 1.45, 1.75, 2.1, 2.5]
BEATS = [0.42, 0.66, 0.86]
# L'accord monte d'un cran à chaque rang (ré majeur : ré, fa#, la, si, ré, mi).
ROOTS = [None, 62, 66, 69, 71, 74, 78]
rng = np.random.default_rng(41)


def t(d):
    return np.arange(int(d * SR)) / SR


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (lo / (f + 1e-6)) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def noise(n):
    return rng.standard_normal(n)


def drive(x, k):
    """Saturation : ajoute aux graves les harmoniques qu'un haut-parleur de téléphone sait rendre."""
    return np.tanh(x * k) / np.tanh(k)


def mix(*parts, length=None):
    n = int(length * SR) if length else max(int(at * SR) + len(x) for at, x in parts)
    y = np.zeros(n)
    for at, x in parts:
        i = int(at * SR)
        if i < n:
            y[i:i + len(x)] += x[:n - i]
    return y


def fade(x, a=0.004, r=0.03):
    na, nr = int(a * SR), int(r * SR)
    x[:na] *= np.linspace(0, 1, na)
    x[-nr:] *= np.linspace(1, 0, nr)
    return x


def hall(x, seconds=1.4, wet=0.25):
    """Un peu de salle, comme les musiques."""
    u = t(seconds)
    ir = band(noise(len(u)) * np.exp(-u * 6 / seconds), 250, 3500)
    ir /= np.sqrt(np.sum(ir ** 2))
    n = len(x) + len(u)
    y = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)
    y *= wet
    y[:len(x)] += x
    return y


def heart(weight):
    """Battement « bou-doum » : plus lourd à chaque coque."""
    def one(f0, v):
        u = t(0.32)
        f = 52 + (f0 - 52) * np.exp(-u * 26)
        y = drive(np.sin(2 * np.pi * np.cumsum(f) / SR), 3.0) * np.exp(-u / (0.07 + 0.012 * weight))
        click = band(noise(len(u)), 700, 2200) * np.exp(-u / 0.006) * 0.35
        return (y + click) * v
    return mix((0, one(170 - weight * 9, 0.75)), (0.12 + weight * 0.008, one(135 - weight * 8, 1.0)))


def rumble(d, step, last=False):
    """Grondement grave qui monte, avec ses harmoniques, et un souffle qui s'ouvre."""
    u = t(d)
    p = u / d
    f0 = 46 * 2 ** (step * 2 / 12)
    f = f0 * 2 ** (p ** 1.6 * 5 / 12)
    ph = 2 * np.pi * np.cumsum(f) / SR
    low = drive(sum(np.sin(k * ph + k * k) / k for k in range(1, 7)), 1.8)
    low *= 0.8 + 0.2 * np.sin(2 * np.pi * np.cumsum(5 + 11 * p ** 2) / SR)  # tremblement qui s'accélère
    breath = noise(len(u))
    breath = band(breath, 250, 900) * (1 - p) + band(breath, 900, 3600) * p
    whine = np.sin(2 * np.pi * np.cumsum(f * 8 * (1 + 0.012 * np.sin(2 * np.pi * 7 * u))) / SR)
    # Une voix médium (trois et quatre octaves au-dessus) : c'est elle qu'un téléphone fait entendre.
    mid = drive(np.sin(8 * ph) + 0.7 * np.sin(12 * ph + 1), 1.6) * (0.75 + 0.25 * np.sin(2 * np.pi * np.cumsum(5 + 11 * p ** 2) / SR))
    swell = 0.3 + 0.7 * p ** 2
    return (low * 0.34 + mid * 0.2 + breath * (0.14 + 0.4 * p ** 3) + whine * 0.17 * p ** 2) * swell * (0.55 + 0.09 * step)


def build(step):
    d = STEP[step]
    parts = [(0, rumble(d, step))]
    for n, b in enumerate(BEATS):
        parts.append((b * d, heart(step) * (0.65 + 0.15 * n + 0.04 * step)))
    return fade(mix(*parts, length=d), 0.03, 0.025)


def last_charge():
    d = 1.2
    y = rumble(d - 0.28, 6)
    parts = [(0, y)] + [(a, heart(6) * v) for a, v in ((0.02, 0.8), (0.3, 0.9), (0.52, 1.0), (0.7, 1.1))]
    return fade(mix(*parts, length=d - 0.24), 0.02, 0.015)  # puis plus rien


def snap():
    """Le craquement : sec, puis des éclats de verre."""
    u = t(0.09)
    hit = band(noise(len(u)), 900, 7000) * np.exp(-u / 0.011) * 3.2
    parts = [(0, hit), (0.024, hit[::1] * 0.55), (0.05, hit * 0.3)]
    for _ in range(26):
        v = t(0.07)
        f = rng.uniform(2200, 7600)
        parts.append((rng.uniform(0.02, 0.3), np.sin(2 * np.pi * f * v) * np.exp(-v / 0.012) * rng.uniform(0.08, 0.3)))
    return mix(*parts)


def chord(root, d, v, bright=1.0):
    return mix((0, bell(root, d, v)), (0.012, bell(root + 7, d, v * 0.7)), (0.024, bell(root + 12, d, v * 0.55)),
               (0, brass(root - 12, d * 0.5, v * bright)))


def shell(rank):
    u = t(0.5)
    thump = drive(np.sin(2 * np.pi * np.cumsum(55 + 150 * np.exp(-u * 18)) / SR), 2.6) * np.exp(-u / 0.11)
    y = mix((0, snap() * (0.55 + 0.07 * rank)), (0, thump * (0.55 + 0.08 * rank)),
            (0.035, chord(ROOTS[rank], 0.35, 0.3 + 0.03 * rank)[:int(1.3 * SR)]))
    return fade(y, 0.001, 0.2)


def boom(power):
    """Impact grave : chute de basse, fracas, et ses harmoniques."""
    u = t(0.7 + 0.2 * power)
    sub = drive(np.sin(2 * np.pi * np.cumsum(38 + 170 * np.exp(-u * 11)) / SR), 2.2 + 0.3 * power) * np.exp(-u / (0.2 + 0.05 * power))
    crash = band(noise(len(u)), 180, 2500) * np.exp(-u / 0.12) * 0.9
    air = band(noise(len(u)), 3000, 9000) * np.exp(-u / (0.18 + 0.07 * power)) * 0.3
    return sub + crash + air


def motif(root, beat, v, inst=brass):
    """Le thème des musiques : quatre notes (sol, la, do, si), ici posées sur [root], avec la dernière tenue."""
    notes = [(0, 0, 1), (2, 1, 0.5), (5, 1.5, 1.5), (4, 3, 2.2)]
    return mix(*[(at * beat, inst(root + i, d * beat, v)) for i, at, d in notes])


def roll(d, v):
    """Roulement de timbales qui enfle."""
    parts, at = [], 0.0
    while at < d:
        parts.append((at, drum(150, 85, 0.07, v * (0.3 + 0.7 * at / d), 0.3, int(at * 100))))
        at += 0.055
    return mix(*parts)


def sparkle(start, d, count, v):
    parts = []
    for _ in range(count):
        m = int(rng.choice([86, 90, 93, 98, 102]))
        parts.append((start + rng.uniform(0, d), bell(m, 0.05, v * rng.uniform(0.4, 1))[:int(0.45 * SR)] * np.linspace(1, 0, int(0.45 * SR))))
    return mix(*parts)


def final(rank):
    parts = [(0, boom(rank) * (0.6 + 0.07 * rank)), (0, snap() * 0.7)]
    if rank == 0:
        parts += [(0.1, bell(74, 0.3, 0.35)), (0.24, bell(78, 0.4, 0.35))]
    elif rank == 1:
        parts += [(0.1 + 0.12 * i, bell(m, 0.4, 0.4)) for i, m in enumerate((74, 78, 81))]
    elif rank == 2:
        parts += [(0.1 + 0.09 * i, bell(m, 0.5, 0.38)) for i, m in enumerate((74, 78, 81, 86))]
        parts += [(0.46, chord(74, 0.7, 0.35))]
    elif rank == 3:
        parts += [(0.15, motif(62, 0.2, 0.42)), (0.15, motif(74, 0.2, 0.22, bell)),
                  (0.75, chord(66, 0.8, 0.3)), (0.15, sparkle(0.6, 0.6, 10, 0.12))]
    else:
        beat = 0.21
        parts += [(0.18, motif(62, beat, 0.5)), (0.18, motif(74, beat, 0.26, bell)),
                  (0.18, drum(120, 55, 0.25, 0.7)), (0.18 + beat * 1.5, drum(120, 55, 0.25, 0.7))]
        top = 0.18 + beat * 5.4
        if rank >= 5:  # le thème reprend plus haut, sur un roulement
            parts += [(top - 0.55, roll(0.55, 0.45)), (top, boom(3) * 0.55), (top, motif(69, beat, 0.45)),
                      (top, motif(81, beat, 0.22, bell))]
            top += beat * 4.6
        end = [62, 66, 69, 74] + ([78, 81] if rank >= 5 else [])
        parts += [(top, brass(m - 12 if m < 66 else m, 0.8, 0.28)) for m in end]
        parts += [(top, pad(m, 1.0, 0.35, 7, 0.05, 0.35)) for m in end]
        parts += [(0.3, sparkle(0, top, 14 + 8 * (rank - 4), 0.13))]
    if rank == 6:
        # L'Abyssal seul : un grand gong, un second tonnerre, puis une cascade de cloches et un chœur.
        u = t(3.4)
        gong = sum(a * np.sin(2 * np.pi * f * u + 2 * np.sin(2 * np.pi * f * 1.41 * u) * np.exp(-u)) * np.exp(-u * k)
                   for f, a, k in ((98, 1, 0.9), (147, 0.7, 1.1), (233, 0.45, 1.5), (370, 0.3, 2.2)))
        end = 0.18 + 0.21 * 10 + 0.3
        parts += [(0.02, drive(gong / 2.2, 1.6) * 0.55), (end, boom(5) * 0.8), (end, snap() * 0.6)]
        parts += [(end + 0.07 * i, bell(m, 0.6, 0.3)) for i, m in enumerate((98, 93, 90, 86, 81, 78, 74, 78, 81, 86, 90, 93, 98))]
        parts += [(end + 0.1, pad(m, 1.6, 0.5, 9, 0.15, 0.5)) for m in (50, 62, 69, 74, 78, 81)]
        parts += [(end + 0.1, motif(74, 0.24, 0.45)), (end, sparkle(0.2, 2.0, 40, 0.14))]
    y = hall(mix(*parts), 1.0 + 0.15 * rank, 0.22)
    keep = [1.0, 1.3, 1.9, 2.6, 3.0, 4.0, 5.8][rank]
    return fade(y[:int(keep * SR)], 0.001, keep * 0.25)


def save(name, x, peak):
    x = drive(x / (np.max(np.abs(x)) + 1e-9), 1.3) * peak
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-f', 's16le', '-ar', str(SR), '-ac', '1', '-i', '-', '-ar', '22050',
                    '-compression_level', '12', os.path.join(OUT, name + '.flac')],
                   input=(x * 32767).astype('<i2').tobytes(), check=True)


if __name__ == '__main__':
    # La crête monte avec l'attente : le premier grondement est discret, l'explosion d'un Abyssal est à fond.
    for i in range(6):
        save('bulle_monte_%d' % i, build(i), 0.55 + 0.06 * i)
    save('bulle_monte_6', last_charge(), 0.92)
    for r in range(1, 7):
        save('bulle_casse_%d' % r, shell(r), 0.68 + 0.04 * r)
    for r in range(7):
        save('bulle_fin_%d' % r, final(r), 0.74 + 0.04 * r)
