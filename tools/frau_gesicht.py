"""Dezentes Make-up fuer die Frau: Lippen, Wimpernkranz, Lidschatten und Wangen auf dem Farbbild des Kopfs.
Aufruf: python tools/frau_gesicht.py <f008_head_color.tga> assets/rider_f/head_c.jpg"""
import sys
import numpy as np
from PIL import Image

im = np.asarray(Image.open(sys.argv[1]).convert("RGB")).astype(np.float32) / 255.0
n = im.shape[0]
yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n


def blob(cx, cy, rx, ry, soft=1.0):
    d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
    return np.clip((1.0 + soft * 0.5 - d) / soft, 0, 1)[..., None]


lum = im.mean(2, keepdims=True)
# Lippen: wo es roetlicher ist als die Haut ringsum
red = (im[..., :1] - im[..., 1:2]) / np.maximum(im[..., :1], 0.01)
skin = float(np.median(red[int(.45 * n):int(.47 * n), int(.45 * n):int(.55 * n)]))
lips = blob(0.5, 0.411, 0.056, 0.024, 0.35) * np.clip((red - skin - 0.015) / 0.07, 0, 1)
im = im * (1 - lips) + lips * np.clip(lum * np.array([1.36, 0.70, 0.76]) * 1.02, 0, 1)
for ex in (0.4325, 0.567):
    lid = blob(ex, 0.268, 0.036, 0.016, 1.2) * 0.30
    im = im * (1 - lid) + lid * im * np.array([0.72, 0.58, 0.56])
    line = blob(ex, 0.279, 0.031, 0.0135, 0.5) * np.clip((0.52 - lum) / 0.25, 0, 1) * 0.55
    im = im * (1 - line) + line * im * 0.35
for cx in (0.392, 0.608):
    ch = blob(cx, 0.358, 0.042, 0.030, 1.8) * 0.20
    im = im * (1 - ch) + ch * im * np.array([1.05, 0.80, 0.80])
Image.fromarray((np.clip(im, 0, 1) * 255 + 0.5).astype(np.uint8)).save(sys.argv[2], quality=93, subsampling=0)
