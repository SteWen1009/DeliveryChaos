"""Zeichnet die Bodenmarkierungen der Lagerhalle.

    python tools/bake_hall.py          (braucht Pillow und numpy; nur nötig, wenn sich das Layout in warehouse.gd ändert)

Ergebnis: assets/t/hall/mask.png  R = weiße Farbe, G = gelbe Farbe, B = grüner Gehweg, A = 1 - (Reifenspuren, Öl)
"""
import math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HX, HZ = 56.0, 40.0
W = 8192
S = W / (2 * HX)
H = int(round(2 * HZ * S))
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "t", "hall")
FONT = "C:/Windows/Fonts/bahnschrift.ttf"
random.seed(8)
PI = math.pi

white, yellow, green, dirt = (Image.new("L", (W, H), 0) for _ in range(4))
dw, dy, dg, dd = (ImageDraw.Draw(i) for i in (white, yellow, green, dirt))

def P(x, z): return ((x + HX) * S, (z + HZ) * S)
def rot(cx, cz, x, z, a):
    c, s = math.cos(a), math.sin(a); return (cx + x * c + z * s, cz - x * s + z * c)
def line(d, pts, w, v=255): d.line([P(*p) for p in pts], fill=v, width=max(1, int(w * S)), joint="curve")
def poly(d, pts, v=255): d.polygon([P(*p) for p in pts], fill=v)
def rect(d, x0, z0, x1, z1, v=255): poly(d, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], v)
def rrect(d, cx, cz, w, h, a, lw=None, v=255):
    q = [rot(cx, cz, x, z, a) for x, z in ((-w/2, -h/2), (w/2, -h/2), (w/2, h/2), (-w/2, h/2))]
    if lw: line(d, q + [q[0], q[1]], lw, v)
    else: poly(d, q, v)
def dash(d, a, b, w, on=1.2, off=1.2):
    L = math.dist(a, b); ux, uz = (b[0] - a[0]) / L, (b[1] - a[1]) / L; t = 0.0
    while t < L:
        e = min(t + on, L); line(d, [(a[0] + ux * t, a[1] + uz * t), (a[0] + ux * e, a[1] + uz * e)], w); t += on + off
def arc(d, cx, cz, r, a0, a1, w, v=255, n=60):
    line(d, [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cz + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)], w, v)
def hatch(d, cx, cz, w, h, a, step=.9, lw=.22):
    t = -(w + h) / 2
    while t < (w + h) / 2:
        pts = [rot(cx, cz, t + u, u, a) for u in np.linspace(-h / 2, h / 2, 40) if -w / 2 <= t + u <= w / 2]
        if len(pts) > 1: line(d, [pts[0], pts[-1]], lw)
        t += step
    rrect(d, cx, cz, w, h, a, .12)
def text(img, s, x, z, h, a=0.0):
    f = ImageFont.truetype(FONT, int(h * S * 1.35)); f.set_variation_by_name("Bold Condensed")
    bb = f.getbbox(s); t = Image.new("L", (bb[2] + 20, bb[3] + 20), 0); ImageDraw.Draw(t).text((10, 10), s, fill=255, font=f)
    t = t.rotate(math.degrees(a), expand=True, resample=Image.BICUBIC); px, pz = P(x, z)
    img.paste(255, (int(px - t.width / 2), int(pz - t.height / 2)), t)
def arrow(d, x, z, a, L=2.6):
    p = [(-.10, L/2), (.10, L/2), (.10, -L*.12), (.36, -L*.12), (0, -L/2), (-.36, -L*.12), (-.10, -L*.12)]
    poly(d, [rot(x, z, u, v, a) for u, v in p])
def walker(x, z, h, a=0.0):   # Fußgängersymbol
    def q(u, v): return rot(x, z, u * h, v * h, a)
    c = q(.02, -.42); r = .075 * h; dw.ellipse([*P(c[0] - r, c[1] - r), *P(c[0] + r, c[1] + r)], fill=255)
    for a0, b0, w in (((0, -.30), (-.02, .02), .13), ((-.02, 0), (.13, .22), .075), ((.13, .22), (.16, .46), .065), ((-.02, 0), (-.08, .22), .075), ((-.08, .22), (-.2, .44), .065),
                      ((0, -.28), (.15, -.12), .055), ((.15, -.12), (.24, -.02), .05), ((0, -.28), (-.14, -.12), .055), ((-.14, -.12), (-.16, .02), .05)):
        line(dw, [q(*a0), q(*b0)], w * h)
def path(pts, w):             # grüner Gehweg mit weißen Rändern
    for (a, b) in zip(pts, pts[1:]):
        L = math.dist(a, b); ux, uz = (b[0] - a[0]) / L, (b[1] - a[1]) / L; nx, nz = -uz * w / 2, ux * w / 2; e = w / 2
        poly(dg, [(a[0] + nx - ux * e, a[1] + nz - uz * e), (b[0] + nx + ux * e, b[1] + nz + uz * e), (b[0] - nx + ux * e, b[1] - nz + uz * e), (a[0] - nx - ux * e, a[1] - nz - uz * e)])

# --- Gehwege ---
path([(-55.0, -13.0), (-55.0, 0.2)], 1.4); path([(-55.0, 9.9), (-55.0, 13.0)], 1.4)
path([(-31.6, -29.0), (-15.4, -29.0)], 1.5); path([(-15.4, -29.0), (-15.4, -36.5)], 1.5)
path([(-40.0, 26.8), (27.0, 26.8)], 1.5)
path([(29.9, -10.5), (29.9, 15.0)], 1.4)
for x, z, a in ((-55, -7, 0), (-24, -29, PI / 2), (-28, 26.8, PI / 2), (2, 26.8, PI / 2), (22, 26.8, PI / 2), (29.9, 0, 0), (29.9, 10, 0)): walker(x, z, 1.15, a)

# --- Regalgassen ---
for x in (-46.7, -43.3, -39.2, -35.8): line(dy, [(x, -35.4), (x, -14.6)], .1)
for z in (-11.75, -8.25): line(dy, [(-51.0, z), (-32.6, z)], .1)
text(white, "A", -41.3, -13.4, 1.5); text(white, "B", -33.6, -13.4, 1.5); text(white, "C", -31.6, -10, 1.5)
for x, z, a in ((-41.3, -24, 0), (-41.3, -31, 0), (-34, -22, PI), (-50, -18, PI)): arrow(dw, x, z, a)
# --- Hauptfahrwege ---
for z in (-7.3, -20.6): dash(dw, (-30.5, z), (-4.0 if z > -10 else 24, z), .1, 1.6, 1.6)
line(dy, [(-31, 12.6), (33.5, 12.6)], .1); line(dy, [(-31, 16.9), (33.5, 16.9)], .1)
for x in (-24, -10, 8, 24): arrow(dw, x, 14.75, -PI / 2, 2.6)
line(dy, [(28.9, -11.0), (28.9, 12.6)], .1); line(dy, [(33.7, -11.0), (33.7, 12.6)], .1)
for z in (-8, 4): arrow(dw, 31.9, z, 0 if z < 0 else PI, 2.6)
# --- Roboterstrecke: dünne Doppellinie mit Funkmarken ---
def loop(x0, z0, x1, z1, r, w):
    pts = []
    for cx, cz, a0 in ((x1 - r, z0 + r, -90), (x1 - r, z1 - r, 0), (x0 + r, z1 - r, 90), (x0 + r, z0 + r, 180)):
        pts += [(cx + r * math.cos(math.radians(a0 + 90 * i / 24)), cz + r * math.sin(math.radians(a0 + 90 * i / 24))) for i in range(25)]
    line(dw, pts + pts[:2], w)
loop(-30.0, -4.6, -6.0, 6.4, 2.6, .07)
for x in range(-26, -8, 4):
    for z in (-4.6, 6.4): rrect(dw, x, z, .22, .22, 0)
text(white, "ROBOTER", -18, -2.9, .8); text(white, "FREI LASSEN", -18, 4.8, .8)
# --- Verladetore: Bahnen und Nummern ---
for i, x in enumerate((-45.0, -37.5, -30.0, -18.5, 5.0, 12.5, 20.0, 27.5, 35.0)):
    for s in (-1, 1): line(dy, [(x + s * 1.75, 18.2), (x + s * 1.75, 27.6)], .1)
    text(white, str(i + 1), x, 19.4, 1.5)
hatch(dy, -24.6, 23.0, 4.4, 8.6, 0); hatch(dy, 41.2, 23.2, 3.4, 7.6, 0)
# --- Verladebühne ---
for x0, z0, x1, z1 in ((32.3, -37.6, 32.3, -35.3), (32.3, -28.7, 32.3, -20.3), (32.3, -20.3, 39.8, -20.3), (46.2, -20.3, 55.6, -20.3)):
    n = int(max(abs(x1 - x0), abs(z1 - z0)) / .8)
    for i in range(n):
        x, z = x0 + (x1 - x0) * (i + .3) / n, z0 + (z1 - z0) * (i + .3) / n; rrect(dy, x, z, .5 if x0 == x1 else .34, .34 if x0 == x1 else .5, .6)
arrow(dy, 27.5, -32, -PI / 2, 2.6); arrow(dy, 43, -15.5, 0, 2.6)
# --- Kühlhaus, Übergänge, Sperrflächen ---
hatch(dy, 33.9, 4.0, 1.9, 5.2, 0); hatch(dy, 42.5, 15.0, 5.2, 1.7, 0)
text(white, "GLATT!", 32.4, 9.6, .8, 0); text(white, "GLATT!", 47.6, 15.6, .8, 0)
hatch(dy, -25.5, -24.2, 4.4, 4.4, 0); hatch(dy, 18, -36.2, 7.4, 2.2, 0)
for k in range(3): arrow(dy, 10, -19.6 + k * 1.6, PI, 1.4)
for k in range(3): arrow(dy, 31.0 - k * 1.6, 21.0, PI / 2, 1.4)
for x in (-48, 20):   # Zebrastreifen über die Hauptwege
    for k in range(5): rrect(dw, x, 12.9 + k * .95, 2.2, .5, 0)
for i in range(5):    # schräge Stellplätze
    rrect(dw, -40.5 + i * 3.4, 22.6 - (i % 2) * .6, 1.5, 2.1, .5, .09)

# --- Reifenspuren ---
def skid(cx, cz, r, a0, a1, v, o=.55, w=.13):
    for s in (-o, o):
        for i in range(40):
            t0, t1 = i / 40, (i + 1) / 40; k = math.sin(PI * (t0 + t1) / 2) ** .6
            line(dd, [(cx + (r + s) * math.cos(math.radians(a0 + (a1 - a0) * t)), cz + (r + s) * math.sin(math.radians(a0 + (a1 - a0) * t))) for t in (t0, t1)], w, int(v * k))
for _ in range(120):
    skid(random.uniform(-50, 34), random.uniform(-30, 26), random.uniform(2, 14), (b := random.uniform(0, 360)), b + random.uniform(25, 95), random.randint(25, 95))
for z in (13.6, 15.8, -19.5, -21.6):
    for _ in range(5): line(dd, [(-32, z + random.uniform(-.5, .5)), (30, z + random.uniform(-.5, .5))], .16, random.randint(20, 55))
for _ in range(14): skid(18, 0, random.uniform(6.6, 8.4), (b := random.uniform(-90, 40)), b + random.uniform(20, 70), random.randint(30, 80))
dirt = dirt.filter(ImageFilter.GaussianBlur(1.5))
oil = Image.new("L", (W, H), 0); do = ImageDraw.Draw(oil)
for _ in range(90):
    x, z = P(random.uniform(-54, 54), random.uniform(-37, 27)); r = random.uniform(.03, .32) * S
    do.ellipse([x - r, z - r * random.uniform(.6, 1), x + r, z + r], fill=random.randint(40, 130))
dirt = Image.fromarray(np.maximum(np.asarray(dirt), np.asarray(oil.filter(ImageFilter.GaussianBlur(5)))))
size = (4096, int(round(4096 * HZ / HX)) // 4 * 4)
os.makedirs(OUT, exist_ok=True)
Image.merge("RGBA", [i.resize(size, Image.LANCZOS) for i in (white, yellow, green, Image.eval(dirt, lambda v: 255 - v))]).save(f"{OUT}/mask.png", optimize=True)
