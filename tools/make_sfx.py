"""Erzeugt die künstlichen Klänge des Bombenspiels (nur numpy). Aufruf: python tools/make_sfx.py"""
import wave
import numpy as np

SR = 44100
OUT = "assets/audio/sfx/"
rng = np.random.default_rng(5)


def t(sec):
    return np.arange(int(sec * SR)) / SR


def save(name, x, peak=0.9):
    x = np.asarray(x, np.float64)
    x = x / max(1e-9, np.abs(x).max()) * peak
    ch = 1 if x.ndim == 1 else x.shape[1]
    with wave.open(OUT + name + ".wav", "wb") as w:
        w.setnchannels(ch); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def band(n, lo, hi, slope=0.0):
    """Rauschen im Band lo..hi Hz (über FFT, dadurch nahtlos wiederholbar)."""
    f = np.fft.rfftfreq(n, 1 / SR)
    a = np.exp(-((np.log(np.maximum(f, 1) / np.sqrt(lo * hi))) / (0.5 * np.log(hi / lo))) ** 4) * np.maximum(f, 20) ** slope
    return np.fft.irfft(a * np.exp(2j * np.pi * rng.random(len(f))), n)


def norm(x):
    return x / np.abs(x).max()


def tail(x, sec, amount, damp=2600):
    """Hall: Faltung mit abklingendem Rauschen."""
    n = int(sec * SR)
    ir = band(n, 60, damp) * np.exp(-t(sec) * 5.5 / sec)
    ir /= np.sqrt((ir ** 2).sum())
    m = len(x) + n
    wet = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)
    dry = np.concatenate([x, np.zeros(n)])
    return dry + wet * amount


# Piepser des Zünders
x = t(0.075); e = np.minimum(1, x / .002) * np.minimum(1, (x[-1] - x) / .012)
save("beep", (np.sin(2 * np.pi * 2960 * x) + .28 * np.sin(2 * np.pi * 8880 * x) + .12 * np.sin(2 * np.pi * 5920 * x)) * e, .55)

# Stahldeckel schlägt zu
x = t(1.1); s = np.zeros_like(x)
for f, a, d in [(171, 1, 5), (263, .8, 6), (418, .9, 7), (593, .7, 8), (811, .55, 9), (1207, .5, 11), (1733, .35, 14), (2411, .25, 18), (3307, .18, 24)]:
    s += a * np.sin(2 * np.pi * f * x + rng.random() * 6) * np.exp(-x * d)
s += norm(band(len(x), 200, 5000)) * np.exp(-x * 60) * 3
save("clang", tail(s, .7, .35))

# dumpfer Knall in der Kammer
x = t(1.0)
s = np.sin(2 * np.pi * (34 * x + 40 * (1 - np.exp(-x * 11)) / 11)) * np.exp(-x * 5) * 1.6
s += norm(band(len(x), 45, 420, -.4)) * np.exp(-x * 9) * 1.1 + norm(band(len(x), 400, 2200)) * np.exp(-x * 38) * .35
save("thump", tail(s, 1.2, .45, 700))

# Tiefbass und Nachhall der großen Explosion
x = t(3.4); a = np.minimum(1, x / .004)
s = np.sin(2 * np.pi * (24 * x + 62 * (1 - np.exp(-x * 7)) / 7)) * np.exp(-x * 1.7) * 1.5
s += norm(band(len(x), 30, 260, -.6)) * np.exp(-x * 1.9) * 1.7
s += norm(band(len(x), 250, 6000, -.3)) * np.exp(-x * 9) * 1.4
crack = norm(band(len(x), 900, 9000)) * np.exp(-x * 45) * 1.2
rub = norm(band(len(x), 300, 3500)) * (np.maximum(0, norm(band(len(x), 3, 22))) ** 2) * np.exp(-np.maximum(0, x - .5) * 1.6) * np.minimum(1, x / .5) * .5
save("boom_low", np.tanh(tail((s + crack + rub) * a, 2.6, .5, 1500) * 1.5))

# Herzschlag
x = t(.75); s = np.zeros_like(x)
for o, a in [(0, 1), (.21, .72)]:
    y = np.maximum(0, x - o); s += (x >= o) * a * np.sin(2 * np.pi * (41 * y + 30 * (1 - np.exp(-y * 26)) / 26)) * np.exp(-y * 17)
save("heart", s, .95)

# Kohlensäure: Kühlspray friert die Zünder ein
x = t(1.5); s = norm(band(len(x), 1500, 12000, .2)) * np.minimum(1, x / .03) * np.exp(-np.maximum(0, x - .25) * 3.2)
s += norm(band(len(x), 200, 900)) * np.exp(-x * 5) * .5
for f, o in [(2093, .25), (2637, .36), (3136, .47), (4186, .60)]:
    y = np.maximum(0, x - o); s += (x >= o) * .22 * np.sin(2 * np.pi * f * y) * np.exp(-y * 6)
save("freeze", s, .8)

# Wind und fernes Industriebrummen (Schleife, stereo)
n = 14 * SR; x = np.arange(n) / SR; ch = []
hum = sum(a * np.sin(2 * np.pi * round(f * 14) / 14 * x) for f, a in [(50, .5), (100, .32), (150, .12), (237, .05)])
for c in range(2):
    g = norm(band(n, .08, .5)); g = .55 + .45 * g
    w = norm(band(n, 120, 900, -.7)) * g + norm(band(n, 900, 3800, -.6)) * g ** 3 * .22
    ch.append(w + hum * .10 + norm(band(n, 40, 140, -.3)) * .22)
save("wind", np.stack(ch, 1), .6)

# Alarmton, wenn es sehr knapp wird
x = t(.5); s = np.sign(np.sin(2 * np.pi * np.where(x < .25, 740, 587) * x)) * .5 + np.sin(2 * np.pi * np.where(x < .25, 740, 587) * x)
e = np.minimum(1, x / .01) * np.minimum(1, (.5 - x) / .02)
f = np.fft.rfft(s * e); q = np.fft.rfftfreq(len(x), 1 / SR); s = np.fft.irfft(f / (1 + (q / 2600) ** 4), len(x))
save("alarm", tail(s, .5, .3), .6)
print("ok")
