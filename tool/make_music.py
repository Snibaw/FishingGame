"""Fabrique les musiques du jeu (assets/music/*.ogg). Tout est synthétisé ici : aucun son extérieur, aucun droit à payer.

Usage : python3 tool/make_music.py [dossier] [morceau…]   (numpy et ffmpeg nécessaires)

Un même petit thème de quatre notes traverse tous les morceaux, joué autrement dans chaque monde.
Chaque morceau est une boucle parfaite : les notes et la réverbération qui dépassent la fin reviennent au début.
"""
import os
import subprocess
import sys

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


def boss():
    """Combat de boss : ostinato, gros tambours, le thème en majesté."""
    s = Song(138, 32, seed=71)
    roots = [38, 38, 34, 36, 38, 38, 41, 33]
    chords = [(62, 65, 69), (62, 65, 69), (58, 62, 65), (60, 64, 67), (62, 65, 69), (62, 65, 69), (60, 65, 69), (57, 61, 64)]
    for bar in range(32):
        r, c, b0 = roots[bar % 8], chords[bar % 8], bar * 4
        for i, st in enumerate((0, 0, 12, 0, 0, 10, 12, 7)):
            s.add(b0 + i * 0.5, bass(r + st, 0.4 * s.spb, 0.95 if i % 2 == 0 else 0.7), 0.30, 0, 0.08)
            s.add(b0 + i * 0.5, pluck(r + 12 + st, 0.3 * s.spb, 0.7, 1.5), 0.17, 0.4, 0.2)
        for p, v in ((0, 1), (1.5, .8), (2.5, .7)):
            s.add(b0 + p, drum(120, 50, 0.20, v, 0.25, int(p * 2)), 0.44, 0, 0.2)
        for p in (1, 3):
            s.add(b0 + p, drum(260, 170, 0.09, 0.8, 0.9, int(p)), 0.26, 0.1, 0.35)
        for i in range(8):
            s.add(b0 + i * 0.5, shaker(0.7 if i % 2 else 0.4, 0.025, i), 0.12, -0.4, 0.1)
        if bar % 8 == 7:
            for i in range(8):
                s.add(b0 + 2 + i * 0.25, drum(180 - i * 8, 90 - i * 3, 0.12, 0.5 + i * 0.06, 0.3, i), 0.30, -0.5 + i * 0.14, 0.3)
        if bar >= 8:
            for m in c:
                s.add(b0, pad(m, 3.8 * s.spb, 0.9, 7, 0.08, 0.2), 0.085, 0.3 * np.sin(m), 0.4)
    th = [(69, 1), (70, .5), (74, 2.5), (72, 1), (69, 3), (65, 1), (70, 1), (70, 1), (74, 1), (76, 3), (77, 1), (74, 1), (72, 2), (69, 8), (None, 5)]
    melody(s, brass, 32, th, 0.22, -0.15, 0.4)
    melody(s, brass, 64, [(m and m + 5 - (5 if i % 2 else 0) - 12, d) for i, (m, d) in enumerate(th)], 0.12, 0.35, 0.4)
    melody(s, brass, 64, th, 0.24, -0.1, 0.4)
    melody(s, flute, 96, [(m and m + 12, d) for m, d in th], 0.13, 0.2, 0.5)
    return s.render(1.6, 3000, 0.45)


SONGS = {f.__name__: f for f in (surface, mer, prehistoire, volcan, astral, abysses, boss)}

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
