"""Fabrique les musiques du jeu (assets/music/*.ogg). Tout est synthétisé ici : aucun son extérieur, aucun droit à payer.

Usage : python3 tool/make_music.py [dossier] [morceau…]   (numpy et ffmpeg nécessaires)

Un même petit thème de quatre notes traverse tous les morceaux, joué autrement dans chaque monde.
Chaque morceau est une boucle parfaite : les notes et la réverbération qui dépassent la fin reviennent au début.
"""
import os
import subprocess
import sys
from functools import lru_cache

import numpy as np

SR = 32000


class Song:
    def __init__(self, bpm, bars, beats=4, seed=1):
        self.spb = 60 / bpm
        self.bars, self.beats = bars, beats
        self.n = int(round(bars * beats * self.spb * SR))
        self.dry = np.zeros((2, self.n))
        self.wet = np.zeros((2, self.n))
        self.rng = np.random.default_rng(seed)

    def add(self, beat, y, vol=1.0, pan=0.0, send=0.3):
        """Pose un son (mono) au temps voulu, en rebouclant ce qui dépasse."""
        start = int(beat * self.spb * SR) % self.n
        while len(y) > 0:
            k = min(len(y), self.n - start)
            for ch, g in ((0, np.cos((pan + 1) * np.pi / 4)), (1, np.sin((pan + 1) * np.pi / 4))):
                self.dry[ch, start:start + k] += y[:k] * vol * g
                self.wet[ch, start:start + k] += y[:k] * vol * g * send
            y, start = y[k:], 0

    def reverb(self, seconds, bright):
        """Salle artificielle : bruit qui s'éteint, filtré, appliqué en convolution circulaire."""
        m = min(self.n, int(seconds * SR))
        t = np.arange(m) / SR
        out = np.zeros_like(self.wet)
        for ch in range(2):
            ir = self.rng.standard_normal(m) * np.exp(-t * 6.0 / seconds) * np.minimum(1, t / 0.02)
            spec = np.fft.rfft(ir, self.n)
            f = np.fft.rfftfreq(self.n, 1 / SR)
            spec *= 1 / (1 + (f / bright) ** 2) * (f / (f + 180))
            spec /= np.sqrt(np.mean(np.abs(spec) ** 2)) + 1e-9
            out[ch] = np.fft.irfft(np.fft.rfft(self.wet[ch]) * spec, self.n)
        return out

    def render(self, seconds=2.8, bright=2600, wet=0.9, level=-17.0):
        x = self.dry + self.reverb(seconds, bright) * wet
        # Coupe les grondements inutiles et adoucit les aigus (petits haut-parleurs de téléphone).
        f = np.fft.rfftfreq(self.n, 1 / SR)
        eq = (f / (f + 35)) * 1 / (1 + (f / 9500) ** 4)
        x = np.stack([np.fft.irfft(np.fft.rfft(c) * eq, self.n) for c in x])
        x *= 10 ** (level / 20) / np.sqrt(np.mean(x ** 2))
        return np.tanh(x * 1.1) / 1.1


def hz(m):
    return 440 * 2 ** ((m - 69) / 12)


def tail(dur, extra):
    return np.arange(int((dur + extra) * SR)) / SR


def release(t, dur, rel):
    return np.where(t < dur, 1.0, np.exp(-(t - dur) / rel))


def marimba(m, dur, v):
    t, f = tail(0.2, 1.1), hz(m)
    y = np.sin(2 * np.pi * f * t) * np.exp(-t * (3.2 + f / 400))
    y += 0.30 * v * np.sin(2 * np.pi * 3.93 * f * t) * np.exp(-t * 14)
    y += 0.10 * v * np.sin(2 * np.pi * 9.2 * f * t) * np.exp(-t * 40)
    return y * v * np.minimum(1, t / 0.003)


def pluck(m, dur, v, bright=1.0):
    t, f = tail(dur, 1.3), hz(m)
    y = np.zeros_like(t)
    for k in range(1, 11):
        if k * f > SR * 0.42:
            break
        y += np.sin(2 * np.pi * k * f * (1 + 0.0002 * k * k) * t + k) * k ** (-1.5 / bright) * np.exp(-t * (1.3 + 0.75 * k)) * abs(np.sin(np.pi * k * 0.23))
    return y * v * np.minimum(1, t / 0.002) * release(t, dur, 0.5)


def bell(m, dur, v):
    t, f = tail(dur, 3.0), hz(m)
    y = np.zeros_like(t)
    for r, a, d in ((1, 1, 1.0), (2.0, .45, 1.6), (3.01, .22, 2.6), (4.2, .13, 4.0), (5.4, .06, 7)):
        if r * f < SR * 0.42:
            y += a * np.sin(2 * np.pi * r * f * t) * np.exp(-t * d)
    return y * v * np.minimum(1, t / 0.004)


def pad(m, dur, v, bright=6, att=0.9, rel=0.9):
    t, f = tail(dur, rel * 4), hz(m)
    y = np.zeros_like(t)
    for det, ph in ((-0.0028, 0.3), (0.0, 1.7), (0.0031, 4.1)):
        for k in range(1, bright + 1):
            if k * f < SR * 0.42:
                y += np.sin(2 * np.pi * k * f * (1 + det) * t + ph * k) / k ** 1.7
    breath = 1 + 0.12 * np.sin(2 * np.pi * 0.21 * t + m)
    env = np.minimum(1, t / att) ** 1.5
    return y * v * 0.33 * breath * env * release(t, dur, rel)


def flute(m, dur, v, breath=0.05):
    t, f = tail(dur, 0.5), hz(m)
    vib = 0.006 * np.minimum(1, t / 0.5) * np.sin(2 * np.pi * 5.1 * t)
    ph = 2 * np.pi * f * (t + np.cumsum(vib) / SR)
    y = np.sin(ph) + 0.28 * np.sin(2 * ph) + 0.10 * np.sin(3 * ph)
    noise = np.random.default_rng(int(m * 100 + dur * 10)).standard_normal(len(t))
    noise = np.convolve(noise, np.ones(6) / 6, 'same')
    y += breath * noise * (1 + 3 * np.exp(-t * 18))
    return y * v * np.minimum(1, t / 0.07) * release(t, dur, 0.12)


def brass(m, dur, v):
    t, f = tail(dur, 0.5), hz(m)
    swell = np.minimum(1, t / 0.22)
    y = np.zeros_like(t)
    for k in range(1, 9):
        if k * f < SR * 0.42:
            y += np.sin(2 * np.pi * k * f * (1 + 0.0015 * np.sin(k)) * t + k) / k ** 1.15 * swell ** (0.6 + 0.35 * k)
    return y * v * 0.5 * release(t, dur, 0.18)


def bass(m, dur, v):
    t, f = tail(dur, 0.25), hz(m)
    y = np.sin(2 * np.pi * f * t) + 0.45 * np.sin(4 * np.pi * f * t) * np.exp(-t * 3) + 0.2 * np.sin(6 * np.pi * f * t) * np.exp(-t * 6)
    return y * v * np.minimum(1, t / 0.008) * np.exp(-t * 0.8) * release(t, dur, 0.07)


def drum(f0, f1, dec, v, noise=0.12, seed=3):
    t = np.arange(int(dec * 6 * SR)) / SR
    f = f1 + (f0 - f1) * np.exp(-t * 28)
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / dec)
    n = np.random.default_rng(seed).standard_normal(len(t))
    return (y + noise * np.convolve(n, np.ones(5) / 5, 'same') * np.exp(-t * 60)) * v


def shaker(v, dec=0.035, seed=5):
    t = np.arange(int(dec * 7 * SR)) / SR
    n = np.random.default_rng(seed).standard_normal(len(t))
    n = np.diff(n, prepend=0)
    return n * v * 0.5 * np.minimum(1, t / 0.012) * np.exp(-t / dec)


def wood(f, v):
    t = np.arange(int(0.25 * SR)) / SR
    return (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * 2.6 * f * t) * np.exp(-t * 60)) * np.exp(-t * 38) * v


def anvil(v):
    t = np.arange(int(1.6 * SR)) / SR
    y = sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, a, d in ((1180, 1, 4), (1730, .6, 5), (2690, .4, 8), (3910, .2, 14)))
    return y * v * np.minimum(1, t / 0.002)


def melody(s, inst, start, notes, vol, pan=0.0, send=0.35, **kw):
    """Notes : (hauteur ou None, durée en temps)."""
    b = start
    for m, d in notes:
        if m is not None:
            v = 0.82 + 0.18 * s.rng.random() + (0.08 if b % 4 == 0 else 0)
            s.add(b + s.rng.normal(0, 0.008), inst(m, d * s.spb, v, **kw), vol, pan, send)
        b += d
    return b


# ---------------------------------------------------------------- Les morceaux

def surface():
    """Accueil : port tranquille au matin. Guitare pincée, marimba, basse ronde."""
    s = Song(92, 32, seed=11)
    A = [(48, 52, 55, 60), (47, 52, 55, 59), (45, 52, 57, 60), (43, 52, 57, 60),
         (41, 53, 57, 60), (40, 52, 55, 60), (38, 53, 57, 60), (43, 50, 55, 59)]
    B = [(41, 53, 57, 64), (43, 55, 59, 62), (40, 52, 55, 62), (45, 52, 57, 60),
         (41, 53, 57, 60), (43, 53, 55, 59), (48, 52, 55, 62), (48, 52, 55, 60)]
    for bar, ch in enumerate(A + A + B + A):
        b0 = bar * 4
        for i, k in enumerate((0, 2, 1, 3, 2, 1, 3, 2)):
            s.add(b0 + i * 0.5 + (0.05 if i % 2 else 0), pluck(ch[k] + (12 if k == 0 and i else 0), 0.7 * s.spb, 0.75 if i % 4 else 0.95), 0.34, -0.35, 0.3)
        s.add(b0, bass(ch[0] - 12 if ch[0] > 40 else ch[0], 1.5 * s.spb, 0.9), 0.42, 0, 0.05)
        s.add(b0 + 2.5, bass(ch[0] - 12 if ch[0] > 40 else ch[0], 0.9 * s.spb, 0.6), 0.36, 0, 0.05)
        for m in ch[1:]:
            s.add(b0, pad(m + 12, 4 * s.spb, 0.6, 4), 0.055, 0.2, 0.6)
        for i in range(8):
            s.add(b0 + i * 0.5, shaker(0.55 if i % 2 else 0.3, seed=i), 0.10, 0.4, 0.1)
        if bar % 2 == 1:
            s.add(b0 + 3, wood(620, 0.5), 0.10, 0.5, 0.4)
    th = [(67, 1), (69, .5), (72, 1.5), (71, 1), (67, 1.5), (64, .5), (67, 2),
          (69, 1), (72, .5), (76, 1.5), (74, 1), (72, 3), (None, 1),
          (69, 1), (72, .5), (69, 1.5), (67, 1), (64, 1.5), (67, .5), (72, 2),
          (74, 1), (72, .5), (69, .5), (65, 1), (69, 1), (67, 3), (None, 1)]
    br = [(72, 1.5), (69, .5), (65, 2), (74, 1.5), (71, .5), (67, 2), (76, 1), (74, 1), (71, 2), (72, 2), (69, 2),
          (69, 1.5), (72, .5), (77, 2), (76, 1), (74, 1), (71, 2), (72, 6), (None, 2)]
    melody(s, marimba, 0, th, 0.5, 0.15)
    melody(s, marimba, 32, th, 0.42, 0.15)
    melody(s, flute, 32, [(m and m + 12, d) for m, d in th], 0.10, 0.35, 0.6)
    melody(s, flute, 64, br, 0.17, 0.1, 0.55)
    melody(s, marimba, 96, th, 0.5, 0.15)
    return s.render(2.0, 3200, 0.55)


def mer():
    """Plongée dans la mer : harpe lente, nappes, le thème au loin."""
    s = Song(72, 24, seed=21)
    ch = [(38, 57, 61, 64, 66), (43, 59, 62, 66, 69), (35, 57, 62, 66, 69), (45, 57, 61, 64, 71),
          (43, 55, 59, 62, 66), (42, 57, 61, 64, 69), (40, 55, 59, 62, 66), (45, 55, 59, 62, 64)]
    for bar in range(24):
        c, b0 = ch[bar % 8], bar * 4
        for i, k in enumerate((1, 3, 4, 2, 3, 4, 2, 3)):
            if bar >= 8 or i % 2 == 0:
                s.add(b0 + i * 0.5, pluck(c[k] + (12 if (i + bar) % 3 == 0 else 0), 1.2 * s.spb, 0.7, 0.8), 0.22, 0.5 * np.sin(bar + i), 0.7)
        for m in c[1:]:
            s.add(b0, pad(m, 4.2 * s.spb, 0.8, 4, 1.2, 1.2), 0.11, 0.3 * (1 if m % 2 else -1), 0.6)
        s.add(b0, bass(c[0], 3.4 * s.spb, 0.8), 0.33, 0, 0.1)
        if bar % 4 == 3:
            s.add(b0 + 2.5, bell(c[4] + 24, 1, 0.5), 0.05, 0.6, 0.9)
    th = [(69, 2), (71, 1), (74, 3), (73, 2), (69, 4), (66, 1), (69, 3), (71, 2), (74, 1), (78, 3), (76, 2), (74, 6), (None, 2)]
    melody(s, marimba, 32, th, 0.34, -0.1, 0.8)
    melody(s, flute, 64, th, 0.13, 0.15, 0.9)
    return s.render(4.0, 2000, 0.9)


def prehistoire():
    """Mer préhistorique : tambours de peau, flûte en os, bourdon."""
    s = Song(84, 24, seed=31)
    roots = [40, 40, 43, 38, 40, 40, 45, 43]
    for bar in range(24):
        r, b0 = roots[bar % 8], bar * 4
        s.add(b0, pad(r, 4.2 * s.spb, 0.9, 7, 0.6), 0.20, 0, 0.4)
        s.add(b0, pad(r + 7, 4.2 * s.spb, 0.7, 5, 0.9), 0.12, 0.2, 0.5)
        for p, v in ((0, 1), (1.5, .55), (2, .8), (3.5, .6)):
            s.add(b0 + p, drum(115, 58, 0.22, v, seed=int(p * 2)), 0.42, -0.1, 0.25)
        for p, v in ((0.75, .4), (1, .6), (2.5, .5), (3, .7), (3.25, .35)):
            if bar >= 4 or p == 3:
                s.add(b0 + p, drum(230, 150, 0.10, v, 0.3, int(p * 4)), 0.24, 0.35, 0.3)
        for p in (0.5, 1.75, 2.75):
            s.add(b0 + p, wood(900 if p != 1.75 else 700, 0.6), 0.10, -0.5, 0.4)
        for i, m in enumerate((r + 12, r + 19, r + 24, r + 19)):
            if bar >= 8:
                s.add(b0 + i + 0.5, marimba(m, 0.4, 0.6), 0.17, 0.45, 0.4)
    th = [(71, 1.5), (74, .5), (76, 3), (74, 1), (71, 2), (69, 1), (67, 1), (69, 1), (71, 5),
          (71, 1.5), (74, .5), (79, 3), (76, 1), (74, 2), (71, 1), (69, 1), (67, 1), (64, 5)]
    melody(s, flute, 32, th, 0.24, 0, 0.7, breath=0.16)
    melody(s, flute, 64, [(m - 12, d) for m, d in th], 0.24, -0.2, 0.7, breath=0.2)
    melody(s, flute, 66, th[:9], 0.08, 0.5, 1.0, breath=0.16)
    return s.render(2.8, 2200, 0.7)


def volcan():
    """Mers volcaniques : gros tambours, cuivres sourds, enclume lointaine."""
    s = Song(78, 24, seed=41)
    roots = [37, 37, 38, 37, 42, 41, 38, 37]
    third = [40, 40, 42, 41, 45, 44, 42, 41]
    for bar in range(24):
        r, t3, b0 = roots[bar % 8], third[bar % 8], bar * 4
        s.add(b0, pad(r, 4.2 * s.spb, 1, 9, 0.5), 0.22, 0, 0.35)
        s.add(b0, pad(r + 7, 4.2 * s.spb, 0.8, 6, 1.0), 0.12, -0.3, 0.5)
        s.add(b0, pad(t3 + 12, 4.2 * s.spb, 0.7, 5, 1.4), 0.09, 0.3, 0.6)
        for p, v in ((0, 1), (0.75, .5), (2, .85), (3, .45), (3.5, .6)):
            s.add(b0 + p, drum(95, 46, 0.34, v, 0.2, int(p * 4)), 0.46, 0, 0.35)
        if bar % 2:
            s.add(b0 + 3, anvil(0.6), 0.05, 0.5, 0.9)
        for i in range(8):
            s.add(b0 + i * 0.5, bass(r + (12 if i % 4 == 3 else 0), 0.35 * s.spb, 0.8 if i % 2 == 0 else 0.5), 0.20, 0, 0.1)
    th = [(68, 1.5), (69, .5), (73, 4), (72, 1), (68, 1), (68, 5), (65, 1), (68, 2),
          (69, 1.5), (73, .5), (76, 4), (74, 1), (72, 1), (69, 3), (68, 5)]
    melody(s, brass, 32, [(m - 12, d) for m, d in th], 0.20, -0.1, 0.6)
    melody(s, brass, 64, [(m - 24, d) for m, d in th], 0.22, 0.1, 0.6)
    melody(s, bell, 64, th, 0.08, 0.35, 0.9)
    return s.render(3.4, 1700, 0.75)


def astral():
    """Mer astrale : cloches, arpèges en écho, nappes très larges."""
    s = Song(66, 24, seed=51)
    ch = [(42, 61, 66, 70, 73), (44, 60, 63, 68, 70), (39, 58, 66, 70, 73), (47, 59, 63, 66, 70),
          (42, 61, 65, 70, 73), (44, 60, 63, 68, 75), (47, 58, 63, 66, 73), (49, 61, 65, 68, 70)]
    for bar in range(24):
        c, b0 = ch[bar % 8], bar * 4
        for m in c[1:]:
            s.add(b0, pad(m, 4.4 * s.spb, 0.8, 5, 1.8, 1.6), 0.12, 0.6 * np.sin(m), 0.8)
        s.add(b0, bass(c[0] - 12, 3.5 * s.spb, 0.8), 0.32, 0, 0.1)
        for i in range(6):
            m = c[1 + (i * 2 + bar) % 4] + 12
            for e in range(4):
                s.add(b0 + i * 0.75 + e * 0.75, pluck(m, 0.3 * s.spb, 0.7 * 0.5 ** e, 1.2), 0.12, (-1) ** (i + e) * 0.6, 0.7)
    th = [(73, 2), (75, 1), (78, 3), (77, 2), (73, 4), (70, 2), (73, 4), (None, 2), (75, 2), (78, 1), (82, 3), (80, 2), (78, 4)]
    melody(s, bell, 32, th, 0.14, 0.1, 0.9)
    melody(s, bell, 64, [(m and m + 12, d) for m, d in th], 0.07, -0.3, 1.0)
    melody(s, flute, 64, [(m and m - 12, d) for m, d in th], 0.10, 0.2, 0.9)
    return s.render(5.0, 3000, 1.0)


def abysses():
    """Sous 1000 m : presque rien. Bourdon, sonar, quelques notes perdues."""
    s = Song(54, 16, seed=61)
    roots = [33, 33, 32, 34, 33, 33, 29, 32]
    for bar in range(16):
        r, b0 = roots[bar % 8], bar * 4
        s.add(b0, pad(r, 4.5 * s.spb, 1, 10, 2, 2), 0.26, -0.2, 0.5)
        s.add(b0, pad(r + 12, 4.5 * s.spb, 0.8, 8, 2.5, 2), 0.16, 0.3, 0.6)
        s.add(b0, pad(r + 19 if bar % 4 != 3 else r + 18, 4.5 * s.spb, 0.6, 5, 2.5, 2), 0.09, 0, 0.7)
        if bar % 2 == 0:
            for e in range(3):
                s.add(b0 + 1 + e * 1.5, bell(81, 0.4, 0.6 * 0.4 ** e), 0.09, 0.5 - 0.5 * e, 1.0)
        s.add(b0, drum(70, 38, 0.5, 0.7, 0.05), 0.35, 0, 0.6)
        s.add(b0 + 0.6, drum(66, 36, 0.4, 0.4, 0.05), 0.35, 0, 0.6)
    melody(s, flute, 18, [(69, 3), (71, 1), (72, 5), (71, 2), (68, 6)], 0.07, -0.4, 1.0, breath=0.2)
    melody(s, bell, 44, [(57, 3), (60, 1), (64, 5), (63, 2), (57, 6)], 0.13, 0.3, 1.0)
    return s.render(6.0, 1200, 1.1)


# Les boss ont un petit orchestre à eux (archets, cors, chœur, tambours de guerre).
# Le thème, en ré mineur, et les accords : (basse, trois voix).
MINOR = [(69, 1), (70, .5), (74, 2.5), (72, 1), (69, 3), (65, 1), (70, 1), (70, 1), (74, 1),
         (76, 3), (77, 1), (74, 1), (72, 2), (69, 8), (None, 5)]
DM = (38, (62, 65, 69))
BB = (34, (62, 65, 70))
A = (33, (61, 64, 69))
GM = (31, (62, 67, 70))
EB = (39, (63, 67, 70))


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = (f / (f + lo + 1e-9)) ** 2 / (1 + (f / hi) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def saw(f, t, kmax=30, roll=1.0, det=0.0, ph=0.0, vib=0.0):
    p = f * (1 + det) * (t + vib * np.sin(2 * np.pi * 5.3 * t + ph) / (2 * np.pi * 5.3))
    y = np.zeros_like(t)
    for k in range(1, kmax + 1):
        if k * f > 7500:
            break
        y += np.sin(2 * np.pi * k * p + ph * k) / k ** roll
    return y


@lru_cache(maxsize=None)
def stac(m, dur):
    """Coup d'archet court : l'ostinato."""
    t, f = tail(dur, 0.25), hz(m)
    y = sum(saw(f, t, 22, 1.0, d, p) for d, p in ((-0.004, 0.7), (0.004, 3.1)))
    return y * 0.33 * np.minimum(1, t / 0.008) * np.exp(-t * 7) * release(t, dur, 0.05)


@lru_cache(maxsize=None)
def strings(m, dur, att=0.18, rel=0.25):
    t, f = tail(dur, rel * 4), hz(m)
    y = sum(saw(f, t, 24, 1.15, d, p, 0.004) for d, p in ((-0.006, 0.4), (-0.002, 2.2), (0.003, 4.0), (0.007, 5.3)))
    return y * 0.17 * np.minimum(1, t / att) * release(t, dur, rel)


@lru_cache(maxsize=None)
def horn(m, dur, hard=0.6):
    t, f = tail(dur, 0.5), hz(m)
    swell = np.minimum(1, t / (0.16 - 0.12 * hard))
    y = np.zeros_like(t)
    for d, p in ((-0.003, 0.2), (0.0035, 2.9)):
        for k in range(1, 19):
            if k * f > 7000:
                break
            form = 1 + 1.6 * hard * np.exp(-((k * f - 1300) / 700) ** 2)
            y += np.sin(2 * np.pi * k * f * (1 + d) * t + p * k) * form / k ** (1.35 - 0.45 * hard) * swell ** (0.7 + 0.2 * k)
    return np.tanh(y * 0.45) * 0.62 * release(t, dur, 0.14)


@lru_cache(maxsize=None)
def choir(m, dur, vowel='a', att=0.25):
    forms = {'a': ((750, 1), (1150, .7), (2700, .25)), 'o': ((480, 1), (850, .6), (2500, .12)), 'e': ((500, .8), (1800, .7), (2600, .3))}[vowel]
    t, f = tail(dur, 1.0), hz(m)
    y = np.zeros_like(t)
    for d, p in ((-0.007, 0.1), (-0.002, 1.9), (0.003, 3.3), (0.008, 5.0)):
        for k in range(1, 40):
            fk = k * f
            if fk > 4200:
                break
            a = sum(g * np.exp(-((fk - c) / (110 + c * 0.08)) ** 2) for c, g in forms) + 0.12 / k
            y += a * np.sin(2 * np.pi * fk * (1 + d) * (t + 0.0009 * np.sin(2 * np.pi * 4.7 * t + p)) + p * k)
    return y * 0.16 * np.minimum(1, t / att) * release(t, dur, 0.3)


@lru_cache(maxsize=None)
def growl(m, dur):
    """Basse saturée : ses harmoniques s'entendent sur un téléphone."""
    t, f = tail(dur, 0.2), hz(m)
    y = saw(f, t, 24, 1.0, 0, 0.3) + saw(f, t, 24, 1.0, 0.006, 2.1) + 1.5 * np.sin(2 * np.pi * f * t)
    return np.tanh(y * 1.4) * 0.5 * np.minimum(1, t / 0.006) * np.exp(-t * 1.2) * release(t, dur, 0.05)


@lru_cache(maxsize=None)
def taiko(pitch=80, size=1.0):
    y = drum(pitch * 2.1, pitch, 0.24 * size, 1.0, 0.1, seed=pitch)
    t = np.arange(len(y)) / SR
    skin = band(np.random.default_rng(pitch).standard_normal(len(y)), 120, 900) * np.exp(-t * 18)
    return np.tanh((y + 1.3 * skin) * 1.6) * 0.8


@lru_cache(maxsize=None)
def snare(seed=1, dec=0.11):
    t = np.arange(int(dec * 6 * SR)) / SR
    n = band(np.random.default_rng(seed).standard_normal(len(t)), 700, 6500)
    return n * 0.9 * np.exp(-t / dec) + 0.5 * np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30)


@lru_cache(maxsize=None)
def crash(seed=1, dec=1.0):
    t = np.arange(int(dec * 3 * SR)) / SR
    n = band(np.random.default_rng(seed).standard_normal(len(t)), 2500, 9000)
    return n * np.exp(-t * 2.2 / dec) * np.minimum(1, t / 0.004)


@lru_cache(maxsize=None)
def riser(dur):
    """Souffle et sirène qui montent jusqu'au coup suivant."""
    t = np.arange(int(dur * SR)) / SR
    u = t / dur
    n = band(np.random.default_rng(9).standard_normal(len(t)), 900, 6000)
    tone = np.sin(2 * np.pi * np.cumsum(180 * 2 ** (2.3 * u)) / SR)
    return (0.8 * n + 0.45 * tone) * u ** 2.5 * np.minimum(1, (dur - t) / 0.02)


@lru_cache(maxsize=None)
def tick(high):
    return wood(2100 if high else 1500, 1.0)


def play(s, beat, fn, m, beats, vol, pan=0.0, send=0.3, *a):
    s.add(beat + s.rng.normal(0, 0.004), fn(m, round(beats * s.spb, 4), *a), vol, pan, send)


def line(s, start, notes, fn, vol, pan=0.0, send=0.35, shift=0, *a):
    b = start
    for m, d in notes:
        if m is not None:
            play(s, b, fn, m + shift, d * 0.95, vol, pan, send, *a)
        b += d


def master(s, seconds, bright, wet, level=-15.5, drive=1.3):
    x = s.dry + s.reverb(seconds, bright) * wet
    f = np.fft.rfftfreq(s.n, 1 / SR)
    eq = (f / (f + 55)) ** 1.5 / (1 + (f / 9500) ** 4) * (1 + 0.35 * np.exp(-(np.log2((f + 1) / 2000)) ** 2))
    x = np.stack([np.fft.irfft(np.fft.rfft(c) * eq, s.n) for c in x])
    # Compression lente, calculée en boucle pour que le raccord reste parfait.
    env = np.sqrt(np.fft.irfft(np.fft.rfft((x ** 2).mean(0)) / (1 + (f / 4) ** 2), s.n).clip(1e-9))
    x *= (env / env.mean()) ** -0.3
    x *= 10 ** (level / 20) / np.sqrt(np.mean(x ** 2))
    y = np.tanh(x * drive)
    return y * 10 ** (level / 20) / np.sqrt(np.mean(y ** 2))


def boss():
    """Combat de boss, lent et écrasant : un monstre géant qui remonte. Cuivres graves, chœur, tambours de guerre."""
    s = Song(100, 24, seed=112)
    prog = [DM, DM, EB, DM, BB, GM, EB, A]
    for bar in range(24):
        r, c = prog[bar % 8]
        b = bar * 4
        for st in (0, 12):
            play(s, b, horn, r + 12 + st, 1.4, 0.22, 0, 0.4, 0.9)
        play(s, b + 2.5, horn, r + 12, 0.35, 0.17, 0, 0.3, 1.0)
        play(s, b + 3, horn, r + 13, 0.8, 0.18, 0, 0.3, 1.0)
        for i in range(8):
            play(s, b + i * 0.5, growl, r + (1 if i == 7 else 0), 0.4, 0.15 if i % 2 == 0 else 0.09, 0, 0.1)
            play(s, b + i * 0.5, stac, r + 24 + (1 if i % 4 == 2 else 0), 0.4, 0.15, -0.35, 0.3)
        for p, v in ((0, 1), (0.75, .55), (1.5, .8), (2, 1), (3, .7), (3.5, .85), (3.75, .6)):
            s.add(b + p, taiko(58 if v > .75 else 92, 1.2 if v > .75 else 0.7), 0.42 * v, 0.2 * (p % 2 - .5), 0.45)
        for p, v in (((0, 0.75), (0.75, .25), (1, 0.5), (2, 1.5), (3.5, 0.5))):
            for m in c:
                play(s, b + p, choir, m - (12 if bar < 8 else 0), v, 0.11, 0.4 * np.sin(m), 0.55, 'a' if bar % 2 == 0 else 'o', 0.05)
        if bar % 4 == 0:
            s.add(b, crash(3, 1.6), 0.13, 0, 0.5)
            s.add(b, bell(50, 2, 0.9), 0.16, 0.2, 0.7)
    slow = [(m, d * 1.0) for m, d in MINOR]
    line(s, 32, slow, horn, 0.36, -0.1, 0.55, -12, 0.85)
    line(s, 64, slow, horn, 0.32, -0.2, 0.55, -12, 0.95)
    line(s, 64, slow, horn, 0.26, 0.2, 0.55, 0, 0.8)
    line(s, 64, slow, choir, 0.20, 0, 0.6, 0, 'a', 0.06)
    return master(s, 3.2, 2600, 0.7, -15.8)


def apex(heart=True):
    """Boss en Apex : le temps presse. Horloge, cœur qui bat, notes qui grimpent, puis ça explose."""
    s = Song(150, 40, seed=122)
    for bar in range(40):
        b = bar * 4
        calm = bar % 20 < 8
        climb = [0, 0, 1, 1, 2, 2, 3, 3][bar % 8]
        r = 38 + climb
        for i in range(8):
            s.add(b + i * 0.5, tick(i % 2 == 0), 0.20 if calm else 0.11, 0.5 * (-1) ** i, 0.25)
        for p in (0, 2) if heart else ():
            s.add(b + p, taiko(60, 0.9), 0.40, 0, 0.3)
            s.add(b + p + 0.45, taiko(55, 0.8), 0.26, 0, 0.3)
        for i in range(16):
            play(s, b + i * 0.25, stac, r + 24 + (0, 1)[i % 2] + (6 if i % 8 >= 6 else 0), 0.22, 0.10 if calm else 0.17, -0.3, 0.25)
        play(s, b, strings, r + 36, 4, 0.06 + 0.012 * (bar % 8), 0.3, 0.5, 0.6, 0.1)
        play(s, b, strings, r + 37, 4, 0.04 + 0.012 * (bar % 8), -0.3, 0.5, 1.0, 0.1)
        for i in range(8):
            play(s, b + i * 0.5, growl, r, 0.3, 0.10 if calm else 0.19, 0, 0.05)
        if not calm:
            for p in (0, 1, 2, 3):
                s.add(b + p, taiko(70), 0.36, 0, 0.25)
            for p in (1, 3):
                s.add(b + p, snare(int(p), 0.15), 0.30, 0.1, 0.45)
            for p in (0, 1.5, 3):
                for m in (r + 12, r + 18, r + 24):
                    play(s, b + p, horn, m, 0.35, 0.13, 0, 0.35, 1.0)
            for m in (r + 24, r + 27, r + 31):
                play(s, b, choir, m, 3.8, 0.11, 0.4 * np.sin(m), 0.5, 'a', 0.1)
        if bar % 20 == 8:
            s.add(b, crash(1, 2.0), 0.24, 0, 0.5)
            s.add(b, taiko(42, 2.2), 0.55, 0, 0.5)
        if bar % 20 == 6:
            s.add(b, riser(round(8 * s.spb, 4)), 0.24, 0, 0.3)
        if bar % 20 == 19:
            for i in range(16):
                s.add(b + i * 0.25, snare(i, 0.05), 0.07 + i * 0.015, -0.4 + i * 0.05, 0.3)
    for start in (48, 128):
        line(s, start, MINOR, horn, 0.34, -0.1, 0.45, 0, 1.0)
        line(s, start, MINOR, strings, 0.24, 0.2, 0.45, 12, 0.02, 0.1)
    return master(s, 2.0, 3400, 0.55, -14.8, 1.5)


def apex_fil():
    """Le thème Apex sans son battement de cœur, pour les combats où l'on tire un fil (Romain, 27/12)."""
    return apex(heart=False)


SONGS = {f.__name__: f for f in (surface, mer, prehistoire, volcan, astral, abysses, boss, apex, apex_fil)}

if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else 'assets/music'
    os.makedirs(out, exist_ok=True)
    for name in sys.argv[2:] or SONGS:
        x = SONGS[name]()
        raw = (np.clip(x.T, -1, 1) * 32767).astype('<i2').tobytes()
        path = os.path.join(out, f'{name}.ogg')
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-f', 's16le', '-ar', str(SR), '-ac', '2', '-i', '-',
                        '-c:a', 'libvorbis', '-q:a', '2', '-map_metadata', '-1', path], input=raw, check=True)
        print(f'{name}: {x.shape[1] / SR:.1f} s, crête {np.abs(x).max():.2f}, raccord {np.abs(x[:, 0] - x[:, -1]).max():.3f}, {os.path.getsize(path) // 1024} Ko')
