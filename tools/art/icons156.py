"""15.6: íconos con volumen (estilo de las medallas 15.2 y los retratos 15.4).

Cada ícono se arma con piezas geométricas en una grilla de 32 y cada pieza
tiene una rampa de 5 tonos (paleta 11, docs/style-guide.md, más una sombra
profunda). El volumen sale de un biselado: la profundidad de cada píxel dentro
de su pieza da la normal; luz de arriba a la izquierda. Contorno marrón #3D1B0B,
aclarado a #8E461F del lado de la luz (contorno selectivo, como restyle11),
línea interna entre piezas con el tono oscuro de la de atrás, brillo especular,
sombra de apoyo y destellos en las recompensas.

Como las piezas son geométricas, el mismo diseño se rinde a 32, 24 y 16 px:
  assets/iconos/icons32/<n>.png   32x32 (fichas, navegación, cofres, anuncios)
  assets/iconos/icons24/<n>.png   24x24 (botones de la escena)
  assets/iconos/icons/<n>.png     16x16 (botones chicos y emblemas de las medallas)
Va DESPUÉS de restyle11 (pisa sus salidas para estos nombres) y ANTES de
badges15.py (que toma los emblemas de icons/).
Uso: python tools/art/icons156.py                    escribe los íconos
     python tools/art/icons156.py --preview out.png  viejo arriba, nuevo abajo
"""
import math
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
ICONOS = os.path.join(ROOT, "assets", "iconos")

OUTLINE = (0x3D, 0x1B, 0x0B, 255)
OUT_LIGHT = (0x8E, 0x46, 0x1F, 255)
LIGHT = (-0.55, -0.75, 0.9)


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def R(*hs):
    return tuple(hexc(h) for h in hs)


# 5 tonos: 0 sombra profunda, 1-4 = rampa de palette11 (sombra, medio, luz, brillo)
RAMPS = {
    "oro": R("8A4A08", "C07A12", "F6B40E", "FFE07A", "FFF6C8"),
    "rojo": R("6A2026", "953730", "D5576E", "F08C8F", "FFC4C4"),
    "verde": R("1E5A38", "2E7D4F", "3F9E5E", "67D08E", "B6F0B0"),
    "celeste": R("2A5F96", "3E86C4", "74ACDF", "BDE2FF", "FFFFFF"),
    "azul": R("1F4478", "2F5FA0", "4E8FD8", "8FC4FF", "D0E8FF"),
    "madera": R("4A2A18", "6D432B", "94552A", "C88555", "E4AD69"),
    "crema": R("A88A64", "D8BD8C", "EDD9AE", "F7E7C4", "FFF8EC"),
    "blanco": R("9C9080", "C9BFB0", "EDE6DA", "FFFFFF", "FFFFFF"),
    "hierro": R("5A2E1E", "7A4A32", "A0786A", "C2A898", "E4D7C7"),
    "acero": R("24160F", "3A2A22", "574238", "7C6658", "A89080"),
    "violeta": R("3E2766", "5E3D8C", "8A63C2", "B99BE6", "E6D8FF"),
    "naranja": R("7A3410", "B5541F", "E8823A", "FFB070", "FFE0B8"),
    "piel": R("8A5040", "B87259", "E3A988", "F3D2B6", "FFF0E4"),
    "pelo": R("3A2418", "5A3520", "8A5630", "B87A48", "D8A070"),
    "carton": R("6E4524", "9A6636", "C48C52", "DDAE7A", "F2D6A8"),
}
INK = RAMPS["madera"][0]


class Icon:
    """Piezas en la grilla de 32, pintadas en orden (las últimas adelante)."""

    def __init__(self):
        self.parts = []

    def add(self, mask, ramp, bevel=2, flat=2, detail=None, outline=True, min_size=0):
        """flat: tono del interior (0-4). detail(x, y, tono) -> tono o RGBA, con
        x, y en la grilla de 32 (enteros), para rayas, vetas y calcos.
        outline=False: la pieza no marca línea con la de atrás.
        min_size: la pieza sólo se dibuja desde ese tamaño (detalles finos que a
        16 px ensucian)."""
        self.parts.append(dict(mask=mask, ramp=RAMPS[ramp] if isinstance(ramp, str) else ramp,
                               bevel=bevel, flat=flat, detail=detail, outline=outline, min_size=min_size))
        return self

    def render(self, size=32, shadow=True, sparkles=()):
        n = size
        k = 32.0 / n
        owner = [[-1] * n for _ in range(n)]
        for i, p in enumerate(self.parts):
            if n < p["min_size"]:
                continue
            for y in range(n):
                for x in range(n):
                    if p["mask"]((x + 0.5) * k - 0.5, (y + 0.5) * k - 0.5):
                        owner[y][x] = i
        img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
        px = img.load()
        lx, ly, lz = LIGHT
        ln = math.sqrt(lx * lx + ly * ly + lz * lz)
        for i, p in enumerate(self.parts):
            inside = [[owner[y][x] == i for x in range(n)] for y in range(n)]
            depth = _depth(inside, n)
            bev = max(0, round(p["bevel"] / k)) if p["bevel"] else 0
            if p["bevel"] and bev == 0:
                bev = 1
            base = p["flat"]
            for y in range(n):
                for x in range(n):
                    if not inside[y][x]:
                        continue
                    tone = base
                    if bev and depth[y][x] <= bev:
                        gx = _hd(depth, x + 1, y, bev) - _hd(depth, x - 1, y, bev)
                        gy = _hd(depth, x, y + 1, bev) - _hd(depth, x, y - 1, bev)
                        nx, ny, nz = -gx, -gy, 1.4
                        nn = math.sqrt(nx * nx + ny * ny + nz * nz)
                        lam = (nx * lx + ny * ly + nz * lz) / (nn * ln)
                        if lam > 0.93:
                            tone = min(4, base + 2)
                        elif lam > 0.78:
                            tone = min(4, base + 1)
                        elif lam < 0.30:
                            tone = max(0, base - 2)
                        elif lam < 0.55:
                            tone = max(0, base - 1)
                    if p["detail"]:
                        tone = p["detail"](int(round((x + 0.5) * k - 0.5)), int(round((y + 0.5) * k - 0.5)), tone)
                    px[x, y] = tone if isinstance(tone, tuple) else p["ramp"][tone]
        for y in range(n):
            for x in range(n):
                i = owner[y][x]
                if i < 0:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    o = owner[y + dy][x + dx] if 0 <= x + dx < n and 0 <= y + dy < n else -1
                    if o > i and self.parts[o]["outline"]:
                        px[x, y] = self.parts[i]["ramp"][0]
                        break
        out = Image.new("RGBA", (n, n), (0, 0, 0, 0))
        op = out.load()

        def solid(x, y):
            return 0 <= x < n and 0 <= y < n and owner[y][x] >= 0
        for y in range(n):
            for x in range(n):
                if owner[y][x] >= 0:
                    op[x, y] = px[x, y]
                elif solid(x + 1, y) or solid(x - 1, y) or solid(x, y + 1) or solid(x, y - 1):
                    lit = (solid(x + 1, y) or solid(x, y + 1)) and not (solid(x - 1, y) or solid(x, y - 1))
                    op[x, y] = OUT_LIGHT if lit and n >= 24 else OUTLINE
        _specular(out)
        if shadow:
            out = _with_shadow(out)
        for sx, sy in sparkles:
            _sparkle(out, int(sx / k), int(sy / k), big=n >= 24)
        return out


def _depth(inside, n):
    depth = [[0] * n for _ in range(n)]
    frontier = []
    for y in range(n):
        for x in range(n):
            if inside[y][x] and any(not (0 <= x + dx < n and 0 <= y + dy < n) or not inside[y + dy][x + dx]
                                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                depth[y][x] = 1
                frontier.append((x, y))
    level = 1
    while frontier:
        nxt = []
        for x, y in frontier:
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < n and 0 <= ny < n and inside[ny][nx] and depth[ny][nx] == 0:
                    depth[ny][nx] = level + 1
                    nxt.append((nx, ny))
        frontier = nxt
        level += 1
    return depth


def _hd(depth, x, y, bev):
    if 0 <= y < len(depth) and 0 <= x < len(depth[0]):
        return min(depth[y][x], bev + 1)
    return 0


def _specular(img):
    w, h = img.size
    px = img.load()
    best = None
    for y in range(h):
        for x in range(w):
            p = px[x, y]
            if p[3] and p not in (OUTLINE, OUT_LIGHT) and sum(p[:3]) > 600:
                s = x + y * 1.3
                if best is None or s < best[0]:
                    best = (s, x, y)
    if best:
        px[best[1], best[2]] = (255, 255, 255, 255)


def _with_shadow(img):
    w, h = img.size
    px = img.load()
    cols = [x for x in range(w) if any(px[x, y][3] for y in range(h))]
    rows = [y for y in range(h) if any(px[x, y][3] for x in range(w))]
    if not cols:
        return img
    base = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    bp = base.load()
    cx = (cols[0] + cols[-1]) / 2 + 0.5
    rx = (cols[-1] - cols[0] + 1) * 0.42
    yb = min(h - 1, rows[-1] + 1)
    for y in ((yb - 1, yb) if w >= 24 else (yb,)):
        for x in range(w):
            if abs(x + 0.5 - cx) <= rx * (1.0 if y == yb - 1 or w < 24 else 0.8):
                bp[x, y] = (61, 27, 11, 90)
    base.alpha_composite(img)
    return base


def _sparkle(img, x, y, big=True):
    px = img.load()
    w, h = img.size
    pts = ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)) if big else ((0, 0),)
    for dx, dy in pts:
        if 0 <= x + dx < w and 0 <= y + dy < h and px[x + dx, y + dy][3] == 0:
            px[x + dx, y + dy] = (255, 246, 200, 255) if (dx, dy) != (0, 0) else (255, 255, 255, 255)


# ------------------------------------------------------------ formas (grilla 32)

def circle(cx, cy, r):
    return lambda x, y: (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r


def ellipse(cx, cy, rx, ry):
    return lambda x, y: ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0


def rect(x0, y0, x1, y1):
    """Rectángulo con extremos incluidos (en celdas de la grilla de 32)."""
    return lambda x, y: x0 - 0.5 <= x <= x1 + 0.5 and y0 - 0.5 <= y <= y1 + 0.5


def rrect(x0, y0, x1, y1, r=1.5):
    def m(x, y):
        if not (x0 - 0.5 <= x <= x1 + 0.5 and y0 - 0.5 <= y <= y1 + 0.5):
            return False
        cx = min(max(x, x0 + r - 0.5), x1 - r + 0.5)
        cy = min(max(y, y0 + r - 0.5), y1 - r + 0.5)
        return (x - cx) ** 2 + (y - cy) ** 2 <= r * r
    return m


def poly(pts):
    n = len(pts)

    def m(x, y):
        px_, py_ = x + 0.5, y + 0.5
        c = False
        j = n - 1
        for i in range(n):
            xi, yi = pts[i]
            xj, yj = pts[j]
            if (yi > py_) != (yj > py_) and px_ < (xj - xi) * (py_ - yi) / (yj - yi) + xi:
                c = not c
            j = i
        return c
    return m


def seg(x0, y0, x1, y1, r):
    """Trazo grueso de (x0, y0) a (x1, y1) con radio r (extremos redondos)."""
    def m(x, y):
        px_, py_ = x + 0.5, y + 0.5
        dx, dy = x1 - x0, y1 - y0
        t = max(0.0, min(1.0, ((px_ - x0) * dx + (py_ - y0) * dy) / (dx * dx + dy * dy or 1)))
        return (px_ - x0 - t * dx) ** 2 + (py_ - y0 - t * dy) ** 2 <= r * r
    return m


def ring(cx, cy, r0, r1):
    return lambda x, y: r0 * r0 < (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r1 * r1


def union(*ms):
    return lambda x, y: any(m(x, y) for m in ms)


def minus(a, *bs):
    return lambda x, y: a(x, y) and not any(b(x, y) for b in bs)


def inter(a, b):
    return lambda x, y: a(x, y) and b(x, y)


def star(cx, cy, r0, r1, n=5, rot=-math.pi / 2):
    pts = []
    for i in range(n * 2):
        a = rot + i * math.pi / n
        r = r0 if i % 2 == 0 else r1
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return poly(pts)


# ------------------------------------------------------------ diseños
# Cada función devuelve (Icon, destellos) con destellos en la grilla de 32.

def d_cofre():
    ic = Icon()
    lid = minus(union(ellipse(16, 13, 13, 6.5), rect(3, 13, 28, 15)), rect(0, 0, 31, 6))
    ic.add(rrect(4, 15, 27, 27), "madera", bevel=2, flat=2,
           detail=lambda x, y, t: max(0, t - 1) if y in (20, 24) and 5 < x < 26 else t)
    ic.add(lid, "madera", bevel=2, flat=3, detail=lambda x, y, t: max(0, t - 1) if y == 10 and 5 < x < 26 else t)
    ic.add(rect(3, 15, 28, 16), "oro", bevel=1, flat=2)
    for bx in (7, 22):
        ic.add(rect(bx, 8, bx + 2, 27), "oro", bevel=1, flat=2)
    ic.add(rrect(13, 13, 18, 20), "oro", bevel=1, flat=3)
    ic.add(rect(15, 16, 16, 18), "madera", bevel=0, flat=0, outline=False)
    return ic, [(3, 5), (29, 22)]


def d_moneda():
    ic = Icon()
    for i, y in enumerate((26, 23, 20)):
        ic.add(union(ellipse(11, y, 8.5, 3), rect(3, y - 1, 19, y)), "oro", bevel=1, flat=1 + (i == 2))
    ic.add(circle(20, 13, 9.5), "oro", bevel=2, flat=2)
    ic.add(ring(20, 13, 5.6, 6.6), "oro", bevel=0, flat=1, outline=False, min_size=24)
    sign = union(rect(19, 7, 20, 19), rect(17, 9, 22, 9), rect(17, 10, 17, 12), rect(17, 13, 22, 13),
                 rect(22, 14, 22, 16), rect(17, 17, 22, 17))
    ic.add(sign, "oro", bevel=0, flat=1, outline=False)
    return ic, [(4, 9), (30, 25)]


def d_billete():
    ic = Icon()
    ic.add(rrect(3, 6, 28, 20, 1), "verde", bevel=1, flat=1)
    ic.add(rrect(5, 10, 30, 25, 1), "verde", bevel=2, flat=2)
    ic.add(minus(rrect(7, 12, 28, 23, 1), rrect(8, 13, 27, 22, 1)), "verde", bevel=0, flat=1, outline=False, min_size=24)
    ic.add(circle(17.5, 17.5, 4.2), "verde", bevel=1, flat=3)
    ic.add(union(rect(17, 15, 18, 20)), "verde", bevel=0, flat=0, outline=False, min_size=24)
    ic.add(union(circle(10.5, 15, 1.3), circle(24.5, 20, 1.3)), "verde", bevel=0, flat=4, outline=False, min_size=24)
    return ic, []


def d_rayo():
    ic = Icon()
    ic.add(poly([(19, 1.5), (5.5, 18), (14, 18), (10.5, 30.5), (26.5, 12), (17.5, 12), (22.5, 1.5)]), "oro", bevel=2, flat=2)
    return ic, [(5, 6), (28, 24)]


def d_regalo():
    ic = Icon()
    ic.add(rrect(5, 15, 26, 28), "rojo", bevel=2, flat=2)
    ic.add(rrect(3, 10, 28, 15), "rojo", bevel=2, flat=3)
    ic.add(rect(14, 10, 17, 28), "oro", bevel=1, flat=2)
    ic.add(union(ellipse(10.5, 7, 5.2, 3.4), ellipse(21.5, 7, 5.2, 3.4)), "oro", bevel=1, flat=3)
    ic.add(union(ellipse(10.5, 7, 2, 1.2), ellipse(21.5, 7, 2, 1.2)), "oro", bevel=0, flat=0, outline=False)
    ic.add(rrect(14, 5, 17, 9), "oro", bevel=1, flat=2)
    return ic, [(3, 4), (30, 20)]


def d_estrella():
    ic = Icon()
    ic.add(star(16, 16.8, 14.5, 6.4), "oro", bevel=3, flat=2)
    return ic, [(4, 5), (28, 27)]


def d_corona():
    ic = Icon()
    pts = [(3, 9), (9.5, 18), (16, 5), (22.5, 18), (29, 9), (27, 25), (5, 25)]
    ic.add(poly(pts), "oro", bevel=2, flat=2)
    ic.add(rrect(4, 21, 27, 26), "oro", bevel=1, flat=1)
    for x, rp in ((9.5, "rojo"), (16, "celeste"), (22.5, "rojo")):
        ic.add(circle(x, 16.5, 2.2), rp, bevel=1, flat=2, min_size=24 if rp == "rojo" else 0)
    for x, y in ((3, 8), (16, 4), (29, 8)):
        ic.add(circle(x, y, 2.3), "oro", bevel=1, flat=3)
    return ic, [(9, 3), (24, 3)]


def d_trofeo():
    ic = Icon()
    ic.add(union(ring(7, 11, 2.5, 4.8), ring(25, 11, 2.5, 4.8)), "oro", bevel=1, flat=1)
    ic.add(union(inter(circle(16, 7, 11), rect(5, 7, 27, 31)), rect(5, 4, 27, 7)), "oro", bevel=2, flat=2)
    ic.add(rect(14, 17, 17, 23), "oro", bevel=1, flat=1)
    ic.add(rrect(8, 24, 23, 29), "madera", bevel=1, flat=2)
    ic.add(rect(12, 26, 19, 27), "oro", bevel=0, flat=3, outline=False)
    ic.add(star(16, 10.5, 3.6, 1.6), "oro", bevel=0, flat=4, outline=False, min_size=24)
    return ic, [(3, 3), (29, 20)]


def d_persona():
    ic = Icon()
    ic.add(inter(ellipse(16, 30, 12.5, 10), rect(0, 0, 31, 29)), "celeste", bevel=2, flat=2)
    ic.add(poly([(12, 20.5), (16, 25), (20, 20.5)]), "blanco", bevel=0, flat=3)
    ic.add(rect(14, 17, 17, 20), "piel", bevel=1, flat=1)
    ic.add(circle(16, 11.5, 7.2), "piel", bevel=2, flat=3)
    ic.add(minus(inter(circle(16, 10.5, 7.8), rect(0, 0, 31, 9)), circle(19, 11.5, 3.5)), "pelo", bevel=1, flat=2)
    ic.add(union(rect(13, 12, 13, 13), rect(18, 12, 18, 13)), INK_RAMP, bevel=0, flat=0, outline=False)
    return ic, []


INK_RAMP = (INK,) * 5


def d_engranaje():
    ic = Icon()

    def gear(x, y):
        px_, py_ = x + 0.5 - 16, y + 0.5 - 16
        r = math.hypot(px_, py_)
        a = math.atan2(py_, px_) + math.pi / 8
        tooth = (a % (math.pi / 4)) < math.pi / 8 * 1.05
        return r <= 10.2 or (r <= 14 and tooth)
    ic.add(minus(gear, circle(16, 16, 4.2)), "hierro", bevel=2, flat=2)
    ic.add(ring(16, 16, 4.2, 6.2), "hierro", bevel=1, flat=1, outline=False)
    return ic, []


def d_grafico():
    ic = Icon()
    ic.add(rrect(3, 26, 29, 29), "madera", bevel=1, flat=2)
    for x, top, rp in ((5, 18, "celeste"), (12, 13, "verde"), (19, 8, "oro")):
        ic.add(rrect(x, top, x + 5, 26), rp, bevel=1, flat=2)
    ic.add(union(seg(4, 16, 12, 9, 1.5), seg(12, 9, 18, 12, 1.5), seg(18, 12, 26, 4, 1.5),
                 poly([(22, 3), (28.5, 1.5), (27, 8)])), "rojo", bevel=1, flat=2)
    return ic, []


def d_calendario():
    ic = Icon()
    ic.add(rrect(3, 6, 28, 28), "blanco", bevel=1, flat=2,
           detail=lambda x, y, t: ((RAMPS["rojo"][2] if (x, y) == (21, 21) or (x, y) == (22, 21) or (x, y) == (21, 22) or (x, y) == (22, 22)
                                    else RAMPS["blanco"][1]) if y in (16, 17, 21, 22) and x % 5 in (1, 2) and 5 < x < 27 else t))
    ic.add(rrect(3, 6, 28, 12), "rojo", bevel=1, flat=2)
    for x in (9, 22):
        ic.add(rrect(x - 1, 3, x + 1, 9, 1), "hierro", bevel=1, flat=3)
    return ic, []


def d_mapa():
    ic = Icon()
    pan = [(3, 8, 11, 6, "verde"), (11, 6, 20, 8, "crema"), (20, 8, 29, 6, "verde")]
    for x0, y0, x1, y1, rp in pan:
        ic.add(poly([(x0, y0), (x1, y1), (x1, y1 + 19), (x0, y0 + 19)]), rp, bevel=1, flat=2)
    ic.add(union(circle(16, 13, 4.2), poly([(12.5, 15), (19.5, 15), (16, 22)])), "rojo", bevel=1, flat=2)
    ic.add(circle(16, 13, 1.6), "blanco", bevel=0, flat=3, outline=False)
    return ic, []


def d_bandera():
    ic = Icon()
    ic.add(rrect(4, 3, 6, 30, 1), "madera", bevel=1, flat=3)
    flag = poly([(7, 4), (28, 4), (28, 19), (7, 19)])
    wave = lambda x, y: (y - 4) // 5   # noqa: E731
    ic.add(flag, "celeste", bevel=1, flat=2,
           detail=lambda x, y, t: RAMPS["blanco"][min(4, t + 1)] if 9 <= y <= 13 else t)
    ic.add(circle(17.5, 11.5, 2.4), "oro", bevel=0, flat=2, outline=False)
    ic.add(circle(5, 3, 2), "oro", bevel=1, flat=3)
    del wave
    return ic, []


def d_tienda():
    ic = Icon()
    ic.add(rect(5, 13, 26, 28), "crema", bevel=1, flat=2)
    ic.add(rrect(3, 4, 28, 8, 1), "rojo", bevel=1, flat=1)
    ic.add(poly([(2, 8), (29, 8), (29, 13), (2, 13)]), "rojo", bevel=1, flat=2,
           detail=lambda x, y, t: RAMPS["blanco"][min(4, t + 1)] if ((x - 2) // 4) % 2 else t)
    ic.add(rect(7, 16, 14, 23), "celeste", bevel=1, flat=3)
    ic.add(rect(18, 16, 24, 28), "madera", bevel=1, flat=2)
    ic.add(rect(22, 22, 22, 22), "oro", bevel=0, flat=3, outline=False)
    return ic, []


def d_edificio():
    """Botón 'ver la fachada': frente de local con toldo celeste y blanco."""
    ic = Icon()
    ic.add(rect(4, 11, 27, 28), "crema", bevel=1, flat=2)
    ic.add(poly([(2, 5), (29, 5), (29, 11), (2, 11)]), "celeste", bevel=1, flat=2,
           detail=lambda x, y, t: RAMPS["blanco"][min(4, t + 1)] if ((x - 2) // 4) % 2 else t)
    ic.add(rect(7, 14, 15, 22), "celeste", bevel=1, flat=3)
    ic.add(rect(18, 14, 25, 28), "madera", bevel=1, flat=2)
    return ic, []


def d_mostrador():
    """Botón 'ver adentro': mostrador con frascos."""
    ic = Icon()
    for x, rp in ((7, "rojo"), (14, "oro"), (21, "celeste")):
        ic.add(rrect(x, 7, x + 4, 15, 1), rp, bevel=1, flat=2)
        ic.add(rect(x, 6, x + 4, 7), "madera", bevel=0, flat=1)
    ic.add(rrect(2, 15, 29, 18, 1), "crema", bevel=1, flat=3)
    ic.add(rect(4, 18, 27, 28), "madera", bevel=2, flat=2,
           detail=lambda x, y, t: max(0, t - 1) if x in (11, 20) else t)
    return ic, []


def d_video_mas():
    ic = Icon()
    ic.add(rrect(2, 5, 25, 22, 2.5), "rojo", bevel=2, flat=2)
    ic.add(rrect(5, 8, 22, 19, 1), "rojo", bevel=1, flat=1)
    ic.add(poly([(10.5, 9), (10.5, 19), (19, 14)]), "blanco", bevel=1, flat=3)
    ic.add(circle(24, 24, 7), "verde", bevel=2, flat=2)
    ic.add(union(rect(23, 20, 24, 27), rect(20, 23, 27, 24)), "blanco", bevel=0, flat=4, outline=False)
    return ic, []


def d_candado():
    ic = Icon()
    ic.add(minus(ring(16, 13, 5, 8.5), rect(0, 13, 31, 31)), "hierro", bevel=1, flat=3)
    ic.add(union(rect(7.5, 12, 11, 16), rect(21, 12, 24.5, 16)), "hierro", bevel=1, flat=3)
    ic.add(rrect(5, 15, 26, 29), "oro", bevel=2, flat=2)
    ic.add(union(circle(15.5, 20.5, 2.2), rect(15, 21, 16, 25)), INK_RAMP, bevel=0, flat=0, outline=False)
    return ic, []


def d_reloj():
    ic = Icon()
    ic.add(union(circle(7, 6, 3.6), circle(25, 6, 3.6)), "oro", bevel=1, flat=2)
    ic.add(union(seg(9, 26, 6, 30, 1.2), seg(23, 26, 26, 30, 1.2)), "hierro", bevel=0, flat=1)
    ic.add(circle(16, 17, 12), "rojo", bevel=2, flat=2)
    ic.add(circle(16, 17, 9), "blanco", bevel=1, flat=3)
    ic.add(union(seg(16, 17, 16, 10.5, 1), seg(16, 17, 20.5, 19.5, 1)), INK_RAMP, bevel=0, flat=0, outline=False)
    return ic, []


def d_caja():
    ic = Icon()
    ic.add(poly([(4, 12), (16, 7), (28, 12), (16, 17)]), "carton", bevel=1, flat=3)
    ic.add(poly([(4, 12), (16, 17), (16, 30), (4, 25)]), "carton", bevel=1, flat=2)
    ic.add(poly([(16, 17), (28, 12), (28, 25), (16, 30)]), "carton", bevel=1, flat=1)
    ic.add(poly([(9, 9.9), (21, 14.9), (21, 18), (9, 13)]), "crema", bevel=0, flat=3, outline=False)
    return ic, []


def d_camion():
    ic = Icon()
    ic.add(rrect(2, 8, 20, 24, 1), "blanco", bevel=2, flat=2)
    ic.add(poly([(20, 12), (26, 12), (30, 18), (30, 24), (20, 24)]), "rojo", bevel=2, flat=2)
    ic.add(poly([(22, 14), (25.5, 14), (28, 18), (22, 18)]), "celeste", bevel=0, flat=3)
    ic.add(rect(4, 15, 18, 16), "rojo", bevel=0, flat=2, outline=False)
    for x in (8, 24):
        ic.add(circle(x, 25.5, 4), "acero", bevel=1, flat=1)
        ic.add(circle(x, 25.5, 1.6), "hierro", bevel=0, flat=4, outline=False)
    return ic, []


def d_check():
    ic = Icon()
    ic.add(union(seg(6, 17, 13, 24, 3.4), seg(13, 24, 26, 8, 3.4)), "verde", bevel=2, flat=2)
    return ic, []


def d_flecha_arriba():
    ic = Icon()
    ic.add(union(poly([(16, 2), (29, 16), (21, 16), (21, 29), (11, 29), (11, 16), (3, 16)])), "verde", bevel=2, flat=2)
    return ic, []


def d_alerta():
    ic = Icon()
    ic.add(union(seg(16, 5, 4, 26, 2.2), seg(16, 5, 28, 26, 2.2), seg(4, 26, 28, 26, 2.2),
                 poly([(16, 5), (4, 26), (28, 26)])), "oro", bevel=2, flat=2)
    ic.add(union(rrect(14.5, 10, 17.5, 19, 1), circle(16, 22.5, 1.8)), INK_RAMP, bevel=0, flat=0, outline=False)
    return ic, []


def d_mate():
    ic = Icon()
    ic.add(seg(20, 2, 15, 15, 1.3), "oro", bevel=0, flat=3)
    ic.add(union(ellipse(15, 21, 10, 9), rect(6, 11, 24, 15)), "madera", bevel=2, flat=2,
           detail=lambda x, y, t: max(0, t - 1) if y == 18 and 6 < x < 25 else t)
    ic.add(ellipse(15, 11.5, 9, 2.6), "verde", bevel=1, flat=2)
    ic.add(rrect(10, 26, 20, 30), "madera", bevel=1, flat=1)
    return ic, []


def d_llave_inglesa():
    ic = Icon()
    ic.add(union(seg(9, 23, 21, 11, 2.6), minus(circle(23, 9, 6.5), poly([(23, 9), (31, 5), (27, 1)])),
                 circle(7.5, 24.5, 4.5)), "hierro", bevel=2, flat=3)
    ic.add(circle(7.5, 24.5, 1.7), "hierro", bevel=0, flat=0, outline=False)
    return ic, []


def d_pesa():
    ic = Icon()
    ic.add(rect(6, 14, 25, 17), "hierro", bevel=1, flat=3)
    for x in (4, 24):
        ic.add(rrect(x, 7, x + 4, 24, 1.5), "acero", bevel=2, flat=2)
    for x in (9, 20):
        ic.add(rrect(x, 10, x + 2.5, 21, 1), "acero", bevel=1, flat=1)
    return ic, []


def d_yerba():
    ic = Icon()
    ic.add(poly([(7, 6), (25, 6), (27, 29), (5, 29)]), "crema", bevel=2, flat=2)
    ic.add(poly([(9, 3), (23, 3), (25, 7), (7, 7)]), "crema", bevel=1, flat=3)
    ic.add(rrect(8, 13, 24, 22, 1), "verde", bevel=1, flat=2)
    ic.add(union(ellipse(13.5, 17.5, 3.2, 2), ellipse(18.5, 17.5, 3.2, 2)), "verde", bevel=0, flat=4, outline=False)
    return ic, []


def d_llave():
    ic = Icon()
    ic.add(union(seg(13, 15, 28, 15, 1.8), rect(22, 15, 24, 20), rect(26, 15, 28, 19)), "oro", bevel=1, flat=2)
    ic.add(minus(circle(9, 15, 6.5), circle(9, 15, 2.5)), "oro", bevel=2, flat=2)
    return ic, []


def d_lluvia():
    ic = Icon()
    for x, y in ((9, 24), (16, 27), (23, 24)):
        ic.add(union(circle(x, y, 2.2), poly([(x - 2, y - 0.5), (x + 2, y - 0.5), (x + 0.5, y - 5)])), "celeste", bevel=1, flat=2)
    ic.add(union(circle(10, 13, 6), circle(18, 10, 7.5), circle(24.5, 14, 5), rrect(5, 13, 29, 19, 3)), "blanco", bevel=2, flat=2)
    return ic, []


DESIGNS = {
    "cofre": d_cofre, "moneda": d_moneda, "billete": d_billete, "rayo": d_rayo, "regalo": d_regalo,
    "estrella": d_estrella, "corona": d_corona, "trofeo": d_trofeo, "persona": d_persona,
    "engranaje": d_engranaje, "grafico": d_grafico, "calendario": d_calendario, "mapa": d_mapa,
    "bandera": d_bandera, "tienda": d_tienda, "edificio": d_edificio, "mostrador": d_mostrador,
    "video_mas": d_video_mas, "candado": d_candado, "reloj": d_reloj, "caja": d_caja,
    "camion": d_camion, "check": d_check, "flecha_arriba": d_flecha_arriba, "alerta": d_alerta,
    "mate": d_mate, "llave_inglesa": d_llave_inglesa, "pesa": d_pesa, "yerba": d_yerba,
    "llave": d_llave, "lluvia": d_lluvia,
}
# Los que van también a 24 px (botones de la escena)
SIZE24 = ("cofre", "edificio", "mostrador", "video_mas")


def render(name, size):
    ic, sp = DESIGNS[name]()
    return ic.render(size, sparkles=sp if size >= 24 else ())


def preview(out):
    names = list(DESIGNS)
    sc = 3
    cell = 36 * sc
    cols = 11
    rows = (len(names) + cols - 1) // cols
    S = Image.new("RGBA", (cols * cell, rows * (32 + 16 + 16 + 12) * sc), (246, 239, 226, 255))
    for i, n in enumerate(names):
        cx, cy = (i % cols) * cell, (i // cols) * (32 + 16 + 16 + 12) * sc
        old = os.path.join(ICONOS, "icons32", n + ".png")
        if not os.path.exists(old):
            old = os.path.join(ICONOS, "icons", n + ".png")
        if os.path.exists(old):
            o = Image.open(old).convert("RGBA")
            f = 32 // o.width
            S.alpha_composite(o.resize((o.width * f * sc, o.height * f * sc), Image.NEAREST), (cx, cy))
        S.alpha_composite(render(n, 32).resize((32 * sc, 32 * sc), Image.NEAREST), (cx, cy + 32 * sc))
        S.alpha_composite(render(n, 16).resize((16 * sc, 16 * sc), Image.NEAREST), (cx, cy + 64 * sc))
        o16 = os.path.join(ICONOS, "icons", n + ".png")
        if os.path.exists(o16):
            S.alpha_composite(Image.open(o16).convert("RGBA").resize((16 * sc, 16 * sc), Image.NEAREST), (cx + 17 * sc, cy + 64 * sc))
    S.save(out)


def main():
    os.makedirs(os.path.join(ICONOS, "icons24"), exist_ok=True)
    for n in DESIGNS:
        render(n, 32).save(os.path.join(ICONOS, "icons32", n + ".png"))
        render(n, 16).save(os.path.join(ICONOS, "icons", n + ".png"))
        if n in SIZE24:
            render(n, 24).save(os.path.join(ICONOS, "icons24", n + ".png"))
    print("íconos 15.6:", len(DESIGNS), "(32 + 16) ·", len(SIZE24), "a 24 px")


if __name__ == "__main__":
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1])
    else:
        main()
