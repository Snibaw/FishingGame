"""Le son du passage en Apex (lib/game/apex_rage.dart), choisi par Romain le 27/12 : trois coups de tambour de guerre qui
se resserrent, puis le grand coup avec un cuivre grave. Mêmes instruments que les musiques.
Usage : python3 tool/make_apex_sound.py  ->  assets/sounds/apex_cri.flac (numpy et ffmpeg)

Le grand coup tombe à HIT secondes : le jeu lance le son d'autant avant le rugissement.
"""
import os
import subprocess

import numpy as np

from make_bubble_sounds import band, drive, fade, hall, mix
from make_music import SR, choir, crash, horn, taiko

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'sounds', 'apex_cri.flac')
HIT = 0.66


def noise_riser(d):
    """Le souffle qui aspire vers l'impact."""
    t = np.arange(int(d * SR)) / SR
    u = t / d
    n = np.random.default_rng(9).standard_normal(len(t))
    return (band(n, 300, 1500) * (1 - u) + band(n, 1500, 7000) * u) * u ** 3 * np.minimum(1, (d - t) / 0.012)


def impact(power):
    """Chute de basse, deux taikos et cymbale."""
    t = np.arange(int(1.1 * SR)) / SR
    sub = drive(np.sin(2 * np.pi * np.cumsum(46 + 150 * np.exp(-t * 13)) / SR), 2.6) * np.exp(-t / 0.3)
    click = band(np.random.default_rng(3).standard_normal(len(t)), 700, 4000) * np.exp(-t / 0.012) * 1.2
    return mix((0, sub * power), (0, click), (0, taiko(46, 2.2) * 0.9), (0.012, taiko(72, 1.1) * 0.55),
               (0, crash(3, 0.55) * 0.4))


def chord(fn, notes, d, v, *a):
    return mix(*[(0, fn(m, d, *a) * v) for m in notes])


hits = (0, 0.24, 0.43)
y = mix(*[(a, taiko(60, 0.9) * (0.75 + 0.12 * i)) for i, a in enumerate(hits)],
        *[(a, horn(38, 0.12, 1.0) * (0.65 + 0.1 * i)) for i, a in enumerate(hits)],
        (0.45, noise_riser(HIT - 0.45) * 0.35), (HIT, impact(1.15)), (HIT, taiko(38, 2.6) * 0.6),
        (HIT, chord(horn, (38, 45, 50), 0.8, 0.5, 0.9)), (HIT + 0.02, chord(choir, (50, 57), 0.7, 0.7, 'o', 0.05)))
y = hall(y, 0.9, 0.22)[:int(2.0 * SR)]
f = np.fft.rfftfreq(len(y), 1 / SR)
y = np.fft.irfft(np.fft.rfft(y) * (f / (f + 40)) * (1 + 0.5 * np.exp(-np.log2((f + 1) / 1800) ** 2)), len(y))
y /= np.abs(y).max()
y = fade(np.tanh(y * 1.5) / np.tanh(1.5), 0.002, 0.35) * 0.95
subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-',
                '-sample_fmt', 's16', '-compression_level', '12', OUT], input=y.astype(np.float32).tobytes(), check=True)
