"""Aligera la web pública para que entre en la cuota gratis de Firebase Hosting.

El plan Spark corta el sitio (incluidas la política de privacidad, app-ads.txt y
borrar-cuenta, que Play y AdMob necesitan) cuando se pasan ~360 MB de descarga
en el día. pioneros.html pesaba ~1,7 MB por visita: unas 200 visitas lo tiraban.

Hace dos cosas, a partir de los archivos fuente que ya están en web/:
  * img/*.png grandes (pilares, region_*) -> .webp sin pérdida (mismo píxel).
  * fonts/VT323-Regular.ttf -> fonts/VT323.woff, sólo con los caracteres
    latinos que usa la web (ASCII, Latin-1, comillas tipográficas, rayas, €…).

Volver a correrlo cada vez que cambien esos PNG (p. ej. tras tools/art/pilares_web.py).
Uso: python tools/web/aligerar_web.py
"""
from pathlib import Path

from fontTools import subset
from PIL import Image

WEB = Path(__file__).resolve().parents[2] / "web"
PNGS = ["pilares.png", "region_noa.png", "region_nea.png", "region_cuyo.png",
        "region_centro.png", "region_pampeana.png", "region_patagonia.png"]


def to_webp(name: str) -> None:
    src = WEB / "img" / name
    dst = src.with_suffix(".webp")
    with Image.open(src) as im:
        im = im.convert("RGBA") if im.mode in ("P", "LA", "RGBA") else im.convert("RGB")
        im.save(dst, "WEBP", lossless=True, quality=100, method=6)
    with Image.open(src) as a, Image.open(dst) as b:
        assert a.size == b.size
        if a.convert("RGBA").tobytes() != b.convert("RGBA").tobytes():
            raise SystemExit(f"{name}: el webp no es idéntico píxel a píxel")
    print(f"{name}: {src.stat().st_size // 1024} KB -> {dst.name} {dst.stat().st_size // 1024} KB")


def font() -> None:
    src = WEB / "fonts" / "VT323-Regular.ttf"
    dst = WEB / "fonts" / "VT323.woff"
    opts = subset.Options()
    opts.flavor = "woff"
    opts.layout_features = ["*"]
    opts.name_IDs = ["*"]          # conserva copyright/licencia OFL
    opts.notdef_outline = True
    f = subset.load_font(str(src), opts)
    s = subset.Subsetter(opts)
    s.populate(unicodes=list(range(0x20, 0x7F)) + list(range(0xA0, 0x180))
               + [0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2026, 0x20AC, 0x2192, 0x2190, 0x22EF, 0x2709, 0x2713])
    s.subset(f)
    subset.save_font(f, str(dst), opts)
    print(f"VT323: {src.stat().st_size // 1024} KB -> {dst.name} {dst.stat().st_size // 1024} KB")


if __name__ == "__main__":
    for n in PNGS:
        to_webp(n)
    font()
