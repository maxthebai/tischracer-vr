#!/usr/bin/env python3
"""Erzeugt die Matten-Strecken: Form, Ideallinie und Bild. Aufruf: python3 tools/make_tracks.py [--plan] [id ...], danach godot --headless --path . -s tools/bake_pit.gd
Eine Strecke ist ein Vieleck im Uhrzeigersinn (x rechts, y zum Spieler, Meter) mit Eckradius und optionaler Breite."""
import sys, json, os
import numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter1d
from scipy.spatial import cKDTree
from shapely.geometry import Polygon
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
W0 = .29
# Farben in BGR: Gras/Grund, trocken, Kies, Kiesanteil, Curb A, Curb B, Auslauf
T = {
 'tannengrund': dict(name='Tannengrund', w=3.0, h=2.0, seed=3, start=(-.1, -.78), pal=((44, 92, 52), (58, 96, 92), (92, 118, 138), .18, (40, 40, 205), (235, 235, 235), (60, 100, 34)),
  v=[(-1.28, -.78, .36), (1.28, -.78, .38), (1.28, -.06, .26, .34), (.46, -.20, .26), (.36, .26, .26), (1.27, .30, .22), (1.27, .79, .24), (-.22, .79, .34), (-.50, .06, .32), (-1.28, .14, .30, .34)]),
 'hafenring': dict(name='Hafenring', w=3.0, h=2.0, seed=5, start=(-1.28, .1), pal=((120, 126, 128), (138, 146, 150), (96, 104, 110), .10, (190, 110, 30), (235, 235, 235), (150, 90, 40)),
  v=[(-1.28, -.80, .34), (-.22, -.80, .30), (.14, -.44, .30), (1.28, -.48, .34, .36), (1.28, .79, .34, .36), (.58, .79, .28), (.56, .08, .24), (.02, .08, .24), (.0, .79, .28), (-1.28, .79, .36)]),
 'duenenlauf': dict(name='Dünenlauf', w=3.0, h=2.0, seed=8, start=(-1.2, .25), pal=((120, 176, 206), (138, 194, 222), (104, 158, 190), .35, (60, 150, 235), (240, 240, 240), (120, 140, 60)),
  v=[(-1.26, -.30, .50), (-.72, -.92, .42), (.02, -.30, .48, .34), (.74, -.92, .42), (1.30, -.30, .50), (1.16, .84, .46, .36), (.42, .66, .42), (.04, .22, .34), (-.42, .84, .40), (-1.24, .78, .40, .34)]),
 'frostbogen': dict(name='Frostbogen', w=3.0, h=2.0, seed=13, start=(.2, .80), pal=((236, 228, 220), (214, 200, 188), (200, 190, 182), .22, (200, 90, 20), (245, 245, 245), (210, 170, 120)),
  v=[(-1.28, -.80, .34), (.10, -.80, .5), (1.28, -.74, .26), (1.27, -.26, .24, .33), (.30, -.34, .5), (-.62, -.30, .23, .33), (-.62, .20, .23, .33), (.35, .14, .5), (1.28, .22, .28, .34), (1.28, .80, .30), (-1.28, .80, .38, .34)]),
 'vulkania': dict(name='Vulkania', w=4.0, h=2.67, seed=21, start=(-1.0, -1.10), pal=((44, 42, 46), (58, 56, 66), (34, 34, 40), .35, (20, 110, 250), (40, 40, 40), (20, 50, 130)),
  v=[(-1.76, -1.10, .46), (-.30, -1.10, .42), (.14, -.56, .42), (1.02, -1.10, .42), (1.76, -1.02, .40, .38), (1.76, .16, .36), (.86, .02, .30), (.80, .56, .28), (1.76, .62, .24), (1.76, 1.12, .24), (-.14, 1.12, .40, .36), (-.42, .16, .38), (-1.14, .08, .34), (-1.18, 1.11, .28), (-1.77, 1.10, .28)]),
 'albtraum': dict(name='Albtraum', w=4.4, h=3.2, seed=34, start=(-1.2, -1.36), pal=((50, 124, 88), (86, 152, 148), (150, 172, 184), .16, (30, 170, 240), (50, 50, 50), (60, 110, 40)),
  v=[(-1.95, -1.36, .50), (-.66, -1.36, .46), (-.24, -.76, .44), (.66, -.76, .40), (.92, -1.36, .34), (1.96, -1.36, .42, .38), (1.96, -.30, .44), (1.10, -.20, .34), (1.00, .34, .32), (1.96, .46, .34), (1.96, 1.37, .44, .38), (.44, 1.37, .40), (.22, .30, .40), (-.62, .14, .38), (-.74, .82, .30), (-.30, .98, .18), (-.44, 1.38, .2), (-1.95, 1.37, .46, .36), (-1.95, .46, .34), (-1.24, .10, .30), (-1.30, -.46, .28), (-1.95, -.56, .28)]),
}
def resamp(p, n):
    q = np.vstack([p, p[:1]]); s = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]
    t = np.linspace(0, s[-1], n, endpoint=False); return np.c_[[np.interp(t, s, q[:, k]) for k in range(q.shape[1])]].T, s[-1]
def curv(p):
    d1 = p - np.roll(p, 1, 0); d2 = np.roll(p, -1, 0) - p
    return np.arctan2(d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0], (d1 * d2).sum(1)) / ((np.hypot(*d1.T) + np.hypot(*d2.T)) / 2)
def sm1(x, s): return gaussian_filter1d(x, s, axis=0, mode='wrap')
def shape(d):
    v = d['v']; out = []
    for k, q in enumerate(v):
        p = np.array(q[:2]); a = np.array(v[k - 1][:2]) - p; b = np.array(v[(k + 1) % len(v)][:2]) - p
        la, lb = np.hypot(*a), np.hypot(*b); a, b = a / la, b / lb; w = q[3] if len(q) > 3 else W0
        half = np.arccos(np.clip(a @ b, -1, 1)) / 2; cut = q[2] / np.tan(half)
        lim = .5 * min(la, lb); r = q[2] * min(1, lim / cut); cut = min(cut, lim)
        c = p + (a + b) / np.hypot(*(a + b)) * r / np.sin(half)
        s, e = p + a * cut - c, p + b * cut - c; an = np.arctan2(s[1], s[0]); da = (np.arctan2(e[1], e[0]) - an + np.pi) % (2 * np.pi) - np.pi
        for t in np.linspace(0, 1, 24): out.append([*(c + r * np.array([np.cos(an + da * t), np.sin(an + da * t)])), w])
    P, L = resamp(np.array(out), 2400); C = np.c_[sm1(P[:, :2], 22), sm1(P[:, 2], 70)]
    n = int(round(np.hypot(*np.diff(np.vstack([C[:, :2], C[:1, :2]]), axis=0).T).sum() / .018)); C, L = resamp(C, n)
    C = np.roll(C, -np.argmin(np.hypot(*(C[:, :2] - np.array(d['start'])).T)), 0); w = C[:, 2] / 2; C = C[:, :2]
    tg = np.roll(C, -1, 0) - np.roll(C, 1, 0); tg /= np.hypot(*tg.T)[:, None]; nr = np.c_[-tg[:, 1], tg[:, 0]]
    O, I = [Polygon(C + nr * (s * w)[:, None]).buffer(0) for s in (-1, 1)]
    O, I = [max(g.geoms, key=lambda x: x.area) if g.geom_type != 'Polygon' else g for g in (O, I)]
    O, I = [sm1(resamp(np.array(g.exterior.coords)[:-1], int(g.length / .012))[0], 2) for g in (O, I)]
    # Kontrolle: engster Radius, kleinster Abstand zu anderen Streckenteilen, Rand
    R = 1 / np.abs(sm1(curv(C), 3)).max(); gap = 9
    for k in range(0, n, 4):
        j = np.abs((np.arange(n) - k + n // 2) % n - n // 2) * L / n > .75; q = np.hypot(*(C[j] - C[k]).T) - w[j] - w[k]; gap = min(gap, q.min())
    e = np.array([d['w'] / 2, d['h'] / 2]) - np.abs(O).max(0)
    print('%-12s Länge %.1f m  min. Radius %.2f  Lücke %.3f  Rand %.3f %.3f' % (d['name'], L, R, gap, *e))
    return dict(d, c=C, o=O, i=I, length=L, hw=w)
def noise(h, w, cells, rng, octv=4):
    o = np.zeros((h, w), np.float32); a = 1; t = 0
    for k in range(octv):
        c = int(cells * 2 ** k); o += a * cv2.resize(rng.random((max(3, int(c * h / w) + 3), c + 3)).astype(np.float32), (w, h), interpolation=cv2.INTER_CUBIC); t += a; a *= .55
    return o / t
def raceline(tr, margin=.036):
    r = .004; org = np.array([tr['w'] / 2, tr['h'] / 2]); m = np.zeros((int(tr['h'] / r), int(tr['w'] / r)), np.uint8)
    for e, c in ((tr['o'], 1), (tr['i'], 0)): cv2.fillPoly(m, [np.round((e + org) / r).astype(np.int32)], c)
    d = cv2.GaussianBlur(cv2.distanceTransform(m, cv2.DIST_L2, 5) * r, (0, 0), 1); gy, gx = np.gradient(d, r)
    def s(f, p): q = ((p + org) / r).astype(np.float32); return cv2.remap(f.astype(np.float32), q[:, 0][None], q[:, 1][None], cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)[0]
    p = tr['c'].copy()
    for step, it in ((.09, 2500), (.045, 3000), (.02, 1500)):
        p, _ = resamp(p, int(tr['length'] / step))
        for k in range(it):
            b = np.roll(p, 2, 0) - 4 * np.roll(p, 1, 0) + 6 * p - 4 * np.roll(p, -1, 0) + np.roll(p, -2, 0); l = np.roll(p, 1, 0) + np.roll(p, -1, 0) - 2 * p
            p = p - .055 * b + .004 * l; v = np.maximum(0, margin - s(d, p))
            if v.any(): g = np.c_[s(gx, p), s(gy, p)]; g /= np.maximum(1e-6, np.hypot(*g.T))[:, None]; p = p + g * v[:, None]
            if k % 150 == 149: p, _ = resamp(p, len(p))
    p, _ = resamp(p, int(round(tr['length'] / .02))); return np.roll(p, -np.argmin(np.hypot(*(p - tr['c'][0]).T)), 0)
def bake(k, tr):
    gr, dry, grv, ga, ca, cb, paint = tr['pal']; rng = np.random.default_rng(tr['seed']); W, H, C = tr['w'], tr['h'], tr['c']; n = len(C); line = raceline(tr)
    ppm = min(1000, 4096 / W); w = int(W * ppm) // 4 * 4; h = int(H * ppm) // 4 * 4; org = np.array([W / 2, H / 2]); P = lambda q: np.round((q + org) * ppm * 16).astype(np.int32)
    m = np.zeros((h, w), np.uint8); cv2.fillPoly(m, [P(tr['o'])], 255, cv2.LINE_AA, 4); cv2.fillPoly(m, [P(tr['i'])], 0, cv2.LINE_AA, 4)
    din = cv2.distanceTransform((m > 127).astype(np.uint8), cv2.DIST_L2, 5) / ppm; dout = cv2.distanceTransform((m <= 127).astype(np.uint8), cv2.DIST_L2, 5) / ppm
    fine = rng.normal(0, 1, (h, w)).astype(np.float32); fine = .6 * fine + 1.8 * cv2.GaussianBlur(fine, (0, 0), 1.6)
    n1, n2, n3 = noise(h, w, 5 * W / 3, rng), noise(h, w, 40 * W / 3, rng), noise(h, w, 160 * W / 3, rng, 3)
    f3 = lambda c: np.array(c, np.float32); sm = lambda a, b, x: np.clip((x - a) / (b - a), 0, 1); yy, xx = np.indices((h, w), np.float32); yy /= ppm; xx /= ppm
    flat = k in ('frostbogen', 'duenenlauf', 'hafenring'); amp = .30 if flat else .9
    g = f3(gr) * (1 - amp / 2 + amp * n3[..., None]); t = sm(.42, .62, n2 * .6 + n1 * .4)[..., None] * .75; g = g * (1 - t) + f3(dry) * (1 - amp * .38 + amp * .77 * n3[..., None]) * t
    q = np.quantile(n1, 1 - ga); t = sm(q - .03, q + .03, n1 + .05 * (n3 - .5))[..., None]; rake = 1 + .05 * np.sin((yy + .15 * n1) * 2 * np.pi / .012)[..., None]
    g = g * (1 - t) + f3(grv) * (1 - amp * .3 + amp * .55 * n3[..., None]) * rake * t
    if k == 'tannengrund':     # Baumkronen von oben
        for _ in range(900):
            p = (rng.random(2) * [w, h]).astype(int)
            if dout[p[1], p[0]] < .075 or n2[p[1], p[0]] < .45: continue
            r = rng.uniform(.016, .038) * ppm; base = f3((40, 78, 36)) * rng.uniform(.7, 1.25); cv2.circle(g, tuple(int(v) for v in p + [r * .25, r * .3]), int(r * 1.05), (18, 34, 20), -1, cv2.LINE_AA)
            for s in range(4):
                a = np.linspace(0, 2 * np.pi, 19)[:-1] + s * .3; rr = r * (1 - s * .24) * (1 + .22 * np.cos(a * 9)); cv2.fillPoly(g, [np.round((np.c_[np.cos(a), np.sin(a)] * rr[:, None] + p) * 16).astype(np.int32)], tuple(float(v) for v in base * (.75 + .2 * s)), cv2.LINE_AA, 4)
    if k == 'hafenring':       # Betonplatten, Hafenbecken, Container
        g[((xx % .2) < .0022) | ((yy % .2) < .0022)] *= .72; sea = (dout > .06) & (((xx - 2.62) ** 2 + 0 * yy < 0) | ((xx > .80) & (xx < 1.30) & (yy > .52) & (yy < 1.50)))
        g = np.where(sea[..., None], f3((128, 92, 34)) * (.72 + .5 * n2 + .10 * np.sin((yy + .04 * n1) * 260))[..., None], g); e = cv2.morphologyEx(sea.astype(np.uint8), cv2.MORPH_GRADIENT, np.ones((11, 11))) > 0; g[e] = (70, 190, 225)
        for bx, by, cols, rows in ((1.92, 1.02, 2, 5), (.36, .06 * 0 + .40, 0, 0), (2.05, .10, 5, 2)):
            for a in range(cols):
                for b in range(rows):
                    x0, y0 = bx + a * .125, by + b * .052 + (a % 2) * .01; s = np.s_[int(y0 * ppm):int((y0 + .045) * ppm), int(x0 * ppm):int((x0 + .115) * ppm)]
                    if g[s].size and dout[s].min() > .035: g[s] = f3([(40, 60, 190), (180, 110, 40), (60, 140, 60), (50, 160, 220), (170, 170, 170)][rng.integers(5)]) * (.86 + .14 * np.sign(np.sin(xx[s] * 520)))[..., None]
    if k == 'duenenlauf': g *= (1 + .085 * np.sin((yy * .8 + xx * .35 + .16 * n1) * 2 * np.pi / .05) + .03 * np.sin((yy + xx * .2 + .1 * n2) * 2 * np.pi / .014))[..., None]
    if k == 'frostbogen':
        ice = sm(.60, .63, n1)[..., None]; g = g * (1 - ice) + f3((232, 206, 168)) * (.9 + .16 * n2[..., None]) * ice
        g = g * (.88 + .2 * cv2.GaussianBlur(n1, (0, 0), 20)[..., None])
    if k == 'vulkania':
        lv = np.exp(-(np.abs(n1 + .10 * n2 - .56) / .007) ** 2) * sm(.04, .10, dout); gl = cv2.GaussianBlur(lv, (0, 0), .018 * ppm)
        g = g + f3((10, 60, 200)) * gl[..., None] * .9; g = g * (1 - lv[..., None]) + f3((50, 170, 255)) * lv[..., None]
    if k == 'albtraum':        # Wacholderheide mit hellem Kalkfels
        for _ in range(1300):
            p = (rng.random(2) * [w, h]).astype(int)
            if dout[p[1], p[0]] < .06: continue
            if n2[p[1], p[0]] > .5: r = rng.uniform(.006, .017) * ppm; cv2.circle(g, tuple(int(v) for v in p + 3), int(r), (26, 54, 36), -1, cv2.LINE_AA); cv2.circle(g, tuple(int(v) for v in p), int(r), tuple(float(v) for v in f3((46, 92, 56)) * rng.uniform(.7, 1.2)), -1, cv2.LINE_AA)
            elif n1[p[1], p[0]] > .58: a = np.sort(rng.random(6)) * 6.28; cv2.fillPoly(g, [(p + np.c_[np.cos(a), np.sin(a)] * rng.uniform(.008, .022) * ppm).astype(np.int32)], tuple(float(v) for v in f3((196, 206, 210)) * rng.uniform(.8, 1.1)), cv2.LINE_AA)
    g += fine[..., None] * 4
    kap = np.abs(sm1(curv(C), 6)); tc = cKDTree(C); kerb = []
    for e, oth in ((tr['o'], tr['i']), (tr['i'], tr['o'])):
        el = resamp(e, len(e))[1]; on = sm1((kap[tc.query(e)[1]] > 1.9).astype(float), 5); ys, xs = np.where((din < .03) & (din > 0) | (dout < .05) & (dout > 0)); pt = np.c_[xs + .5, ys + .5] / ppm - org
        dd, ii = cKDTree(e).query(pt, distance_upper_bound=.06); ok = np.isfinite(dd) & (dd < cKDTree(oth).query(pt)[0]); ys, xs, ii, dd, pt = ys[ok], xs[ok], ii[ok], dd[ok], pt[ok]
        a = e[ii]; tv = e[(ii + 1) % len(e)] - a; s = (ii + ((pt - a) * tv).sum(1) / np.maximum(1e-9, (tv ** 2).sum(1))) * el / len(e); isin = din[ys, xs] > 0; kk = on[ii] > .5
        sel = ~isin & kk & (dd < .045); g[ys[sel], xs[sel]] = f3(paint) * (.8 + .4 * n3[ys[sel], xs[sel]])[:, None]; kerb.append((ys, xs, s, isin & kk & (dd > .004) & (dd < .020)))
    a = f3((104, 103, 101)) * (.80 + .16 * n1 + .16 * n2 + .12 * n3)[..., None] + fine[..., None] * 4.5; cr = np.zeros((h, w), np.uint8)
    for _ in range(int(45 * W * H)):
        p = rng.random(2) * [w, h]; an = rng.random() * 6.28; pl = [p]
        for _ in range(rng.integers(5, 26)): an += rng.normal(0, .55); p = p + np.array([np.cos(an), np.sin(an)]) * rng.uniform(5, 16) * ppm / 1000; pl.append(p)
        cv2.polylines(cr, [(np.array(pl) * 16).astype(np.int32)], False, int(rng.integers(50, 150)), 1, cv2.LINE_AA, 4)
    a *= (1 - .45 * cr[..., None] / 255.); rb = np.zeros((h // 4, w // 4), np.float32); K = np.abs(sm1(curv(line), 8)); q4 = ((line + org) * ppm / 4).astype(int)
    for j in range(len(line)): cv2.line(rb, tuple(q4[j].tolist()), tuple(q4[(j + 1) % len(line)].tolist()), float(.35 + .5 * min(1, K[j] / 4)), max(1, int(.05 * ppm / 4)))
    rb = cv2.resize(cv2.GaussianBlur(rb, (0, 0), .02 * ppm / 4), (w, h)); a *= 1 - (.55 * np.clip(rb, 0, 1) * (.7 + .6 * n2))[..., None]
    for _ in range(int(.058 * len(line))):   # Bremsspuren
        j = rng.integers(len(line)); sg = line[np.arange(j, j + rng.integers(8, 30)) % len(line)]; t_ = np.gradient(sg, axis=0); t_ /= np.hypot(*t_.T)[:, None]; nn = np.c_[-t_[:, 1], t_[:, 0]]; off = rng.normal(0, .03)
        for o in (-.016, .016):
            x0, y0 = np.maximum(0, ((sg.min(0) + org - .1) * ppm).astype(int)); x1, y1 = ((sg.max(0) + org + .1) * ppm).astype(int); q = np.zeros((min(h, y1) - y0, min(w, x1) - x0), np.uint8)
            cv2.polylines(q, [P(sg + nn * (off + o)) - np.array([x0, y0]) * 16], False, 90, max(2, int(.005 * ppm)), cv2.LINE_AA, 4); a[y0:y0 + q.shape[0], x0:x0 + q.shape[1]] *= (1 - q[..., None] / 255.)
    for ys, xs, s, sel in kerb: a[ys[sel], xs[sel]] = (np.where(((s / .03) % 2 < 1)[:, None], f3(ca), f3(cb))[sel] * (.72 + .4 * n3[ys[sel], xs[sel]])[:, None])
    wl = np.clip(1 - np.abs(din - .0022) / .0022 + .4, 0, 1) * (.8 + .3 * n3); wl[din <= 0] = 0; a = a * (1 - wl[..., None]) + f3((232, 234, 234)) * wl[..., None]
    tan = sm1(np.roll(C, -1, 0) - np.roll(C, 1, 0), 4); tan /= np.hypot(*tan.T)[:, None]; nor = np.c_[-tan[:, 1], tan[:, 0]]; at = lambda i, s, o: C[i % n] + tan[i % n] * s + nor[i % n] * o; dec = np.zeros((h, w), np.uint8); sz = .016
    for r in range(2):
        for c in range(-14, 14): cv2.fillPoly(dec, [P(np.array([at(0, r * sz, c * sz), at(0, (r + 1) * sz, c * sz), at(0, (r + 1) * sz, (c + 1) * sz), at(0, r * sz, (c + 1) * sz)]))], 245 if (r + c) % 2 else 1, cv2.LINE_AA, 4)
    for s in range(6):
        i = -int((.06 + s * .085) / .02) - 1; o = .055 if s % 2 else -.055; b = .026; cv2.polylines(dec, [P(np.array([at(i, -.02, o - b), at(i, .0, o - b), at(i, .0, o + b), at(i, -.02, o + b)]))], False, 235, max(2, int(.0035 * ppm)), cv2.LINE_AA, 4)
    a = np.where((dec > 0)[..., None], dec[..., None].astype(np.float32) * .92 + 6, a); al = (m / 255.)[..., None].astype(np.float32); sh = 1 - .25 * np.exp(-dout / .01)[..., None]
    img = np.clip(g * sh * (1 - al) + a * al, 0, 255).astype(np.uint8)
    r = lambda q, d=4: [round(float(v), d) for v in np.asarray(q).ravel()]; lo, _ = resamp(line, n)
    json.dump(dict(id=k, name=tr['name'], maker='TischRacer', w=W, h=H, length=tr['length'], c=r(C), o=r(tr['o']), i=r(tr['i']), line=r(lo)), open(f'{ROOT}/tracks/{k}.json', 'w'), separators=(',', ':'), ensure_ascii=False)
    cv2.imwrite(f'{ROOT}/tracks/{k}.png', img); print(k, img.shape, flush=True)
if __name__ == '__main__':
    ids = [a for a in sys.argv[1:] if a[0] != '-'] or list(T)
    if '--plan' in sys.argv:
        sheet = np.full((1320, 1500, 3), 40, np.uint8)
        for j, k in enumerate(ids):
            t = shape(T[k]); f = min(480 / t['w'], 420 / t['h']); o = np.array([250 + 500 * (j % 3), 220 + 440 * (j // 3)]); q = lambda p: np.round(p * f + o).astype(np.int32)
            cv2.fillPoly(sheet, [q(t['o'])], (130, 130, 130)); cv2.fillPoly(sheet, [q(t['i'])], (50, 100, 50)); cv2.circle(sheet, tuple(q(t['c'][:1])[0].tolist()), 7, (0, 0, 255), -1)
            for s in range(0, len(t['c']), 50): cv2.putText(sheet, str(s), tuple(q(t['c'][s:s + 1])[0].tolist()), 0, .35, (0, 255, 255), 1)
            for s, v in enumerate(T[k]['v']): cv2.putText(sheet, str(s), tuple(q(np.array([v[:2]]))[0].tolist()), 0, .5, (255, 255, 255), 1)
        cv2.imwrite('/tmp/plan.png', sheet)
    else:
        for k in ids: bake(k, shape(T[k]))
