"""Fabrique les bruitages du jeu (synthèse, donc libres de droits).
Usage : python3 tool/make_sounds.py  ->  assets/sounds/*.wav
"""
import numpy as np, wave, os

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sounds')
rng = np.random.default_rng(7)

def t(d): return np.arange(int(SR * d)) / SR
def env(n, a=0.005, r=None):
    e = np.ones(n)
    na = max(1, int(a * SR)); e[:na] = np.linspace(0, 1, na)
    if r is not None:
        e *= np.exp(-np.arange(n) / (r * SR))
    return e
def lowpass(x, cut):
    a = np.exp(-2 * np.pi * cut / SR); y = np.zeros_like(x); s = 0.0
    for i, v in enumerate(x):
        s = (1 - a) * v + a * s; y[i] = s
    return y
def lowpass_var(x, cuts):
    y = np.zeros_like(x); s = 0.0
    for i, v in enumerate(x):
        a = np.exp(-2 * np.pi * cuts[i] / SR); s = (1 - a) * v + a * s; y[i] = s
    return y
def bell(f, d, r=0.25, partials=((1, 1), (2.76, 0.35), (5.4, 0.15))):
    x = t(d); s = sum(g * np.sin(2 * np.pi * f * m * x) * np.exp(-x / (r / m ** 0.5)) for m, g in partials)
    return s * env(len(x), 0.002)
def mix(*parts):
    n = max(len(p) for _, p in parts); y = np.zeros(n)
    for off, p in parts:
        i = int(off * SR); y[i:i + len(p)] += p[:n - i]
    return y
def save(name, x, gain=0.8):
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype('<i2').tobytes())

# Plouf : bruit filtré qui se ferme + petite bulle qui monte.
n = t(0.45); noise = rng.standard_normal(len(n))
splash = lowpass_var(noise, 3000 * np.exp(-n / 0.08) + 300) * env(len(n), 0.003, 0.12)
blub = np.sin(2 * np.pi * (300 + 900 * n) * n) * env(len(n), 0.01, 0.06) * 0.6
save('plouf', mix((0, splash), (0.04, blub)))

# Accroche : « tchac » sec.
n = t(0.18)
click = rng.standard_normal(len(n)) * env(len(n), 0.001, 0.012)
thump = np.sin(2 * np.pi * (180 - 300 * n) * n) * env(len(n), 0.002, 0.05)
save('accroche', mix((0, click * 0.7), (0, thump)))

# Ferré (réussite) : moulinet qui cliquette + accord montant.
clicks = np.zeros(int(SR * 0.35))
for k in range(9):
    i = int(k * 0.035 * SR); c = rng.standard_normal(200) * np.exp(-np.arange(200) / 30)
    clicks[i:i + 200] += c * 0.4
chord = mix((0, bell(523, 0.6)), (0.07, bell(659, 0.6)), (0.14, bell(784, 0.7)))
save('ferre', mix((0, clicks), (0.25, chord)))

# Échappé : glissando qui descend, triste.
n = t(0.6); f = 440 * np.exp(-n * 1.6)
save('echappe', np.sin(2 * np.pi * np.cumsum(f) / SR) * env(len(n), 0.01, 0.3) * (1 + 0.3 * np.sin(2 * np.pi * 7 * n)), 0.5)

# Rebond sur un poisson : « boup » mou.
n = t(0.16)
save('rebond', np.sin(2 * np.pi * (140 + 120 * np.exp(-n / 0.02)) * n) * env(len(n), 0.002, 0.05), 0.6)

# Combo +1 : petite goutte qui monte.
n = t(0.12)
save('combo', np.sin(2 * np.pi * np.cumsum(700 + 900 * n / 0.12) / SR) * env(len(n), 0.002, 0.04), 0.45)

# Esquive parfaite : carillon.
save('esquive', mix((0, bell(1046, 0.5, 0.2)), (0.06, bell(1318, 0.5, 0.2)), (0.12, bell(1568, 0.7, 0.3))), 0.6)

# Pièces : deux tintements métalliques.
coin = lambda f: bell(f, 0.35, 0.12, ((1, 1), (2.4, 0.5), (4.1, 0.3)))
save('pieces', mix((0, coin(1975)), (0.07, coin(2637)), (0.16, coin(2349) * 0.6)), 0.6)

# Coffre : grincement + tintement.
n = t(0.35); creak = np.sin(2 * np.pi * np.cumsum(90 + 40 * np.sin(2 * np.pi * 5 * n)) / SR)
creak = np.sign(creak) * np.abs(creak) ** 0.3 * env(len(n), 0.02, 0.15) * 0.3
save('coffre', mix((0, lowpass(creak, 1200)), (0.25, coin(1568)), (0.32, coin(2093))), 0.6)

# Carte qui se retourne : « fwip ».
n = t(0.14)
save('carte', lowpass_var(rng.standard_normal(len(n)), 500 + 5000 * n / 0.14) * env(len(n), 0.02, 0.05), 0.5)

# Carte rare : éclat bleu.
save('carte_rare', mix((0, bell(880, 0.6)), (0.05, bell(1318, 0.7))), 0.55)

# Fanfare légendaire : arpège majeur + accord tenu.
arp = [523, 659, 784, 1046, 1318]
fan = mix(*[(i * 0.08, bell(f, 1.2, 0.5)) for i, f in enumerate(arp)])
n = t(1.4); pad = sum(np.sin(2 * np.pi * f * n) for f in (523, 659, 784)) * np.minimum(1, n / 0.3) * np.exp(-n / 0.9) * 0.25
save('legendaire', mix((0, fan), (0.4, pad)), 0.75)

# Niveau supérieur : petite montée joyeuse.
save('niveau', mix(*[(i * 0.1, bell(f, 0.8, 0.35)) for i, f in enumerate([392, 523, 659, 784])]), 0.65)

# Annonce d'une rareté : scintillement.
save('rarete', mix(*[(i * 0.05, bell(f, 0.4, 0.15) * 0.7) for i, f in enumerate([2093, 2637, 3136, 2637, 3520])]), 0.5)

# Bouton : petit clic de bois.
n = t(0.06)
save('clic', np.sin(2 * np.pi * 900 * n) * env(len(n), 0.001, 0.01) + rng.standard_normal(len(n)) * env(len(n), 0.001, 0.004) * 0.3, 0.4)

def seamless(x, L):
    """Boucle sans couture : la fin du signal se fond dans son début."""
    fade = len(x) - L
    out = x[:L].copy()
    w = np.linspace(0, 1, fade)
    out[:fade] = x[:fade] * w + x[L:] * (1 - w)
    return out

# Ambiance de surface (boucle de 8 s) : vagues lentes.
L = int(8 * SR); n = np.arange(L + SR) / SR
# Plus doux : bruit très filtré, houle lente (une vague toutes les 8 s), sans aigus.
waves = lowpass(lowpass(rng.standard_normal(len(n)), 260), 260) * (0.35 + 0.65 * np.sin(np.pi * n / 8.0) ** 4)
save('ambiance_surface', seamless(waves, L), 0.18)

# Ambiance sous l'eau (boucle de 8 s) : grondement sourd.
# Grondement très doux et quelques bulles lointaines.
deep = lowpass(lowpass(rng.standard_normal(len(n)), 90), 90) * (0.8 + 0.2 * np.sin(2 * np.pi * n / 8.0))
for k in range(5):
    at = int((0.7 + k * 1.6) * SR); d = t(0.12)
    deep[at:at + len(d)] += np.sin(2 * np.pi * (300 + 500 * d / 0.12) * d) * env(len(d), 0.005, 0.08) * 0.25
save('ambiance_fond', seamless(deep, L), 0.2)
print('ok')

# Moulinet du ferrage : un cliquet bref, de plus en plus aigu à mesure que la barre se remplit.
for i in range(8):
    f = 620 * 2 ** (i / 7 * 1.3)
    n = t(0.07)
    tick = rng.standard_normal(len(n)) * env(len(n), 0.001, 0.004) * 0.5
    ring = np.sin(2 * np.pi * f * n) * env(len(n), 0.001, 0.012)
    ring2 = np.sin(2 * np.pi * f * 2.4 * n) * env(len(n), 0.001, 0.006) * 0.4
    one = tick + ring + ring2
    save('moulinet_%d' % i, mix((0, one), (0.032, one * 0.6)), 0.55)

# Battement de cœur, quand la barre est presque vide : « boum-boum » assez haut pour un haut-parleur de téléphone.
def beat(f, d):
    n = t(d)
    s = np.sin(2 * np.pi * (f - f * 1.4 * n) * n) + 0.45 * np.sin(2 * np.pi * 2 * (f - f * 1.4 * n) * n)
    return s * env(len(n), 0.004, d / 4)
save('coeur', mix((0, beat(120, 0.2)), (0.17, beat(100, 0.22) * 0.75)), 0.9)

# Prise parfaite : trois notes claires qui montent.
save('parfait', mix((0, bell(1047, 0.35, 0.12)), (0.06, bell(1319, 0.35, 0.12)), (0.12, bell(1568, 0.6, 0.22))), 0.7)
