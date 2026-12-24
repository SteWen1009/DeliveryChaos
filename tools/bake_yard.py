"""Zeichnet die Bodenmarkierungen, Rauschtexturen, Stationsfelder, Logos und Brandflecken des Industriehofs.

    python tools/bake_yard.py          (braucht Pillow und numpy; nur nötig, wenn sich das Layout in yard.gd ändert)

Ergebnis: assets/t/yard/mask.png  R = weiße Farbe, G = gelbe Farbe, B = Betonfläche, A = 1 - (Reifenspuren, Öl, Flicken)
          assets/t/yard/noise.png RGBA = kachelbares Rauschen (grob, mittel, fein, sehr fein)
          assets/t/st/1..8.png    aufgemalte Stationsfelder (Decals)
"""
import math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HX, HZ = 62.0, 44.0
W = 8192
S = W / (2 * HX)
H = int(round(2 * HZ * S))
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "t")
FONT = "C:/Windows/Fonts/bahnschrift.ttf"
random.seed(5)
rng = np.random.default_rng(7)

def P(x, z): return ((x + HX) * S, (z + HZ) * S)

def font(size, name="Bold Condensed"):
    f = ImageFont.truetype(FONT, int(size))
    try: f.set_variation_by_name(name)
    except Exception: pass
    return f

def spectrum(n, lo, hi, beta, seed):
    """Kachelbares Rauschen über gefiltertes weißes Rauschen (FFT)."""
    r = np.random.default_rng(seed)
    f = np.fft.fft2(r.standard_normal((n, n)))
    k = np.fft.fftfreq(n) * n
    kk = np.sqrt(k[None, :] ** 2 + k[:, None] ** 2)
    amp = np.where((kk >= lo) & (kk <= hi), 1.0 / np.maximum(kk, 1) ** (beta / 2.0), 0.0)
    v = np.real(np.fft.ifft2(f * amp))
    v = (v - v.mean()) / v.std()
    return np.clip(0.5 + v * 0.17, 0, 1)

def bake_noise():
    n = 1024
    ch = [spectrum(n, 2, 26, 2.6, 1), spectrum(n, 3, 90, 2.2, 2), spectrum(n, 16, 260, 1.6, 3), spectrum(n, 60, 500, 0.6, 4)]
    a = (np.dstack(ch) * 255).astype(np.uint8)
    Image.fromarray(a, "RGBA").save(f"{OUT}/yard/noise.png")
    # Kräuselung auf Pfützen als Normalmap
    h = spectrum(512, 6, 60, 2.4, 9)
    gx = np.roll(h, -1, 1) - np.roll(h, 1, 1); gy = np.roll(h, -1, 0) - np.roll(h, 1, 0)
    nn = np.dstack([-gx * 14, gy * 14, np.ones_like(h)]); nn /= np.linalg.norm(nn, axis=2, keepdims=True)
    Image.fromarray(((nn * 0.5 + 0.5) * 255).astype(np.uint8)).save(f"{OUT}/yard/ripple.png")

def bake_mask():
    white = Image.new("L", (W, H), 0); yellow = Image.new("L", (W, H), 0)
    conc = Image.new("L", (W, H), 0); dirt = Image.new("L", (W, H), 0)
    dw, dy, dc, dd = (ImageDraw.Draw(i) for i in (white, yellow, conc, dirt))

    def line(d, pts, w, v=255):
        q = [P(*p) for p in pts]
        d.line(q, fill=v, width=max(1, int(w * S)), joint="curve")
    def dash(d, a, b, w, on=2.0, off=2.0, v=255):
        L = math.dist(a, b); ux, uz = (b[0] - a[0]) / L, (b[1] - a[1]) / L; t = 0.0
        while t < L:
            e = min(t + on, L); line(d, [(a[0] + ux * t, a[1] + uz * t), (a[0] + ux * e, a[1] + uz * e)], w, v); t += on + off
    def arc(d, cx, cz, r, a0, a1, w, v=255, n=90):
        line(d, [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cz + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)], w, v)
    def dasharc(d, cx, cz, r, w, on=2.0, off=2.0):
        n = int(2 * math.pi * r / (on + off)); st = 360.0 / n
        for i in range(n): arc(d, cx, cz, r, i * st, i * st + st * on / (on + off), w, n=8)
    def poly(d, pts, v=255): d.polygon([P(*p) for p in pts], fill=v)
    def rot(cx, cz, x, z, a):
        c, s = math.cos(a), math.sin(a); return (cx + x * c + z * s, cz - x * s + z * c)
    def rrect(d, cx, cz, w, h, a, lw=None, v=255):
        q = [rot(cx, cz, x, z, a) for x, z in ((-w/2, -h/2), (w/2, -h/2), (w/2, h/2), (-w/2, h/2))]
        if lw: line(d, q + [q[0], q[1]], lw, v)
        else: poly(d, q, v)
    def hatch(d, cx, cz, w, h, a, step=1.2, lw=0.28):
        im = Image.new("L", (W, H), 0) if False else None
        # Schräge Streifen innerhalb des Rechtecks (45 Grad), von Hand beschnitten
        t = -(w + h) / 2
        while t < (w + h) / 2:
            pts = []
            for u in np.linspace(-h / 2, h / 2, 40):
                x = t + u
                if -w / 2 <= x <= w / 2: pts.append(rot(cx, cz, x, u, a))
            if len(pts) > 1: line(d, [pts[0], pts[-1]], lw)
            t += step
        rrect(d, cx, cz, w, h, a, 0.14)
    def text(d, s, x, z, h, a=0.0, layer=white):
        f = font(h * S * 1.35); bb = f.getbbox(s); t = Image.new("L", (bb[2] + 20, bb[3] + 20), 0)
        ImageDraw.Draw(t).text((10, 10 - bb[1] * 0), s, fill=255, font=f)
        t = t.rotate(math.degrees(a), expand=True, resample=Image.BICUBIC); px, pz = P(x, z)
        layer.paste(255, (int(px - t.width / 2), int(pz - t.height / 2)), t)
    def arrow(d, x, z, a, L=3.2):
        p = [(-.12, L/2), (.12, L/2), (.12, -L*.12), (.42, -L*.12), (0, -L/2), (-.42, -L*.12), (-.12, -L*.12)]
        poly(d, [rot(x, z, u, v, a) for u, v in p])

    # --- Betonflächen ---
    poly(dc, [(-62, -44), (-23, -44), (-23, -13), (-62, -13)])            # Halle
    poly(dc, [(-21, -44), (16, -44), (16, -29.5), (-21, -29.5)])          # Ladezone vor der Fabrik
    poly(dc, [(-22, 24), (22, 24), (22, 38), (-22, 38)])                  # Rampe (Deck)
    dc.ellipse([*P(-6.2, -9.2), *P(6.2, 3.2)], fill=255)                  # Insel
    poly(dc, [(-60, 9), (-22, 9), (-22, 43), (-54, 43), (-60, 36)])       # Tanklager
    poly(dc, [(47, -13), (62, -13), (62, 6), (47, 6)])                    # Ostrampe

    # --- Kreisverkehr ---
    cx, cz = 0.0, -3.0
    arc(dw, cx, cz, 13.6, 18, 72, .16); arc(dw, cx, cz, 13.6, 108, 162, .16)
    arc(dw, cx, cz, 13.6, 198, 252, .16); arc(dw, cx, cz, 13.6, 288, 342, .16)
    dasharc(dw, cx, cz, 9.8, .14, 1.8, 2.2)
    arc(dy, cx, cz, 6.55, 0, 360, .16)
    for i in range(4):
        a = math.radians(45 + 90 * i); arrow(dw, cx + 8.1 * math.cos(a), cz + 8.1 * math.sin(a), -a + math.pi, 2.6)
    # Einmündungen: Haltelinien (gestrichelt) und Zebrastreifen
    for (dx, dz) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        for k in range(-3, 4):
            x, z = cx + dx * 15.4 + dz * k * 1.1, cz + dz * 15.4 + dx * k * 1.1
            rrect(dw, x, z, 2.4 if dx else .55, .55 if dx else 2.4, 0)
    # Straßen: Randlinien und Mittelstriche
    for z in (-7.2, 1.2): line(dw, [(18, z), (46.5, z)], .14); line(dw, [(-46.5, z), (-18, z)], .14)
    dash(dw, (18, -3), (46.5, -3), .14, 3, 3); dash(dw, (-46.5, -3), (-18, -3), .14, 3, 3)
    for x in (-4.2, 4.2): line(dw, [(x, 14.5), (x, 23.2)], .14); line(dw, [(x, -29), (x, -20.6)], .14)
    dash(dw, (0, -29), (0, -20.6), .14, 2, 2)
    for x, a in ((36, math.pi / 2), (-36, -math.pi / 2)): arrow(dw, x, -5.1 if x < 0 else -.9, -a if x < 0 else a, 3.4); arrow(dw, x, -.9 if x < 0 else -5.1, a if x < 0 else -a, 3.4)
    text(dw, "LANGSAM", 27, -.9, .85, math.pi / 2); text(dw, "LANGSAM", -27, -5.1, .85, -math.pi / 2)

    # --- Halle: gelbe Wege ---
    for x in (-55, -51, -48.5, -44.5, -42, -38): line(dy, [(x, -38.4), (x, -19.6)], .12)
    line(dy, [(-59, -17.4), (-24.6, -17.4)], .12); line(dy, [(-59, -40.4), (-37, -40.4)], .12)
    hatch(dy, -42, -13.0, 7.6, 1.2, 0)
    # --- Ladezone / Nordseite ---
    for i in range(5): line(dw, [(-20 + i * 3.2, -43), (-20 + i * 3.2, -38)], .12)
    for x in (4.0, 8.2, 12.4): line(dy, [(x, -43), (x, -31.2)], .14)
    hatch(dy, 14.2, -36.5, 2.4, 11, 0)
    # --- Containerplatz: schräge Stellflächen ---
    a = math.radians(60)
    for i in range(4): rrect(dy, 20 + 8 * i, -35, 6.6, 3.0, a, .13); text(dw, f"C{i+1}", 20 + 8 * i - 2.6, -30.6, .9)
    for i in range(4): rrect(dy, 24 + 8 * i, -20, 6.6, 3.0, -a, .13); text(dw, f"D{i+1}", 24 + 8 * i - 2.6, -15.6, .9)
    dash(dw, (17, -27.5), (49, -27.5), .14, 2.4, 2.4)
    # --- Baustelle: orange/gelbe Sperrflächen, Kreise ---
    hatch(dy, 57.6, 26, 4.2, 9, 0)
    hatch(dy, 26.0, 17.5, 3, 7, 0)
    # --- Tanklager: Sicherheitsringe ---
    for x, z, r in ((-47, 19, 7.2), (-30, 20, 5.6), (-49, 35, 5.8)): arc(dy, x, z, r, 0, 360, .18)
    text(dw, "NICHT RAUCHEN", -38.5, 28.6, 1.1)
    # --- Westseite: Parkplätze ---
    for i in range(6): line(dw, [(-61, -10.5 + 0 * i + i * 0), (-56, -10.5)], .12) if i == 0 else None
    # --- Rampe: Warnstreifen an den Kanten ---
    for z in (24.35, 37.65):
        x = -12.0
        while x < 12: poly(dy, [(x, z - .3), (x + .45, z - .3), (x + .75, z + .3), (x + .3, z + .3)]); x += .9
    for x in (-13.0, 13.0): line(dy, [(x, 26.2), (x, 32.8)], .22)
    for s in (-1, 1): arrow(dy, s * 17, 29.5, s * math.pi / 2, 3.0)
    # --- Vor den Sprungschanzen ---
    for x, s in ((12.9, 1), (-11.9, -1)):
        for k in range(3): arrow(dy, x - s * (k * 2.4 - 1), 8.0 if s > 0 else 10.0, -s * math.pi / 2, 1.9)

    # --- Reifenspuren, Flicken, Öl ---
    def skid(cx, cz, r, a0, a1, v):
        for o in (-.85, .85):
            n = 40
            for i in range(n):
                t0, t1 = i / n, (i + 1) / n; k = math.sin(math.pi * (t0 + t1) / 2) ** .6
                A = [math.radians(a0 + (a1 - a0) * t) for t in (t0, t1)]
                line(dd, [(cx + (r + o) * math.cos(q), cz + (r + o) * math.sin(q)) for q in A], .24, int(v * k))
    for _ in range(26):
        skid(random.uniform(-45, 45), random.uniform(-32, 30), random.uniform(5, 26), (b := random.uniform(0, 360)), b + random.uniform(25, 80), random.randint(35, 105))
    for _ in range(18): skid(0, -3, random.uniform(7.4, 13), (b := random.uniform(0, 360)), b + random.uniform(20, 70), random.randint(30, 90))
    for _ in range(26):   # ausgebesserte Stellen: dunklere, rechteckige Flicken
        x, z = random.uniform(-58, 58), random.uniform(-40, 40); rrect(dd, x, z, random.uniform(1.2, 5), random.uniform(1, 2.6), random.choice((0, 0, .1, math.pi / 2)), None, random.randint(28, 62))
    dirt = dirt.filter(ImageFilter.GaussianBlur(1.6)); dd = ImageDraw.Draw(dirt)
    oil = Image.new("L", (W, H), 0); do = ImageDraw.Draw(oil)
    for _ in range(120):
        x, z = P(random.uniform(-60, 60), random.uniform(-42, 42)); r = random.uniform(.05, .55) * S
        do.ellipse([x - r, z - r * random.uniform(.6, 1), x + r, z + r], fill=random.randint(50, 150))
    oil = oil.filter(ImageFilter.GaussianBlur(5))
    dirt = Image.fromarray(np.maximum(np.asarray(dirt), np.asarray(oil)))
    conc = conc.filter(ImageFilter.GaussianBlur(2))
    size = (4096, int(round(4096 * HZ / HX)) // 4 * 4)
    chans = [im.resize(size, Image.LANCZOS) for im in (white, yellow, conc, Image.eval(dirt, lambda v: 255 - v))]
    Image.merge("RGBA", chans).save(f"{OUT}/yard/mask.png", optimize=True)

COL = ["e5484d", "f5873b", "f2c230", "2fb67c", "35b6e8", "4a66f0", "9b5de5", "ee5fb0"]

def worn(alpha, seed, amount):
    """Farbauftrag altern: Abrieb über mehrere Rauschbänder."""
    n = alpha.shape[0]
    a = spectrum(n, 2, 40, 2.0, seed); b = spectrum(n, 40, 420, .8, seed + 50)
    w = np.clip((a * .55 + b * .75 - amount) * 5.5 + .5, 0, 1)
    return alpha * (0.12 + .88 * w)

def bake_stations():
    N = 1024; m = N / 7.6
    for i in range(8):
        c = tuple(int(COL[i][k:k+2], 16) for k in (0, 2, 4)); base = np.zeros((N, N, 3), np.float32); base[:] = np.array(c, np.float32) * np.array([.82, .82, .82])
        field = Image.new("L", (N, N), 0); d = ImageDraw.Draw(field); o = .3 * m
        d.rectangle([o, o, N - o, N - o], fill=205)
        wh = Image.new("L", (N, N), 0); dw = ImageDraw.Draw(wh)
        dw.rectangle([o, o, N - o, N - o], outline=255, width=int(.2 * m))
        f = font(4.3 * m); s = str(i + 1); bb = dw.textbbox((0, 0), s, font=f)
        dw.text((N / 2 - (bb[0] + bb[2]) / 2, N / 2 - (bb[1] + bb[3]) / 2), s, fill=255, font=f)
        for sx in (0, 1):   # Eckwinkel
            for sz in (0, 1):
                x, z = (o + .55 * m, N - o - .55 * m)[sx], (o + .55 * m, N - o - .55 * m)[sz]; l = .8 * m * (1 if sx == 0 else -1); q = .8 * m * (1 if sz == 0 else -1)
                dw.line([(x + l, z), (x, z), (x, z + q)], fill=255, width=int(.12 * m))
        wa = np.asarray(wh).astype(np.float32) / 255; fa = np.asarray(field).astype(np.float32) / 255
        rgb = base * (1 - wa[..., None]) + np.array([214, 211, 200], np.float32) * wa[..., None]
        al = worn(np.maximum(fa, wa), 20 + i, .50)
        Image.fromarray(np.dstack([rgb, al * 255]).clip(0, 255).astype(np.uint8)).save(f"{OUT}/st/{i+1}.png", optimize=True)

def bake_logos():
    """Aufschriften für Container und Tanks: 4 x 4 Felder zu je 1024 x 256 (Alpha = Farbe)."""
    im = Image.new("L", (2048, 2048), 0); d = ImageDraw.Draw(im)
    names = [("NORDLOG", "SemiBold Condensed"), ("KRAUTMANN", "Bold"), ("BLASTEX", "Bold SemiCondensed"), ("ALPINA CARGO", "Bold Condensed"),
             ("DELIVERY CHAOS", "Bold Condensed"), ("DONAU LINE", "SemiBold"), ("T1", "Bold"), ("T2", "Bold"), ("T3", "Bold"), ("HTL HAFEN", "Bold Condensed"),
             ("EXPLOSIV", "Bold"), ("LAGER 07", "Bold Condensed"), ("TNT TRANS", "Bold"), ("WERK SUED", "Bold Condensed"), ("OSTKAI 4", "Bold"), ("RUHIG BLUT", "Bold Condensed")]
    for i, (s, st) in enumerate(names):
        x0, y0 = (i % 2) * 1024, (i // 2) * 256; sz = 210
        while True:
            f = font(sz, st); bb = f.getbbox(s)
            if bb[2] - bb[0] < 960 and bb[3] - bb[1] < 200: break
            sz -= 6
        d.text((x0 + 512 - (bb[0] + bb[2]) / 2, y0 + 128 - (bb[1] + bb[3]) / 2), s, fill=255, font=f)
    im.save(f"{OUT}/yard/logos.png", optimize=True)

def bake_scorch():
    N = 1024; yy, xx = np.mgrid[0:N, 0:N] / N * 2 - 1; r = np.hypot(xx, yy); a = np.arctan2(yy, xx)
    st = spectrum(N, 2, 200, 1.6, 77); ray = np.interp((a + np.pi) / (2 * np.pi) * 720 % 720, np.arange(720), np.convolve(np.random.default_rng(3).random(720 + 8), np.ones(9) / 9, "valid"))
    v = np.clip(1.25 - r * (1.05 + .7 * (ray - .5) * 2.2), 0, 1) ** 1.3 * np.clip(.35 + st * 1.1, 0, 1)
    v *= np.clip((1 - r) * 6, 0, 1)
    rgb = np.dstack([18 + 22 * (1 - v), 15 + 18 * (1 - v), 13 + 15 * (1 - v)])
    Image.fromarray(np.dstack([rgb, np.clip(v * 1.25, 0, .97) * 255]).astype(np.uint8)).save(f"{OUT}/yard/scorch.png", optimize=True)

def bake_arrow():
    """Lichtprojektion des Richtungspfeils (weich, mit Punktraster wie ein LED-Strahler)."""
    im = Image.new("L", (256 * 4, 384 * 4), 0); d = ImageDraw.Draw(im); q = 4
    d.polygon([(128 * q, 22 * q), (232 * q, 160 * q), (168 * q, 160 * q), (168 * q, 350 * q), (88 * q, 350 * q), (88 * q, 160 * q), (24 * q, 160 * q)], fill=255)
    a = np.asarray(im.filter(ImageFilter.GaussianBlur(14)).resize((256, 384), Image.LANCZOS)).astype(np.float32) / 255
    yy, xx = np.mgrid[0:384, 0:256]; a *= .86 + .14 * np.cos(yy * .55); a *= np.clip((384 - yy) / 130, .25, 1)
    v = (a * 255).clip(0, 255).astype(np.uint8)
    Image.fromarray(np.dstack([v, v, v, v])).save(f"{OUT}/yard/arrow.png")

def bake_puff():
    """Rauchwolken 2 x 2: 3D-Rauschen in einer Kugel, von vorn aufsummiert (weiche, echte Rauchdichte) + Normalmap."""
    N, M = 512, 160; out = np.zeros((2 * N, 2 * N), np.float32); hgt = np.zeros_like(out)
    zz, yy, xx = np.mgrid[0:M, 0:M, 0:M] / (M - 1) * 2 - 1; r = np.sqrt(xx ** 2 + yy ** 2 + zz ** 2)
    f = np.fft.fftfreq(M) * M; fr = np.fft.rfftfreq(M) * M
    k = np.sqrt(f[:, None, None] ** 2 + f[None, :, None] ** 2 + fr[None, None, :] ** 2)
    amp = np.where((k > 1.6) & (k < 70), np.maximum(k, 1) ** -2.45, 0)
    for i in range(4):
        rng = np.random.default_rng(40 + i)
        n = np.fft.irfftn(np.fft.rfftn(rng.standard_normal((M, M, M))) * amp, s=(M, M, M), axes=(0, 1, 2)); n /= n.std()
        d = np.clip((0.66 - r + n * .15) * 5.0, 0, 1) * np.clip((0.97 - r) * 5, 0, 1)
        a = 1 - np.exp(-d.sum(0) * (2 / M) * 3.4)
        tr = np.exp(-np.cumsum(d, 0) * (2 / M) * 5); depth = (d * tr * (1 - zz)).sum(0) / np.maximum((d * tr).sum(0), 1e-3)
        up = lambda q: np.asarray(Image.fromarray(q.astype(np.float32)).resize((N, N), Image.BICUBIC))
        sl = (slice((i // 2) * N, (i // 2 + 1) * N), slice((i % 2) * N, (i % 2 + 1) * N))
        out[sl] = up(a); hgt[sl] = up(np.clip(depth, 0, 2) * np.clip(a * 3, 0, 1))
    a = np.clip(out, 0, 1); w = 205 + 50 * a
    Image.fromarray(np.dstack([w, w, w, a * 255]).clip(0, 255).astype(np.uint8)).save(f"{OUT}/yard/puff.png", optimize=True)
    h = np.asarray(Image.fromarray((hgt * 120).clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(6))).astype(np.float32) / 120
    gx = np.roll(h, -2, 1) - np.roll(h, 2, 1); gy = np.roll(h, -2, 0) - np.roll(h, 2, 0)
    nn = np.dstack([-gx * 26, gy * 26, np.ones_like(h)]); nn /= np.linalg.norm(nn, axis=2, keepdims=True)
    Image.fromarray(((nn * .5 + .5) * 255).astype(np.uint8)).save(f"{OUT}/yard/puff_n.png", optimize=True)

if __name__ == "__main__":
    import sys
    which = sys.argv[1:] or ["noise", "mask", "stations", "logos", "scorch", "puff", "arrow"]
    for w in which: globals()["bake_" + w]()
