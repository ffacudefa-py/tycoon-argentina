"""15.4: los jefes de región (magnates) y los personajes de las charlas como
chibis de 32x48, con la misma base que clientes y empleados (chars3.py: cabeza,
cara, contorno, 12 cuadros por hoja). Los jefes llevan atuendos exóticos para que
se destaquen cuando pasan por la vereda de tu negocio; los de las charlas
(data/dilemmas.json) sólo tienen retrato.

Salidas:
  assets/personajes/boss_<id>.png   hoja de 12 cuadros (384x48), como customer_*.png
                                     (sólo los jefes)
  assets/iconos/story/<id>.png      retrato 32x32 sacado del mismo sprite (busto
                                     sobre un disco del color de su región)
Uso: python tools/art/bosses15.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))

import chars3 as C  # noqa: E402
from px2 import Canvas, PAL, sheet, rgba  # noqa: E402
from palette11 import ramp  # noqa: E402

EXTRA = {
    "bordo": ("#5A1424", "#8C2238", "#B8425A", "#E07A8E"),
    "dorado": ("#8A5A0A", "#D49A1A", "#F6CC4A", "#FFF0A0"),
    "fucsia": ("#8C1F5E", "#C83A8A", "#EE74B6", "#FFC0E0"),
    "tirol": ("#1E4A2A", "#2F6E3E", "#4E9A5A", "#86C88A"),
    "cuero": ("#4A2A16", "#6E4024", "#96603A", "#C08A5E"),
    "pelaje": ("#A8A2B8", "#DAD6E6", "#F4F2FA", "#FFFFFF"),
    "traje": ("#14162E", "#262A4E", "#3A4072", "#5A62A0"),
    "lobo": ("#4A4858", "#6E6C80", "#9A98AC", "#C8C6D6"),
    "negro": ("#141018", "#241C28", "#3A3040", "#5A4E60"),
    "plata": ("#7A7890", "#B4B2C8", "#E2E0EE", "#FFFFFF"),
    "punzo": ("#6E1414", "#B02424", "#D84848", "#F48A7A"),
}
for _n, _t in EXTRA.items():
    for _i, _h in enumerate(_t):
        PAL["i_%s%d" % (_n, _i)] = _h

FW, FH, FEET = C.FW, C.FH, C.FEET
DISC = {"noa": ("#8A4A1F", "#C8752F", "#E39A4F"), "nea": ("#2D6A3E", "#4C9A4F", "#6DB35C"),
        "cuyo": ("#6B2335", "#9C3A4E", "#BE5A68"), "patagonia": ("#2F6EA8", "#5A93CC", "#86B6E0"),
        "pampeana": ("#9C6A12", "#D4A22A", "#E8C25A"), "centro": ("#4A3F7A", "#6E62A8", "#9288C6"),
        # discos de los personajes de las charlas
        "campo": ("#2D6A3E", "#4C9A4F", "#8CCB6C"), "oficina": ("#6E6B8C", "#9B98B5", "#C9C7DA"),
        "cielo": ("#2F6EA8", "#4E8FC9", "#A9D2F2"), "gremio": ("#7E2230", "#B83A3F", "#E2665A"),
        "radio": ("#B5700A", "#F6B40E", "#FFD458"), "noche": ("#B5541F", "#E8823A", "#FFB070"),
        "lluvia": ("#3E86C4", "#74ACDF", "#BDE2FF")}


# ------------------------------------------------------------- piezas

def gown(cv, name, width, oy, f, pose):
    """Vestido (o tapado) largo hasta los tobillos que se mece al caminar."""
    s, m, l, h = ramp(name)
    sway = (0, 1, 0, -1)[f] if pose == "walk" else 0
    top = 37 + oy
    bottom = FEET - 2
    for y in range(top, bottom + 1):
        k = (y - top) * 4 // max(1, bottom - top)
        x0 = 16 - width // 2 - k + (sway if y > top + 3 else 0)
        w = width + 2 * k
        cv.hline(x0, y, w, m)
        cv.put(x0, y, l)
        cv.put(x0 + 1, y, l)
        cv.put(x0 + w - 1, y, s)
        cv.put(x0 + w - 2, y, s)
    for x in range(16 - width // 2 - 3, 16 + width // 2 + 4, 3):     # pliegues
        cv.vline(x + sway, top + 3, bottom - top - 3, s)
    cv.hline(16 - width // 2 - 4 + sway, bottom, width + 8, h)       # ruedo con brillo


def cape(cv, name, width, oy, collar=False):
    """Capa por detrás del cuerpo (se ve a los costados) y cuello alto."""
    s, m, l, _ = ramp(name)
    x0 = 16 - width // 2 - 3
    for y in range(27 + oy, FEET - 1):
        k = (y - 27 - oy) // 5
        cv.hline(x0 - k, y, width + 6 + 2 * k, m)
        cv.put(x0 - k, y, s)
        cv.put(x0 + width + 5 + k, y, s)
    if collar:
        for x, dx in ((x0 + 1, -1), (x0 + width + 4, 1)):
            for i in range(5):
                cv.put(x + dx * (i // 2), 26 + oy - i, l if i < 4 else m)


def fur_collar(cv, name, width, oy):
    """Estola/cuello de piel esponjoso sobre los hombros."""
    s, m, l, h = ramp(name)
    y0 = 26 + oy
    for x in range(16 - width // 2 - 2, 16 + width // 2 + 2):
        bump = 1 if (x % 3) == 0 else 0
        cv.vline(x, y0 - bump, 4 + bump, m)
        cv.put(x, y0 - bump, l)
        if x % 4 == 1:
            cv.put(x, y0 + 3, s)
    for x in range(16 - width // 2 - 1, 16 + width // 2 + 1, 4):
        cv.put(x, y0, h)


def belt(cv, name, width, oy, coins=False):
    s, m, l, h = ramp(name)
    y = 37 + oy
    cv.hline(16 - width // 2, y, width, m)
    cv.hline(16 - width // 2, y + 1, width, s)
    if coins:
        for x in range(16 - width // 2 + 1, 16 + width // 2, 2):
            cv.put(x, y, h)
        cv.rect(14, y - 1, 5, 3, l)
        cv.put(16, y, h)


def beard(cv, name, oy):
    s, m, l, _ = ramp(name)
    cy = C.HEAD_CY + oy
    for x in range(7, 26):
        for y in range(cy + 3, cy + 13):
            if C.in_head(x, y - 2, oy) and (y >= cy + 5 or x < 10 or x > 22):
                cv.put(x, y, m if (x + y) % 5 else s)
    cv.rect(13, cy + 5, 7, 2, "iMo")                # boca abierta en la barba
    cv.hline(14, cy + 5, 5, "iEye")
    cv.hline(11, cy + 4, 11, l)


def mustache(cv, name, oy):
    s, m, l, _ = ramp(name)
    cy = C.HEAD_CY + oy
    cv.rect(11, cy + 4, 11, 2, m)
    cv.hline(11, cy + 5, 11, s)
    for x in (9, 10, 22, 23):
        cv.put(x, cy + 6, s)
    cv.hline(13, cy + 4, 3, l)


def sunglasses(cv, oy):
    cy = C.HEAD_CY + oy
    cv.rect(9, cy - 1, 6, 3, "iEye")
    cv.rect(18, cy - 1, 6, 3, "iEye")
    cv.hline(15, cy - 1, 3, "iEye")
    cv.put(10, cy - 1, "i_celeste2")
    cv.put(19, cy - 1, "i_celeste2")


# ------------------------------------------------------------- jefes

def araoz(cv, part, pose, f, oy):
    """Clotilde «La Dama del Azúcar» Aráoz."""
    cy = C.HEAD_CY + oy
    if part == "body":
        gown(cv, "fucsia", 12, oy, f, pose)
    elif part == "torso":
        s, m, l, h = ramp("dorado")                  # chal dorado cruzado
        for i in range(8):
            cv.hline(10 + i // 2, 27 + oy + i, 4, m if i % 3 else l)
            cv.hline(19 - i // 2, 27 + oy + i, 4, m if i % 3 else s)
        for x in range(12, 21, 2):                    # perlas
            cv.put(x, 27 + oy + (1 if 13 < x < 19 else 0), "iWh")
    elif part == "hair":
        s, m, l, h = ramp("pelo_canoso")              # peinado batido bien alto
        cv.ellipse(16, cy - 11, 9, 6, m)
        cv.ellipse(15, cy - 13, 6, 4, l)
        for x in range(8, 25, 3):
            cv.put(x, cy - 8, s)
        cv.put(12, cy - 15, h)
        cv.put(13, cy - 16, h)
        for x in (5, 6, 25, 26):
            cv.vline(x, cy - 4, 6, m)
        d = ramp("dorado")                            # horquilla de caña de azúcar
        for i in range(7):
            cv.put(21 + i // 2, cy - 15 + i, d[1])
        cv.put(24, cy - 9, d[3])
    elif part == "face":
        for x in (10, 18):                             # anteojos de marco dorado
            cv.frame(x, cy - 2, 5, 4, "i_dorado1")
        cv.hline(15, cy - 1, 3, "i_dorado1")
    elif part == "front":
        # sombrilla de encaje: abierta quieta, cerrada caminando
        if pose == "walk":
            cv.vline(25, 30 + oy, 14, "i_fucsia0")
            cv.rect(24, 34 + oy, 3, 7, "i_fucsia2")
        else:
            cv.vline(26, 6 + oy, 26, "i_marron1")
            for y in range(0, 6):
                w = 3 + y * 2
                cv.hline(26 - w // 2, 1 + y + oy, w, "iWh" if y % 2 else "iC")
            for x in range(17, 36, 2):
                cv.put(x, 7 + oy, "i_fucsia2")


def kunz(cv, part, pose, f, oy):
    """Atilio «El Colorado» Kunz."""
    cy = C.HEAD_CY + oy
    if part == "body":
        s, m, l, h = ramp("cuero")                    # pantalón corto de cuero
        cv.rect(11, 37 + oy, 11, 4, m)
        cv.hline(11, 40 + oy, 11, s)
        for x in (12, 18):                             # medias largas blancas
            cv.rect(x, 41, 3, 4, "iC")
            cv.put(x, 41, "i_tirol1")
    elif part == "torso":
        s, m, l, h = ramp("cuero")                    # tiradores con pechera bordada
        cv.vline(12, 27 + oy, 10, m)
        cv.vline(20, 27 + oy, 10, m)
        cv.hline(12, 31 + oy, 9, m)
        cv.put(16, 31 + oy, "i_tirol2")
        cv.put(14, 31 + oy, "i_rojo1")
        cv.put(18, 31 + oy, "i_rojo1")
    elif part == "hat":
        s, m, l, h = ramp("tirol")                    # sombrero tirolés con pluma
        cv.rect(10, cy - 15, 13, 6, m)
        cv.hline(11, cy - 15, 11, l)
        cv.rect(5, cy - 9, 23, 2, s)
        cv.hline(5, cy - 9, 23, m)
        cv.hline(10, cy - 11, 13, "i_rojo0")
        for i in range(8):                             # pluma
            cv.put(23 + i // 3, cy - 12 - i, "iWh" if i % 2 else "i_gris2")
        cv.put(21, cy - 11, "i_dorado2")
    elif part == "face":
        beard(cv, "pelo_rojo", oy)
    elif part == "front":
        if pose != "walk":                            # mate gigante de calabaza
            cv.ellipse(26, 37 + oy, 4, 5, "i_marron1")
            cv.ellipse(25, 36 + oy, 2, 2, "i_marron2")
            cv.hline(23, 32 + oy, 7, "i_dorado2")
            cv.vline(27, 26 + oy, 6, "i_plata2")
            cv.put(27, 26 + oy, "iWh")


def bressan(cv, part, pose, f, oy):
    """Valentina «La Condesa» Bressan."""
    cy = C.HEAD_CY + oy
    if part == "back":
        cape(cv, "noche", 11, oy, collar=True)
    elif part == "body":
        gown(cv, "bordo", 11, oy, f, pose)
    elif part == "torso":
        d = ramp("dorado")
        cv.hline(12, 27 + oy, 9, d[1])                 # escote dorado
        cv.put(16, 29 + oy, "i_rojo2")
        cv.put(16, 30 + oy, d[2])
    elif part == "hair":
        s, m, l, h = ramp("pelo_negro")
        for x in (4, 5, 6, 26, 27, 28):                # pelo largo hasta la cintura
            cv.vline(x, cy - 2, 18, m if x not in (4, 28) else s)
        d = ramp("dorado")                             # tiara
        for x in range(9, 24, 2):
            hgt = 2 + (2 if x in (15, 17) else 0) - (1 if x in (9, 23) else 0)
            cv.vline(x, cy - 10 - hgt, hgt + 1, d[1])
            cv.put(x, cy - 10 - hgt, d[3])
        cv.hline(9, cy - 10, 15, d[2])
        cv.put(16, cy - 14, "i_rojo2")
    elif part == "face":
        cv.hline(14, cy + 6, 5, "i_rojo1")             # labios pintados
        cv.hline(10, cy - 3, 3, "iEye")
        cv.hline(20, cy - 3, 3, "iEye")
    elif part == "front":
        if pose != "walk":                            # copa de vino
            cv.ellipse(26, 30 + oy, 2, 2, "iC")
            cv.rect(25, 30 + oy, 3, 2, "i_bordo1")
            cv.vline(26, 32 + oy, 4, "iC")
            cv.hline(25, 36 + oy, 3, "iC")
            cv.put(25, 29 + oy, "iWh")


def lofredo(cv, part, pose, f, oy):
    """Graciela «La Tormenta» Lofredo."""
    cy = C.HEAD_CY + oy
    if part == "back":
        s, m, l, h = ramp("pelaje")                   # capucha de piel alrededor de la cabeza
        cv.ellipse(16, cy, 13, 13, m)
        for a in range(0, 360, 20):
            x = 16 + round(13 * math.cos(math.radians(a)))
            y = cy + round(13 * math.sin(math.radians(a)))
            cv.put(x, y, l if a < 180 else s)
    elif part == "body":
        gown(cv, "pelaje", 14, oy, f, pose)            # tapado largo de piel
        for x in (12, 18):
            cv.rect(x, FEET - 3, 3, 2, "i_negro1")
    elif part == "torso":
        cv.vline(16, 28 + oy, 10, "i_pelaje0")
        d = ramp("dorado")                             # prendedor de rayo
        for (x, y) in ((19, 29), (18, 30), (19, 31), (18, 32)):
            cv.put(x, y + oy, d[2])
    elif part == "hair":
        s, m, l, h = ramp("plata")                    # pelo corto plateado
        for x in range(7, 26):
            for y in range(cy - 11, cy - 3):
                if C.in_head(x, y, oy):
                    cv.put(x, y, m if y < cy - 5 else s)
        for x in range(9, 22, 3):
            cv.put(x, cy - 9 + (x % 2), l)
        cv.rect(8, cy - 7, 7, 3, "i_cuero1")           # antiparras en la frente
        cv.rect(18, cy - 7, 7, 3, "i_cuero1")
        cv.rect(9, cy - 7, 5, 2, "i_celeste1")
        cv.rect(19, cy - 7, 5, 2, "i_celeste1")
        cv.put(9, cy - 7, "iWh")
        cv.put(19, cy - 7, "iWh")
        cv.hline(5, cy - 6, 3, "i_cuero0")
        cv.hline(25, cy - 6, 3, "i_cuero0")
    elif part == "face":
        cv.hline(10, cy - 3, 3, "iEye")
        cv.hline(20, cy - 3, 3, "iEye")
        cv.put(13, cy - 2, "iEye")
        cv.put(19, cy - 2, "iEye")
    elif part == "front":
        if f % 2 == 0 and pose in ("idle", "happy", "celebrate"):
            for (x, y) in ((29, 4), (28, 5), (29, 6), (28, 7)):        # chispa eléctrica
                cv.put(x, y + oy, "i_amarillo2")


def irigoyen(cv, part, pose, f, oy):
    """Facundo «El Toro» Irigoyen."""
    cy = C.HEAD_CY + oy
    if part == "body":
        s, m, l, h = ramp("noche")                    # bombachas de campo y botas
        cv.rect(10, 37 + oy, 13, 5, m)
        cv.hline(10, 41, 13, s)
        for x in (11, 17):
            cv.rect(x, 41, 5, 4, "i_negro1")
            cv.put(x, 41, "i_negro3")
    elif part == "torso":
        s, m, l, h = ramp("punzo")                    # poncho rojo punzó con guarda pampa
        for y in range(25 + oy, 39 + oy):
            k = (y - 25 - oy) // 3
            cv.hline(9 - k, y, 15 + 2 * k, m)
            cv.put(9 - k, y, l)
            cv.put(23 + k, y, s)
        for x in range(6, 27):
            cv.put(x, 37 + oy, "iEye" if x % 2 else "iC")
            cv.put(x, 36 + oy, "iC" if x % 4 < 2 else "i_punzo0")
        belt(cv, "plata", 14, oy + 2, coins=True)
    elif part == "hat":
        s, m, l, h = ramp("negro")                    # sombrero aludo
        cv.rect(9, cy - 15, 15, 6, m)
        cv.hline(10, cy - 15, 13, l)
        cv.rect(2, cy - 9, 29, 2, s)
        cv.hline(2, cy - 9, 29, m)
        cv.hline(9, cy - 11, 15, "i_rojo1")
        cv.put(23, cy - 11, "i_plata2")
    elif part == "face":
        mustache(cv, "pelo_negro", oy)
        cv.hline(10, cy - 3, 4, "iEye")
        cv.hline(19, cy - 3, 4, "iEye")
    elif part == "front":
        if pose != "walk":                            # rebenque de cuero
            cv.vline(26, 29 + oy, 10, "i_cuero1")
            cv.put(26, 29 + oy, "i_plata2")
            for i in range(5):
                cv.put(27 + i // 2, 39 + oy + i, "i_cuero0")


def varela(cv, part, pose, f, oy):
    """Ignacio «El Lobo» Varela."""
    cy = C.HEAD_CY + oy
    if part == "body":
        s, m, l, h = ramp("traje")                    # pantalón a rayas
        cv.rect(11, 37 + oy, 11, 7, m)
        for x in range(12, 22, 2):
            cv.vline(x, 37 + oy, 7, l)
        cv.hline(11, 43, 11, s)
    elif part == "torso":
        s, m, l, h = ramp("traje")                    # traje cruzado a rayas
        for x in range(11, 22, 2):
            cv.vline(x, 28 + oy, 9, l)
        cv.rect(15, 27 + oy, 3, 5, "iC")              # camisa y corbata
        cv.vline(16, 28 + oy, 6, "i_bordo1")
        for (x, y) in ((13, 33), (19, 33), (13, 35), (19, 35)):
            cv.put(x, y + oy, "i_dorado2")
        for i in range(5):                             # cadena de reloj
            cv.put(17 + i, 34 + oy + (i % 2), "i_dorado2")
        fur_collar(cv, "lobo", 14, oy)                # estola de piel de lobo
    elif part == "hair":
        s, m, l, h = ramp("plata")                    # canas peinadas hacia atrás
        for x in range(6, 27):
            for y in range(cy - 11, cy - 3):
                if C.in_head(x, y, oy):
                    cv.put(x, y, m if (x + y) % 4 else s)
        for x in range(8, 24, 3):
            cv.put(x, cy - 9, h)
        cv.vline(5, cy - 3, 5, s)
        cv.vline(26, cy - 3, 5, s)
    elif part == "face":
        sunglasses(cv, oy)
        cv.hline(15, cy + 6, 4, "iEye")               # sonrisa torcida
        cv.put(19, cy + 5, "iEye")
    elif part == "front":
        cv.vline(25, 32 + oy, 13, "iEye")             # bastón con mango de oro
        cv.rect(24, 30 + oy, 4, 2, "i_dorado1")
        cv.put(24, 30 + oy, "i_dorado3")


# ------------------------------------------------- personajes de las charlas

def ramon(cv, part, pose, f, oy):
    """Ramón: productor santiagueño. Sombrero de paja, bigote, camisa a cuadros."""
    cy = C.HEAD_CY + oy
    if part == "torso":
        for x in range(10, 23, 3):                    # cuadros de la camisa
            cv.vline(x, 28 + oy, 9, "i_rojo0")
        for y in (30, 34):
            cv.hline(10, y + oy, 13, "i_rojo0")
    elif part == "hat":
        s, m, l, h = ramp("amarillo")                 # sombrero de paja con cinta
        cv.rect(10, cy - 14, 13, 5, l)
        cv.hline(11, cy - 14, 11, h)
        cv.rect(3, cy - 9, 27, 2, m)
        cv.hline(3, cy - 9, 27, l)
        cv.hline(10, cy - 10, 13, "i_rojo1")
        for x in range(11, 22, 2):
            cv.put(x, cy - 12, m)
    elif part == "face":
        mustache(cv, "pelo_negro", oy)


def gomez(cv, part, pose, f, oy):
    """Inspector Gómez: traje gris, anteojos, corbata, portafolios."""
    cy = C.HEAD_CY + oy
    if part == "torso":
        cv.rect(15, 27 + oy, 3, 5, "iC")
        cv.vline(16, 28 + oy, 6, "i_azul1")
        cv.put(13, 30 + oy, "i_gris0")
        cv.put(19, 30 + oy, "i_gris0")
    elif part == "hair":
        s, m, l, h = ramp("pelo_negro")               # a la gomina, raya al costado
        for x in range(6, 27):
            for y in range(cy - 11, cy - 3):
                if C.in_head(x, y, oy):
                    cv.put(x, y, m)
        for x in range(9, 24):
            cv.put(x, cy - 8 + (1 if x > 18 else 0), l if x < 18 else s)
        cv.vline(19, cy - 10, 4, s)
    elif part == "face":
        for x in (10, 18):
            cv.frame(x, cy - 2, 5, 4, "iEye")
        cv.hline(15, cy - 1, 3, "iEye")
    elif part == "front":
        if pose != "celebrate":                       # portafolios
            cv.rect(23, 37 + oy, 7, 6, "i_marron0")
            cv.hline(23, 37 + oy, 7, "i_marron1")
            cv.hline(25, 36 + oy, 3, "i_marron0")
            cv.put(26, 39 + oy, "i_amarillo2")


def marta(cv, part, pose, f, oy):
    """Marta Ledesma: intendenta. Rodete, saco rojo, banda celeste y blanca, perlas."""
    if part == "torso":
        for i in range(12):                            # banda celeste y blanca
            x = 10 + i
            y = 27 + oy + i * 10 // 12
            cv.put(x, y, "i_celeste1")
            cv.put(x, y + 1, "iWh")
            cv.put(x, y + 2, "i_celeste1")
        for x in range(12, 21, 2):
            cv.put(x, 27 + oy + (1 if 13 < x < 19 else 0), "iWh")


def beto(cv, part, pose, f, oy):
    """Beto Funes: delegado. Rulos, barba, campera azul, pañuelo rojo."""
    cy = C.HEAD_CY + oy
    if part == "torso":
        cv.rect(13, 26 + oy, 7, 3, "i_rojo1")         # pañuelo al cuello
        cv.hline(13, 26 + oy, 7, "i_rojo2")
        cv.rect(15, 29 + oy, 3, 3, "i_rojo0")
        cv.vline(16, 31 + oy, 6, "i_azul0")           # cierre de la campera
    elif part == "face":
        beard(cv, "pelo_negro", oy)
        cv.hline(10, cy - 3, 4, "iEye")
        cv.hline(19, cy - 3, 4, "iEye")


def lola(cv, part, pose, f, oy):
    """Lola Ibarra: periodista de radio. Cola de caballo, auriculares, micrófono."""
    cy = C.HEAD_CY + oy
    if part == "hair":
        s, m, l, h = ramp("naranja")
        cv.ellipse(27, cy + 2, 2, 6, m)                # cola de caballo
        cv.put(27, cy - 2, l)
        cv.rect(25, cy - 7, 3, 3, "i_violeta1")        # gomita
    elif part == "hat":
        cv.hline(8, cy - 12, 17, "i_noche0")            # vincha de los auriculares
        cv.put(7, cy - 11, "i_noche0")
        cv.put(25, cy - 11, "i_noche0")
        for x in (3, 26):
            cv.rect(x, cy - 2, 4, 6, "i_noche1")
            cv.put(x, cy - 2, "i_noche3")
    elif part == "front":
        cv.vline(25, 30 + oy, 8, "i_gris0")             # micrófono de mano
        cv.ellipse(25, 28 + oy, 2, 2, "i_gris2")
        cv.put(24, 27 + oy, "iWh")
        cv.rect(23, 32 + oy, 5, 3, "i_rojo1")          # cubo de la radio
        cv.put(24, 33 + oy, "iWh")


def tano(cv, part, pose, f, oy):
    """El Tano: proveedor «sin factura». Engominado, anteojos negros, cadena de oro."""
    cy = C.HEAD_CY + oy
    if part == "torso":
        cv.rect(14, 27 + oy, 5, 5, "iK2")              # camisa abierta
        cv.put(16, 30 + oy, "iK3")
        for i in range(5):                              # cadena de oro
            cv.put(13 + i, 28 + oy + (i if i < 3 else 4 - i), "i_amarillo1")
        cv.put(16, 31 + oy, "i_amarillo3")
    elif part == "hair":
        s, m, l, h = ramp("pelo_negro")
        for x in range(6, 27):
            for y in range(cy - 11, cy - 3):
                if C.in_head(x, y, oy):
                    cv.put(x, y, m if (x + y) % 3 else s)
        for x in range(8, 22, 2):
            cv.put(x, cy - 9 + (x % 4 == 0), h)
    elif part == "face":
        sunglasses(cv, oy)
        cv.hline(15, cy + 6, 4, "iEye")
        cv.put(19, cy + 5, "iEye")


def anibal(cv, part, pose, f, oy):
    """Don Aníbal: meteorólogo del pueblo. Boina, barba blanca, saco de lana, paraguas."""
    cy = C.HEAD_CY + oy
    if part == "torso":
        for y in range(29, 37, 2):                     # botones del saco
            cv.put(16, y + oy, "i_marron0")
    elif part == "face":
        beard(cv, "blanco", oy)
        cv.hline(10, cy - 3, 4, "iWh")
        cv.hline(19, cy - 3, 4, "iWh")
    elif part == "front":
        cv.vline(25, 30 + oy, 13, "i_noche0")          # paraguas cerrado
        cv.rect(24, 32 + oy, 3, 8, "i_azul1")
        cv.put(24, 32 + oy, "i_azul2")
        cv.rect(24, 29 + oy, 3, 1, "i_marron1")


NPCS = {
    # id: (función, piel, pelo base, estilo, ropa, pantalón, ancho, disco)
    "ramon": (ramon, 2, "pelo_negro", "flequillo", "rojo", "azul", 13, "campo"),
    "gomez": (gomez, 0, "pelo_negro", "pelado", "gris", "gris", 12, "oficina"),
    "marta": (marta, 1, "pelo_castano", "rodete", "rojo", "noche", 11, "cielo"),
    "beto": (beto, 2, "pelo_negro", "rulos", "azul", "noche", 14, "gremio"),
    "lola": (lola, 0, "naranja", "flequillo", "violeta", "noche", 11, "radio"),
    "tano": (tano, 1, "pelo_negro", "pelado", "noche", "noche", 12, "noche"),
    "anibal": (anibal, 0, "pelo_canoso", "boina", "verde", "marron", 13, "lluvia"),
}

BOSSES = {
    # id: (función, piel, pelo base, estilo, ropa (brazos/torso), pantalón, ancho, región)
    "araoz": (araoz, 0, "pelo_canoso", "pelado", "fucsia", "fucsia", 12, "noa"),
    "kunz": (kunz, 3, "pelo_rojo", "flequillo", "blanco", "cuero", 14, "nea"),
    "bressan": (bressan, 1, "pelo_negro", "largo", "bordo", "bordo", 11, "cuyo"),
    "lofredo": (lofredo, 0, "plata", "pelado", "pelaje", "pelaje", 14, "patagonia"),
    "irigoyen": (irigoyen, 2, "pelo_negro", "flequillo", "punzo", "noche", 14, "pampeana"),
    "varela": (varela, 1, "plata", "pelado", "traje", "traje", 13, "centro"),
}


def boss(bid, pose, f):
    fn, skin_i, hair_r, style, cloth, pants, width, _ = BOSSES[bid] if bid in BOSSES else NPCS[bid]
    skin = C.SKINS[skin_i]
    cv = Canvas(FW, FH)
    oy = {"idle": (0, 1)[min(f, 1)], "celebrate": (-4, -2)[min(f, 1)], "walk": (0, -1, 0, -1)[f]}.get(pose, 0)
    mood = {"walk": "idle", "idle": "idle", "work": "idle", "celebrate": "celebrate", "happy": "happy", "sad": "sad"}[pose]
    x0 = 16 - width // 2
    fn(cv, "back", pose, f, oy)
    if pose == "celebrate":
        C.arm(cv, x0 - 3, 26 + oy, -2, -20 if f == 0 else -17, cloth, skin, True)
    elif pose == "walk":
        C.arm(cv, x0 - 3, 28 + oy, (2, 0, -3, 0)[f] - 1, 7, cloth, skin)
    else:
        C.arm(cv, x0 - 3, 28 + oy, -1, 7, cloth, skin)
    C.legs(cv, pose, f, pants, oy if pose == "celebrate" else 0)
    C.torso(cv, cloth, "", width, oy)
    fn(cv, "body", pose, f, oy)
    fn(cv, "torso", pose, f, oy)
    C.head(cv, skin, oy)
    if style != "pelado":
        C.hair(cv, hair_r, style, oy)
    fn(cv, "hair", pose, f, oy)
    C.face(cv, mood, f, oy, "", pose == "idle")
    fn(cv, "face", pose, f, oy)
    fn(cv, "hat", pose, f, oy)
    xr = x0 + width - 1
    if pose == "celebrate":
        C.arm(cv, xr + 1, 26 + oy, 2, -20 if f == 0 else -17, cloth, skin, True)
        for sx, sy in (((1, 14), (29, 18)) if f == 0 else ((2, 20), (28, 12))):
            C.star(cv, sx, sy)
    elif pose == "happy":
        C.arm(cv, xr, 27 + oy, 3, -6, cloth, skin, True)
    elif pose == "walk":
        C.arm(cv, xr + 1, 28 + oy, (-3, 0, 2, 0)[f] + 1, 7, cloth, skin)
    else:
        C.arm(cv, xr + 1, 28 + oy, 1, 7, cloth, skin)
    fn(cv, "front", pose, f, oy)
    C.outline_pass(cv)
    C.shadow(cv, oy if pose == "celebrate" else 0)
    return cv


def portrait(bid):
    """Busto del cuadro quieto sobre un disco del color de su región (32x32)."""
    from PIL import Image, ImageDraw
    spr = boss(bid, "idle", 0).img
    dk, md, lt = DISC[(BOSSES[bid] if bid in BOSSES else NPCS[bid])[7]]
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    mask = Image.new("L", (32, 32), 0)
    ImageDraw.Draw(mask).ellipse((1, 1, 30, 30), fill=255)
    bg = Image.new("RGBA", (32, 32), md)
    d = ImageDraw.Draw(bg)
    d.rectangle((0, 0, 31, 9), fill=lt)
    d.rectangle((0, 24, 31, 31), fill=dk)
    img.paste(bg, (0, 0), mask)
    bust = spr.crop((0, 0, 32, 32))
    layer = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    layer.paste(bust, (0, 1), bust)
    alpha = Image.composite(layer.split()[3], Image.new("L", (32, 32), 0), mask)
    layer.putalpha(alpha)
    img.alpha_composite(layer)
    ImageDraw.Draw(img).ellipse((0, 0, 31, 31), outline=rgba("iO"), width=1)
    return img


def main():
    d = os.path.join(ROOT, "assets", "personajes")
    p = os.path.join(ROOT, "assets", "iconos", "story")
    os.makedirs(p, exist_ok=True)
    for bid in BOSSES:
        sheet([boss(bid, pose, f) for pose, f in C.POSES]).save(os.path.join(d, "boss_%s.png" % bid))
        portrait(bid).save(os.path.join(p, "%s.png" % bid))
    for nid in NPCS:
        portrait(nid).save(os.path.join(p, "%s.png" % nid))
    print("jefes:", ", ".join(BOSSES), "· personajes:", ", ".join(NPCS))


if __name__ == "__main__":
    main()
