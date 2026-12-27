"""Fabrique les bruitages du jeu (synthèse, donc libres de droits).
Usage : python3 tool/make_sounds.py  ->  assets/sounds/*.flac (il faut ffmpeg)
"""
import numpy as np, wave, os, subprocess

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
    # FLAC : le même son, au bit près, dans un fichier deux fois plus petit.
    wav = os.path.join(OUT, name + '.wav')
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', wav, '-compression_level', '12', os.path.join(OUT, name + '.flac')], check=True)
    os.remove(wav)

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

# Battement de cœur, quand la barre est presque vide : « boum-boum » assez haut pour un haut-parleur de téléphone.
def beat(f, d):
    n = t(d)
    s = np.sin(2 * np.pi * (f - f * 1.4 * n) * n) + 0.45 * np.sin(2 * np.pi * 2 * (f - f * 1.4 * n) * n)
    return s * env(len(n), 0.004, d / 4)
save('coeur', mix((0, beat(120, 0.2)), (0.17, beat(100, 0.22) * 0.75)), 0.9)

# Prise parfaite : trois notes claires qui montent.
save('parfait', mix((0, bell(1047, 0.35, 0.12)), (0.06, bell(1319, 0.35, 0.12)), (0.12, bell(1568, 0.6, 0.22))), 0.7)

# ---------------------------------------------------------------- Sons propres à chaque monde et à chaque boss
# (à la suite du reste, avec leur propre hasard : les bruitages ci-dessus ne changent pas.)
rng = np.random.default_rng(23)

def band(x, lo, hi):
    """Garde les fréquences entre lo et hi (en boucle : parfait pour les ambiances)."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (lo / (f + 1e-6)) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))

def noise(n):
    return rng.standard_normal(n)

def voice(f, d, harm=8, vib=0.0, rate=5.0, tilt=1.1):
    """Voix d'animal : hauteur [f] (tableau), harmoniques, tremblement."""
    x = t(d)
    ph = 2 * np.pi * np.cumsum(f * (1 + vib * np.sin(2 * np.pi * rate * x))) / SR
    return sum(np.sin(k * ph + k * k) / k ** tilt for k in range(1, harm + 1))

def hump(n, a=0.15, r=0.35):
    """Montée sur une part [a], descente sur la part [r] de la fin."""
    u = np.linspace(0, 1, n)
    return np.clip(u / a, 0, 1) * np.clip((1 - u) / r, 0, 1)

def echo(x, delay, gain, times=3, extra=0.5):
    y = np.zeros(len(x) + int(extra * SR))
    y[:len(x)] = x
    for k in range(1, times + 1):
        i = int(k * delay * SR)
        m = min(len(x), len(y) - i)
        if m > 0:
            y[i:i + m] += x[:m] * gain ** k
    return y

def crest(x, drive):
    return np.tanh(x / (np.max(np.abs(x)) + 1e-9) * drive)

# Un cri par famille de boss.
def carapace(p):
    """Crustacés : pinces qui claquent, puis crissement."""
    d = 1.0
    y = np.zeros(int(SR * d))
    for k, at in enumerate((0.0, 0.09, 0.3, 0.36, 0.41)):
        n = t(0.09)
        c = band(noise(len(n)), 900, 4200) * env(len(n), 0.001, 0.012) * 3 + np.sin(2 * np.pi * (520 - 40 * k) * p * n) * env(len(n), 0.001, 0.02)
        i = int(at * SR)
        y[i:i + len(n)] += c
    n = t(0.5)
    scrape = voice((150 + 60 * n / 0.5) * p, 0.5, 12, 0.12, 31, 0.6) * hump(len(n), 0.2, 0.4) * 0.35
    y[int(0.45 * SR):int(0.45 * SR) + len(n)] += scrape
    return y

def poisson(p):
    """Grands poissons : deux coups de gueule graves."""
    one = lambda d, f: voice((f - 90 * t(d) / d) * p, d, 7, 0.05, 17, 1.0) * hump(len(t(d)), 0.08, 0.5)
    return mix((0, one(0.35, 230)), (0.3, one(0.55, 190)), (0.0, band(noise(int(SR * 0.9)), 200, 900) * hump(int(SR * 0.9), 0.05, 0.6) * 0.35))

def requin(p):
    """Requins : grondement qui monte et mâchoire qui claque."""
    d = 1.1
    n = t(d)
    growl = voice((62 + 55 * np.sin(np.pi * n / d) ** 2) * p, d, 18, 0.07, 23, 0.8) * (0.65 + 0.35 * np.sin(2 * np.pi * 27 * n))
    growl = (growl + band(noise(len(n)), 120, 700) * 0.9) * hump(len(n), 0.3, 0.2)
    m = t(0.12)
    snap = (band(noise(len(m)), 300, 3000) * 4 + np.sin(2 * np.pi * 90 * m) * 2) * env(len(m), 0.001, 0.02)
    return mix((0, growl), (1.02, snap))

def baleine(p):
    """Cétacés : un long chant qui glisse."""
    d = 1.8
    n = t(d)
    f = np.interp(n, [0, 0.35, 0.8, 1.3, d], [180, 330, 250, 420, 300]) * p
    song = voice(f, d, 4, 0.02, 6, 1.8) * hump(len(n), 0.2, 0.3)
    return echo(song, 0.23, 0.45)

def tentacule(p):
    """Céphalopodes : plainte mouillée qui gargouille."""
    d = 1.3
    n = t(d)
    moan = voice((140 - 55 * n / d + 25 * np.sin(2 * np.pi * 3 * n)) * p, d, 6, 0.09, 11, 1.3)
    wobble = 0.55 + 0.45 * np.sin(2 * np.pi * (9 + 6 * n) * n)
    y = moan * wobble * hump(len(n), 0.15, 0.35)
    for k in range(14):
        b = t(0.06)
        i = int(rng.uniform(0, d - 0.1) * SR)
        y[i:i + len(b)] += np.sin(2 * np.pi * (rng.uniform(200, 500) + 2500 * b) * p * b) * env(len(b), 0.004, 0.03) * 0.6
    return y

def serpent(p):
    """Serpents et reptiles : sifflement puis rugissement."""
    a = t(0.5)
    hiss = band(noise(len(a)), 2200, 6500) * hump(len(a), 0.6, 0.2) * 1.6
    d = 1.0
    n = t(d)
    roar = voice(np.interp(n, [0, 0.2, d], [90, 210, 75]) * p, d, 16, 0.08, 19, 0.75)
    roar = (roar + band(noise(len(n)), 250, 1600) * 1.2) * hump(len(n), 0.12, 0.45)
    return mix((0, hiss), (0.38, roar))

def colosse(p):
    """Géants de pierre et gouffres : coups sourds et grondement."""
    d = 1.6
    n = t(d)
    rumble = (band(noise(len(n)), 50, 260) * 1.6 + voice((52 - 12 * n / d) * p, d, 10, 0.03, 7, 0.9)) * hump(len(n), 0.25, 0.4)
    hit = lambda: voice((130 * np.exp(-t(0.45) * 4) + 45) * p, 0.45, 5) * env(len(t(0.45)), 0.002, 0.13) * 1.8
    return mix((0, rumble), (0.05, hit()), (0.55, hit()))

def astre(p):
    """Créatures des étoiles : accord irréel qui monte, puis s'évanouit."""
    d = 1.6
    n = t(d)
    y = sum(voice((f + 90 * n / d) * p, d, 2, 0.015, r, 2) * g for f, r, g in ((220, 5, 1), (331, 6.3, .7), (442, 4.1, .5), (663, 7.7, .3)))
    y *= hump(len(n), 0.35, 0.45) * (0.75 + 0.25 * np.sin(2 * np.pi * 13 * n))
    return echo(y, 0.17, 0.5)

def monde(x, w):
    """Le même animal ne sonne pas pareil d'un monde à l'autre."""
    n = np.arange(len(x)) / SR
    if w == 0:  # la mer : sous l'eau, avec un peu d'écho
        return echo(band(x, 40, 3200), 0.11, 0.35, 2, 0.3)
    if w == 1:  # préhistoire : plus rauque, résonne loin
        return echo(band(crest(x, 2.2), 40, 4200) * (0.8 + 0.2 * np.sin(2 * np.pi * 38 * n)), 0.19, 0.45, 3, 0.6)
    if w == 2:  # volcan : saturé, avec des crépitements
        y = crest(x, 3.4)
        loud = band(np.abs(y), 0.1, 12)
        sparks = (rng.random(len(y)) > 0.9975) * noise(len(y))
        return echo(y + band(sparks, 1200, 6000) * 6 * np.clip(loud, 0, 1), 0.08, 0.3, 2, 0.2)
    # astral : dédoublé et scintillant
    return echo(x * (0.7 + 0.3 * np.cos(2 * np.pi * 61 * n)) + x * 0.4, 0.14, 0.55, 5, 0.9)

# Famille -> (fonction, mondes où elle vit). La table des boss est dans lib/data/boss_voices.dart.
# La hauteur baisse un peu dans les mondes lointains.
for fam, worlds in {carapace: (0, 1, 2, 3), poisson: (0, 3), requin: (0, 1, 2, 3), baleine: (0, 1, 3),
                    tentacule: (0, 1, 2, 3), serpent: (0, 1, 2, 3), colosse: (0, 2), astre: (3,)}.items():
    for w in worlds:
        y = monde(fam((1.0, 0.82, 0.9, 1.3)[w]), w)
        y[-600:] *= np.linspace(1, 0, 600)
        save('cri_%s_%d' % (fam.__name__, w), y, 0.85)

# Une annonce par variante rare.
save('var_argente', mix((0, bell(2349, 0.4, 0.14)), (0.09, bell(3136, 0.5, 0.18))), 0.5)
save('var_dore', mix(*[(i * 0.07, bell(f, 0.7, 0.28)) for i, f in enumerate([784, 988, 1175, 1568])]), 0.65)
save('var_arcEnCiel', mix(*[(i * 0.055, bell(f, 0.55, 0.2) * 0.8) for i, f in enumerate([523, 659, 784, 932, 1046, 1319, 1568, 2093])]), 0.65)
n = t(1.3)
ghost = sum(np.sin(2 * np.pi * np.cumsum(f * (1 + 0.025 * np.sin(2 * np.pi * 5 * n))) / SR) for f in (622, 740, 933))
save('var_fantome', echo(ghost * hump(len(n), 0.35, 0.5), 0.2, 0.45), 0.5)
sq = lambda f, d: np.sign(np.sin(2 * np.pi * f * t(d))) * env(len(t(d)), 0.002, d / 2) * 0.35 + bell(f * 2, d, d / 2) * 0.6
save('var_shiny', mix(*[(i * 0.08, sq(f, 0.13)) for i, f in enumerate([988, 1319, 988, 1760])], (0.34, bell(2637, 0.9, 0.35))), 0.6)

# Ambiances sous l'eau des mondes 2 à 4 (boucles de 8 s ; la mer garde ambiance_fond).
L = int(8 * SR)

def put(y, at, x):
    """Pose [x] dans la boucle : ce qui dépasse la fin revient au début."""
    i = int(at * SR)
    np.add.at(y, (i + np.arange(len(x))) % L, x)

def bed(lo, hi, level):
    x = band(noise(L), lo, hi)
    return x / np.std(x) * level

def bubble(f, d=0.09):
    b = t(d)
    return np.sin(2 * np.pi * (f + 2200 * b) * b) * env(len(b), 0.008, d / 2.5)

beat_n = np.arange(L) / SR

# Préhistoire : marais qui bouillonne, appels lointains de grandes bêtes.
y = bed(30, 180, 0.12)
for k in range(26):
    at = rng.uniform(0, 8)
    for j in range(int(rng.integers(1, 5))):
        put(y, at + j * 0.07, bubble(rng.uniform(140, 320)) * 0.2)
for at, p in ((1.2, 1.0), (5.3, 0.8)):
    n = t(1.6)
    call = voice(np.interp(n, [0, 0.5, 1.6], [110, 165, 95]) * p, 1.6, 4, 0.03, 8, 1.6) * hump(len(n), 0.3, 0.5)
    put(y, at, band(echo(call, 0.3, 0.5), 60, 700) * 0.16)
save('ambiance_fond_1', y, 0.24)

# Volcan : grondement de lave, crépitements, jets de vapeur.
y = bed(25, 120, 0.2) * (0.75 + 0.25 * np.sin(2 * np.pi * 3 * beat_n / 8))
for k in range(140):
    c = t(0.012)
    put(y, rng.uniform(0, 8), band(noise(len(c)), 1000, 5000) * env(len(c), 0.001, 0.003) * rng.uniform(0.1, 0.45))
for at in (0.8, 3.9, 6.4):
    n = t(1.1)
    put(y, at, band(noise(len(n)), 900, 2600) * hump(len(n), 0.15, 0.7) * 0.09)
for at in (2.2, 5.0):
    put(y, at, bubble(70, 0.3) * 0.6)
save('ambiance_fond_2', y, 0.26)

# Astral : nappe qui flotte et petites étoiles qui tintent.
y = bed(200, 900, 0.025)
for f, k, g in ((110, 1, .14), (165, 2, .1), (220.25, 3, .08), (330.5, 1, .05), (494, 2, .03)):
    y += np.sin(2 * np.pi * f * beat_n) * g * (0.6 + 0.4 * np.sin(2 * np.pi * k * beat_n / 8 + f))
for k in range(11):
    f = float(rng.choice([1319, 1480, 1760, 1976, 2217, 2637]))
    put(y, k * 8 / 11 + rng.uniform(0, 0.4), echo(bell(f, 0.8, 0.25), 0.24, 0.45) * rng.uniform(0.03, 0.08))
save('ambiance_fond_3', y, 0.22)

# Le passage en Apex (lib/game/apex_rage.dart) : un son à lui, qui ne ressemble à aucun cri de boss. Coup de tonnerre,
# deux sirènes de guerre qui grimpent et grincent, puis un grondement haché.
rng = np.random.default_rng(31)
n = t(0.5)
coup = crest(voice(45 + 120 * np.exp(-n / 0.05), 0.5, 6) + band(noise(len(n)), 60, 1800) * np.exp(-n / 0.07) * 2, 2.5) * env(len(n), 0.002, 0.16)
def sirene(d, bas, haut):
    n = t(d)
    f = bas + (haut - bas) * np.clip(n / (d * 0.7), 0, 1) ** 0.6
    y = voice(f, d, 14, 0.012, 13, 0.7) + voice(f * 1.414, d, 10, 0.012, 11, 0.8) * 0.7
    return crest(y, 2.6) * hump(len(n), 0.06, 0.2)
d = 0.9
n = t(d)
grogne = voice(np.interp(n, [0, 0.2, d], [95, 130, 55]), d, 24, 0.1, 29, 0.6) + band(noise(len(n)), 300, 2500) * 1.5
grogne = crest(grogne * (0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 24 * n))), 2.8) * hump(len(n), 0.08, 0.45)
y = np.zeros(int(SR * 2.0))
for at, x in ((0, coup), (0.04, sirene(0.38, 220, 370) * 0.6), (0.46, sirene(0.62, 262, 523) * 0.7), (1.02, grogne * 0.85)):
    y[int(at * SR):int(at * SR) + len(x)] += x
y = echo(band(y, 45, 7000), 0.13, 0.3, 2, 0.3)
y[-900:] *= np.linspace(1, 0, 900)
save('apex_cri', y, 0.95)
