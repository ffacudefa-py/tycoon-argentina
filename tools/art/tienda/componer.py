# Arma las capturas de la ficha: título arriba (240 px) + juego 360x640 ampliado x3 sin suavizar.
import sys, os
from PIL import Image, ImageDraw, ImageFont
SRC = 'D:/Users/Family/tmp/tienda_shots'
OUT = sys.argv[1]
FONT = 'D:/Users/Family/tycoon-argentina-v11/assets/fonts/VT323-Regular.ttf'
SEL = [
    ('t01_inicio', 'Armá tu imperio', 'en la Argentina'),
    ('t03_fachada_bodega_malbec', 'Vendé, reponé', 'y subí de nivel'),
    ('t04_mapa', 'Conquistá las', '24 provincias'),
    ('t06_chancleta_1', '¡Sacá a los ladrones', 'a chancletazos!'),
    ('t07_coima', 'Arreglá con', 'la comisaría'),
    ('t05_empleados', 'Contratá empleados', 'con personalidad'),
    ('t03_fachada_electronica', 'Del NOA a', 'Tierra del Fuego'),
    ('t08_amigos', 'Jugá con amigos', 'y mandales mates'),
]
BG = (61, 36, 22); BG2 = (109, 67, 43); GOLD = (255, 224, 122); CREAM = (255, 244, 220); SH = (30, 16, 8)
os.makedirs(OUT, exist_ok=True)
f1 = ImageFont.truetype(FONT, 104)
for i, (name, l1, l2) in enumerate(SEL, 1):
    g = Image.open(f'{SRC}/{name}.png').convert('RGB')
    assert g.size == (360, 640), g.size
    g = g.resize((1080, 1920), Image.NEAREST)
    im = Image.new('RGB', (1080, 2160), BG)
    d = ImageDraw.Draw(im)
    # franja con textura de rayas suaves, como la madera de la interfaz
    for y in range(0, 240, 12):
        d.rectangle([0, y, 1080, y + 5], fill=(66, 40, 25))
    d.rectangle([0, 228, 1080, 239], fill=GOLD)
    d.rectangle([0, 234, 1080, 239], fill=(200, 133, 85))
    for k, (txt, col) in enumerate([(l1, CREAM), (l2, GOLD)]):
        w = d.textlength(txt, font=f1)
        x = (1080 - w) / 2; y = 18 + k * 98
        for dx, dy in [(-6,0),(6,0),(0,-6),(0,6),(-6,-6),(6,6),(-6,6),(6,-6),(0,9),(6,9),(-6,9)]:
            d.text((x + dx, y + dy), txt, font=f1, fill=SH)
        d.text((x, y), txt, font=f1, fill=col)
    im.paste(g, (0, 240))
    im.save(f'{OUT}/{i:02d}_{name[4:]}.png', optimize=True)
    print(i, name)
