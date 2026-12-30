"""Zeichnet die Gesichter für Papiertüte und Kürbis: python tools/bake_hats.py"""
import math, random
from PIL import Image, ImageDraw, ImageFilter
N = 1024

def stroke(d, pts, w, col, r):
    """Filzstift: viele Kreise mit leicht zittriger Hand."""
    for a, b in zip(pts, pts[1:]):
        n = int(max(abs(a[0]-b[0]), abs(a[1]-b[1])) / 2) + 1
        for i in range(n):
            t = i / n
            x = a[0] + (b[0]-a[0])*t; y = a[1] + (b[1]-a[1])*t
            q = w * (0.94 + 0.10 * math.sin(x*0.031 + y*0.023)) / 2
            d.ellipse((x-q, y-q, x+q, y+q), fill=col)

def tuete():
    r = random.Random(3)
    im = Image.new('RGBA', (N, N), (18, 15, 14, 0)); d = ImageDraw.Draw(im)
    for cx in (N*0.5-168, N*0.5+168):  # mit der Schere ausgeschnittene Augenlöcher
        pts = [(cx + (78 + r.uniform(-7, 7))*math.cos(a*math.tau/15), 368 + (70 + r.uniform(-6, 6))*math.sin(a*math.tau/15)) for a in range(15)]
        d.polygon([(x+(x-cx)*0.09, y+(y-368)*0.09) for x, y in pts], fill=(150, 116, 84, 255))
        d.polygon(pts, fill=(9, 7, 7, 255))
    ink = (22, 20, 24, 255)
    stroke(d, [(N*0.5 + 235*math.sin(t), 560 + 190*math.cos(t)*0.95) for t in [(-1.25 + 2.5*i/40) for i in range(41)]], 27, ink, r)
    for s in (-1, 1):
        stroke(d, [(N*0.5+s*(205+i*9), 612-i*7) for i in range(6)], 25, ink, r)
        stroke(d, [(N*0.5+s*(95+i*24), 236-26*math.sin(i/6*math.pi)) for i in range(7)], 24, ink, r)
    stroke(d, [(N*0.5-6, 470), (N*0.5-26, 548), (N*0.5+20, 552)], 19, ink, r)
    im.save('assets/t/hats/tuete.png')

def kuerbis():
    im = Image.new('RGBA', (N, N), (70, 28, 4, 0)); d = ImageDraw.Draw(im)
    cut = []
    for s in (-1, 1):
        cut.append([(512+s*110, 420), (512+s*325, 392), (512+s*230, 205)])
    cut.append([(512-52, 540), (512+52, 540), (512, 452)])
    top = [(150+724*i/12, 610 + 74*math.sin(i/12*math.pi)) for i in range(13)]
    bot = [(150+724*i/12, 610 + 250*math.sin(i/12*math.pi)**0.8) for i in range(13)]
    for i in (3, 8): top[i] = (top[i][0], top[i][1]+78); top[i+1] = (top[i+1][0], top[i+1][1]+78)
    for i in (5,): bot[i] = (bot[i][0], bot[i][1]-86); bot[i+1] = (bot[i+1][0], bot[i+1][1]-86)
    cut.append([p for i, p in enumerate(top)] + bot[::-1])
    glow = Image.new('L', (N, N), 0); g = ImageDraw.Draw(glow)
    for c in cut: g.polygon(c, fill=255)
    rim = glow.filter(ImageFilter.MaxFilter(23)); soft = glow.filter(ImageFilter.GaussianBlur(26))
    px = im.load(); G = glow.load(); R = rim.load(); B = soft.load()
    for y in range(N):
        for x in range(N):
            if G[x, y] > 127:
                k = max(0.0, (B[x, y]/255 - 0.5) * 2); h = y / N
                px[x, y] = (255, int(105 + 120*k), int(8 + 70*k*k), 255)
            elif R[x, y] > 127:
                px[x, y] = (92, 40, 4, 255)
    im.save('assets/t/hats/kuerbis.png')

tuete(); kuerbis()
