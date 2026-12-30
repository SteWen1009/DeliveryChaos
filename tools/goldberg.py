"""Formt den Goldberg der Karte "Goldmine" (Berg mit zwei Hallen, Durchgang, Lichtschacht) und schreibt die Rohdaten.
Aufruf:  python tools/goldberg.py berg.bin   danach   godot --headless --path . -s tools/goldberg.gd -- berg.bin
"""
import sys, struct
import numpy as np

V = 0.5                                   # Voxel (m)
LO = np.array([-80.0, -2.0, -25.0]); HI = np.array([-15.5, 37.0, 60.0])
OUTLINE = [(-54,-31),(-40,-38),(-14,-37),(4,-40),(32,-38),(53,-31),(58,-8),(55,8),(57,28),(42,39),(14,37),(-10,40),(-36,38),(-54,30),(-52,10),(-57,-8)]
RIDGE = [(-90,9.6),(-46,10.2),(-31,10.4),(-26.6,11.4),(-25.8,15.0),(-27.0,18.8),(-33,20.0),(-46,20.4),(-90,20.6)]   # Fels zwischen den Hallen
FOOT = [(-120,-15.5),(-52,-17.0),(-40,-15.6),(-30,-16.8),(-24.6,-17.6),(-22.8,-13),(-23.4,-4),(-23.6,5),(-24.8,11.5),(-24.2,17),(-23.4,24),(-22.4,31),(-20.5,38),(-20,47),(-30,80),(-120,80)]
PILLARS = [(-27.0,-15.8,2.6),(-52.5,-16.5,4.4),(-22.5,40.5,3.6)]   # x, z, Radius

rng = np.random.default_rng(1849)
def lattice(n=32): return rng.random((n, n, n)).astype(np.float32)
LAT = [lattice() for _ in range(5)]
def noise3(x, y, z, k=0):                 # weiches Wertrauschen -1..1
    L = LAT[k % 5]; n = L.shape[0]
    xi, yi, zi = (np.floor(a).astype(np.int32) for a in (x, y, z))
    fx, fy, fz = (a - b for a, b in ((x, xi), (y, yi), (z, zi)))
    fx, fy, fz = (f * f * f * (f * (f * 6 - 15) + 10) for f in (fx, fy, fz))
    g = lambda i, j, m: L[(xi + i) % n, (yi + j) % n, (zi + m) % n]
    l = lambda a, b, t: a + (b - a) * t
    c = [l(l(g(0,j,m), g(1,j,m), fx), 0, 0) for j in (0,1) for m in (0,1)]
    return l(l(c[0], c[1], fz), l(c[2], c[3], fz), fy) * 2 - 1
def smooth(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def smin(a, b, k): h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1); return b + (a - b) * h - k * h * (1 - h)
def catmull(p, sub=8):                    # wie Terrain.smooth_line (geschlossen)
    out = []; n = len(p); p = np.array(p, float)
    for i in range(n):
        a, b = p[i], p[(i+1) % n]; ta = (b - p[i-1]) * 0.17; tb = (p[(i+2) % n] - a) * 0.17
        for s in np.arange(sub) / sub:
            m = 1 - s; out.append(m**3*a + 3*m*m*s*(a+ta) + 3*m*s*s*(b-tb) + s**3*b)
    return np.array(out)
def poly(x, z, P):                        # Abstand, innen positiv
    d = np.full(x.shape, 1e9); ins = np.zeros(x.shape, bool); n = len(P)
    for i in range(n):
        ax, az = P[i]; bx, bz = P[i-1]; ex, ez = bx-ax, bz-az; wx, wz = x-ax, z-az
        t = np.clip((wx*ex + wz*ez) / (ex*ex + ez*ez), 0, 1); d = np.minimum(d, (wx-ex*t)**2 + (wz-ez*t)**2)
        c = (az > z) != (bz > z)
        with np.errstate(divide='ignore', invalid='ignore'): ins ^= c & (x < (bx-ax)*(z-az)/(bz-az) + ax)
    return np.where(ins, 1, -1) * np.sqrt(d)

ax = [np.arange(LO[i], HI[i] + V * 0.5, V) for i in range(3)]
X, Y, Z = np.meshgrid(*ax, indexing='ij', sparse=False); X, Y, Z = (a.astype(np.float32) for a in (X, Y, Z))
x2, z2 = np.meshgrid(ax[0], ax[2], indexing='ij')
out2 = poly(x2, z2, catmull(OUTLINE)); foot = poly(x2, z2, catmull(FOOT)); ridge = poly(x2, z2, catmull(RIDGE))

# --- Hallen: Abstand zur nächsten Wand bestimmt die Deckenhöhe
wall = np.minimum(out2 + 1.4, -ridge)
for px, pz, r in PILLARS: wall = np.minimum(wall, np.hypot(x2 - px, z2 - pz) - r)
south = smooth(14, 17, z2)
wall = wall + 0.7 * noise3(x2 / 5.1, z2 * 0, z2 / 5.1, 1) * smooth(0.0, 3.0, wall + 1.0)
top = (11.4 - 2.6 * south)
ceil2 = 2.6 + top * (1 - np.exp(-np.maximum(wall, 0) / (3.3 - 0.5 * south)))
b = lambda a: a[:, None, :].astype(np.float32)
W, C, F2 = b(wall), b(ceil2), b(foot)
n6 = noise3(X / 6.3, Y / 4.6, Z / 6.3, 0); n2 = noise3(X / 2.3, Y / 1.7, Z / 2.3, 2); n1 = noise3(X / 1.1, Y / 0.8, Z / 1.1, 3)
strat = noise3(X / 26, Y / 1.25, Z / 26, 4)     # Gesteinsschichten
C = C + (1.15 * n6 + 0.40 * n2 + 0.16 * n1) * smooth(1.0, 5.0, W)
Wn = W + 0.35 * n2 + 0.14 * n1 + 0.40 * strat * smooth(3.0, 6.0, Y) + 0.8 * n6 * smooth(4.0, 9.0, Y)
hall = np.maximum((Y - C) / 1.25, -Wn)
# Durchgang zwischen den Hallen und Gleisstollen nach Westen (Maße wie Mine.SLOTS, mit Luft für die Zimmerung)
box = lambda a, h: np.maximum(np.abs(a) - h, 0)
def tunnel(p0, p1, hw, h):
    e = np.array(p1) - np.array(p0); l = np.hypot(*e); e = e / l
    t = (X - p0[0]) * e[0] + (Z - p0[1]) * e[1]; s = (X - p0[0]) * -e[1] + (Z - p0[1]) * e[0]
    q = np.stack([np.abs(s) - hw - 0.38, Y - h - 0.38, np.abs(t - l * 0.5) - l * 0.5 - 1.2])
    return np.sqrt((np.maximum(q, 0) ** 2).sum(0)) + np.minimum(q.max(0), 0)
hall = np.minimum(hall, tunnel((-42.0, 8.6), (-42.0, 21.2), 2.7, 3.7))
hall = np.minimum(hall, tunnel((-52.6, 24.6), (-66.0, 24.2), 1.7, 2.9))
# Lichtschacht: schräg zur Sonne hin, oben weiter
a0 = np.array([-44.5, 10.0, 0.4]); a1 = np.array([-33.8, 27.0, 10.2])
t = (Y - a0[1]) / (a1[1] - a0[1]); r = 3.7 + 2.2 * np.clip(t, 0, 1.5) ** 1.5 + 0.7 * n6 + 0.3 * n2
hall = np.minimum(hall, np.maximum(np.hypot(X - (a0[0] + (a1[0] - a0[0]) * t), (Z - (a0[2] + (a1[2] - a0[2]) * t)) * 1.05) - r, a0[1] - 3.0 - Y) * 0.85)

# --- Außenform: steile Wände mit Absätzen, oben ein buckliger Rücken
col = noise3(X / 7.5, Y / 40, Z / 7.5, 1); wob = noise3(X / 14, Y * 0, Z / 14, 2)
lv = (Y + 1.6 * wob) / 5.6; stair = np.floor(lv) + smooth(0.55, 0.95, lv - np.floor(lv))
lean = 0.055 * Y + 0.78 * np.maximum(stair, 0)
D = F2 - lean + 1.3 * col + 0.55 * n2 + 0.20 * n1 + 0.55 * strat
peak = 26.0 + 5.5 * noise3(x2 / 17, z2 * 0, z2 / 17, 3) - 6.0 * smooth(-58, -80, x2) + 3.0 * np.exp(-((x2 + 36) ** 2 + (z2 - 15) ** 2) / 260.0)
H = b(peak) + 0.9 * n6 + 0.3 * n2 - Y
outer = smin(D, H, 2.2)
f = np.minimum(outer, hall).astype(np.float32)     # > 0 = Fels
print('Fels %.0f%%' % (100 * (f > 0).mean()))

# --- Prüfen: über allen befahrbaren Flächen mindestens 4,2 m Luft
free = (out2 > 1.6) & (ridge < -1.0) & (foot > 0)
for px, pz, r in PILLARS: free &= np.hypot(x2 - px, z2 - pz) > r + 1.0
low = (f[:, int((0.8 - LO[1]) / V):int((4.2 - LO[1]) / V), :] > 0).any(1) & free
print('zu niedrig an', low.sum(), 'von', free.sum(), 'Stellen', [(round(float(x2[i, j]), 1), round(float(z2[i, j]), 1)) for i, j in np.argwhere(low)[:12]])

# --- Oberfläche (Surface Nets)
s = f > 0; n = np.array(f.shape)
cell = np.zeros(n - 1, np.int8); acc = np.zeros((*(n - 1), 3), np.float32); cnt = np.zeros(n - 1, np.int16)
cor = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
sl = lambda o: tuple(slice(o[i], n[i] - 1 + o[i]) for i in range(3))
for a in range(3):
    for c in cor:
        if c[a]: continue
        d = list(c); d[a] = 1; fa, fb = f[sl(c)], f[sl(d)]; x = (fa > 0) != (fb > 0)
        tt = np.where(x, fa / np.where(x, fa - fb, 1), 0)
        for q in range(3): acc[..., q] += np.where(x, c[q] + (tt if q == a else 0), 0)
        cnt += x
act = cnt > 0; idx = np.full(n - 1, -1, np.int64); idx[act] = np.arange(act.sum())
cells = np.argwhere(act); P = (cells + acc[act] / cnt[act][:, None]) * V + LO
quads = []
for a in range(3):
    u, v = (a + 1) % 3, (a + 2) % 3
    g = [slice(1, n[i] - 1) for i in range(3)]; g[a] = slice(0, n[a] - 1); h = list(g); h[a] = slice(1, n[a])
    fa, fb = s[tuple(g)], s[tuple(h)]; e = np.argwhere(fa != fb); e += np.array([1 if i != a else 0 for i in range(3)])
    def at(du, dv): q = e.copy(); q[:, u] -= du; q[:, v] -= dv; return idx[q[:, 0], q[:, 1], q[:, 2]]
    q = np.stack([at(0, 0), at(1, 0), at(1, 1), at(0, 1)], 1)
    flip = s[e[:, 0], e[:, 1], e[:, 2]]; q[flip] = q[flip][:, ::-1]; quads.append(q)
Q = np.concatenate(quads)
c = P[Q].mean(1)                          # was man nie sieht, fliegt raus: Unterseite, Rückseite tief im Umland
seen = (c[:, 1] > -1.4) & ~((c[:, 0] < -68) & (c[:, 1] < 13)) & ~((c[:, 2] > 50) & (c[:, 1] < 13)) & (c[:, 0] > LO[0] + 1) & (c[:, 2] < HI[2] - 1)
Q = Q[seen]
T = np.concatenate([Q[:, [0, 1, 2]], Q[:, [0, 2, 3]]])
used = np.unique(T); re = np.full(len(P), -1); re[used] = np.arange(len(used)); P = P[used]; T = re[T]
# Normalen aus dem Gefälle des Feldes
G = np.stack(np.gradient(f, V), -1); u = np.clip((P - LO) / V, 0, n - 1.001); i0 = u.astype(int); fr = u - i0; N = np.zeros_like(P)
for c3 in cor:
    w = np.prod([fr[:, q] if c3[q] else 1 - fr[:, q] for q in range(3)], 0); N += G[i0[:, 0] + c3[0], i0[:, 1] + c3[1], i0[:, 2] + c3[2]] * w[:, None]
N = -N / np.maximum(np.linalg.norm(N, axis=1), 1e-6)[:, None]
fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); assert (np.einsum('ij,ij->i', fn, N[T[:, 0]]) < 0).mean() > 0.99   # Godot zeichnet im Uhrzeigersinn
# Goldanteil: Mutterader an der Westwand, Goldgesicht über dem Haldenplatz, sonst dünne Adern
zone = [((-57, 5, -5), 13, 1.0), ((-25.5, 11, 14.8), 9, 1.0), ((-42, 6, 9), 8, 0.7), ((-40, 5, 38), 11, 0.85), ((-27, 6, -15.8), 6, 0.6), ((-45, 12, 0), 9, 0.6)]
gold = np.full(len(P), 0.42)
for ctr, r, a in zone: gold = np.maximum(gold, a * np.clip(1.35 - np.linalg.norm((P - ctr) / r, axis=1), 0, 1))
gold[(P[:, 1] > 21)] *= 0.55
col4 = np.zeros((len(P), 4), np.float32); col4[:, 2] = 0.35; col4[:, 3] = 1 - np.clip(gold, 0, 1)
print(len(P), 'Punkte', len(T), 'Dreiecke')
with open(sys.argv[1], 'wb') as o:
    o.write(struct.pack('<II', len(P), len(T)))
    for a in (P.astype('<f4'), N.astype('<f4'), col4.astype('<f4'), T.astype('<i4')): o.write(a.tobytes())
