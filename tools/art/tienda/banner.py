# Gráfico de funciones 1024x500: paisaje del inicio (x3), logo (x2), lema y un teléfono con el juego.
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter
R = 'D:/Users/Family/tycoon-argentina-v11/'
OUT, Y0, X0 = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
SHOT = sys.argv[4] if len(sys.argv) > 4 else 'D:/Users/Family/tmp/tienda_shots/t03_fachada_bodega_malbec.png'
L = ['start_sky', 'start_andes', 'start_hills', 'start_valley', 'start_viaduct', 'start_road', 'start_fore']
post = Image.new('RGBA', (480, 900))
for n in L:
    post.alpha_composite(Image.open(R + 'assets/escenarios/start/' + n + '.png').convert('RGBA'))
band = post.crop((0, Y0, 480, Y0 + 250))
ext = Image.new('RGBA', (512, 250))
ext.paste(band, (0, 0))
ext.paste(band.crop((448, 0, 480, 250)).transpose(Image.FLIP_LEFT_RIGHT), (480, 0))   # borde derecho espejado (queda detrás del teléfono)
bg = ext.resize((1024, 500), Image.NEAREST)
im = bg.convert('RGBA')
# sombra suave a la izquierda para que se lean el logo y el lema
sh = Image.new('L', (1024, 500), 0)
d = ImageDraw.Draw(sh)
d.ellipse((-200, 10, 820, 560), fill=int(sys.argv[5]) if len(sys.argv) > 5 else 90)
sh = sh.filter(ImageFilter.GaussianBlur(70))
im = Image.composite(Image.new('RGBA', im.size, (20, 12, 40, 255)), im, sh)
logo = Image.open(R + 'web/img/logo.png').convert('RGBA')
logo = logo.resize((logo.width * 2, logo.height * 2), Image.NEAREST)
lx, ly = 26, 58
im.alpha_composite(logo, (lx, ly))
f = ImageFont.truetype(R + 'assets/fonts/VT323-Regular.ttf', 54)
d = ImageDraw.Draw(im)
lines = ['Conquistá la Argentina,', 'negocio por negocio.']
for k, t in enumerate(lines):
    w = d.textlength(t, font=f)
    x = lx + (logo.width - w) / 2; y = ly + logo.height + 18 + k * 50
    for dx in (-3, 0, 3):
        for dy in (-3, 0, 3, 5):
            d.text((x + dx, y + dy), t, font=f, fill=(30, 16, 8))
    d.text((x, y), t, font=f, fill=(255, 244, 220) if k == 0 else (255, 224, 122))
# teléfono
scr = Image.open(SHOT).convert('RGB')
sw, shh = 216, 384
scr = scr.resize((sw * 2, shh * 2), Image.NEAREST).resize((sw, shh), Image.LANCZOS)
pad, top = 10, 22
pw, ph = sw + pad * 2, shh + pad + top
px, py = 1024 - pw - 30, (500 - ph) // 2 + 6
shadow = Image.new('L', (1024, 500), 0)
ImageDraw.Draw(shadow).rounded_rectangle((px + 8, py + 14, px + pw + 8, py + ph + 14), 30, fill=150)
shadow = shadow.filter(ImageFilter.GaussianBlur(12))
im = Image.composite(Image.new('RGBA', im.size, (10, 5, 20, 255)), im, shadow)
d = ImageDraw.Draw(im)
d.rounded_rectangle((px, py, px + pw, py + ph), 28, fill=(28, 24, 34), outline=(90, 80, 100), width=3)
d.rounded_rectangle((px + pw // 2 - 26, py + 8, px + pw // 2 + 26, py + 13), 3, fill=(60, 54, 70))
im.paste(scr, (px + pad, py + top))
im.convert('RGB').save(OUT, optimize=True)
print(OUT, im.size)
