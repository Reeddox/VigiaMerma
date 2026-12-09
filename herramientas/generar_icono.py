"""Genera el ícono de VigiaMerma: un ojo con una hoja como pupila (diseño propio del proyecto).

Una sola geometría produce:
  app/assets/icono/icono.png              1024 px, fondo de color (ícono clásico de Android)
  app/assets/icono/icono_primer_plano.png 1024 px, transparente (primer plano del ícono adaptativo)
  app/assets/icono/icono_monocromo.png    1024 px, silueta blanca (ícono temático de Android 13)
  app/android/app/src/main/res/drawable/ic_notificacion.xml  vector monocromo de 24 dp (notificaciones)
  --vista-previa archivo.png              una lámina para revisar el diseño antes de generar los íconos

Requiere Pillow (no es dependencia del proyecto):
    python -m pip install Pillow
    python herramientas\\generar_icono.py --vista-previa C:\\ruta\\vista_previa.png
    python herramientas\\generar_icono.py            # escribe los archivos de la app
Después: cd app; dart run flutter_launcher_icons
"""
from __future__ import annotations

import argparse
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

RAIZ = Path(__file__).resolve().parents[1]
CARPETA = RAIZ / "app" / "assets" / "icono"
VECTOR = RAIZ / "app" / "android" / "app" / "src" / "main" / "res" / "drawable" / "ic_notificacion.xml"

COLOR_FONDO = (0x00, 0x79, 0x6B)          # el color base de la app (config.dart)
BLANCO = (255, 255, 255)
N = 96                                     # puntos por curva

# ----------------------------------------------------------------- geometría (unidades: medio ancho del ojo = 1)


def _almendra(ancho: float, alto: float) -> list[tuple[float, float]]:
    """Contorno del ojo: dos parábolas que se juntan en punta."""
    arriba = [(ancho * t, -alto * (1 - t * t)) for t in (-1 + 2 * k / N for k in range(N + 1))]
    abajo = [(x, -y) for x, y in reversed(arriba[1:-1])]
    return arriba + abajo


def _hoja(largo: float, ancho: float, angulo: float) -> list[tuple[float, float]]:
    """Hoja con punta en ambos extremos, girada `angulo` grados."""
    c, s = math.cos(math.radians(angulo)), math.sin(math.radians(angulo))
    arriba = [(largo * t, -ancho * (1 - t * t) ** 0.8) for t in (-1 + 2 * k / N for k in range(N + 1))]
    puntos = arriba + [(x, -y) for x, y in reversed(arriba[1:-1])]
    return [(x * c - y * s, x * s + y * c) for x, y in puntos]


def _circulo(r: float) -> list[tuple[float, float]]:
    return [(r * math.cos(2 * math.pi * k / N), r * math.sin(2 * math.pi * k / N)) for k in range(N)]


OJO_EXTERIOR = _almendra(1.0, 0.60)
OJO_INTERIOR = _almendra(0.80, 0.42)
IRIS = _circulo(0.37)
HOJA = _hoja(0.27, 0.14, -45)               # pupila (ícono a color)
NERVIO = [(-0.17, 0.17), (0.17, -0.17)]     # nervio central de la hoja, a lo largo del eje
HOJA_SILUETA = _hoja(0.34, 0.18, -45)       # pupila más grande en la silueta (se lee mejor a 24 dp)


def _a_pixeles(puntos, escala: float, cx: float, cy: float):
    return [(cx + x * escala, cy + y * escala) for x, y in puntos]


def dibujar(tamano: int, escala: float, fondo: tuple | None, silueta: bool = False,
            redondeo: float = 0.0, superm: int = 4) -> Image.Image:
    """Dibuja el ícono. escala = píxeles por unidad (medio ancho del ojo)."""
    t = tamano * superm
    img = Image.new("RGBA", (t, t), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if fondo is not None:
        d.rounded_rectangle((0, 0, t - 1, t - 1), radius=int(redondeo * t), fill=fondo + (255,))
    e, c = escala * superm, t / 2
    p = lambda pts: _a_pixeles(pts, e, c, c)  # noqa: E731
    hueco = fondo + (255,) if fondo is not None else (0, 0, 0, 0)
    d.polygon(p(OJO_EXTERIOR), fill=BLANCO + (255,))
    d.polygon(p(OJO_INTERIOR), fill=hueco)
    if silueta:
        d.polygon(p(HOJA_SILUETA), fill=BLANCO + (255,))
    else:
        d.polygon(p(IRIS), fill=BLANCO + (255,))
        d.polygon(p(HOJA), fill=(fondo or COLOR_FONDO) + (255,))
        d.line(p(NERVIO), fill=BLANCO + (255,), width=max(1, int(0.035 * e)))
    return img.resize((tamano, tamano), Image.LANCZOS)


# ----------------------------------------------------------------- archivos

def _ruta_vector(puntos, escala: float, centro: float) -> str:
    pts = _a_pixeles(puntos, escala, centro, centro)
    return "M" + " L".join(f"{x:.2f},{y:.2f}" for x, y in pts) + " Z"


def vector_notificacion() -> str:
    """Vector drawable de 24 dp: anillo del ojo (evenOdd) y hoja, en blanco sobre transparente."""
    escala, centro = 11.0, 12.0                 # el ojo ocupa 22 de los 24 dp
    anillo = _ruta_vector(OJO_EXTERIOR, escala, centro) + " " + _ruta_vector(OJO_INTERIOR, escala, centro)
    hoja = _ruta_vector(HOJA_SILUETA, escala, centro)
    return f"""<?xml version="1.0" encoding="utf-8"?>
<!-- Generado por herramientas/generar_icono.py: ojo con una hoja como pupila, silueta para la barra de estado -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:fillType="evenOdd"
        android:pathData="{anillo}" />
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="{hoja}" />
</vector>
"""


def generar_archivos() -> list[Path]:
    CARPETA.mkdir(parents=True, exist_ok=True)
    # 108 dp de lienzo adaptativo; el ojo (30 dp de medio ancho) queda dentro de la zona segura de 66 dp
    escala_adaptativa = 1024 / 108 * 30
    archivos = {
        CARPETA / "icono.png": dibujar(1024, 1024 * 0.36, COLOR_FONDO),
        CARPETA / "icono_primer_plano.png": dibujar(1024, escala_adaptativa, None),
        CARPETA / "icono_monocromo.png": dibujar(1024, escala_adaptativa, None, silueta=True),
    }
    for ruta, img in archivos.items():
        img.save(ruta, optimize=True)
    VECTOR.write_text(vector_notificacion(), encoding="utf-8")
    return [*archivos, VECTOR]


def vista_previa(ruta: Path) -> None:
    ancho, alto = 1240, 560
    lamina = Image.new("RGB", (ancho, alto), (245, 245, 245))
    d = ImageDraw.Draw(lamina)
    try:
        fuente = ImageFont.truetype("segoeui.ttf", 22)
    except OSError:
        fuente = ImageFont.load_default()

    def rotulo(x, y, texto):
        d.text((x, y), texto, fill=(60, 60, 60), font=fuente)

    # 1) Ícono adaptativo con máscara circular y con máscara de esquinas redondeadas
    escala_adaptativa = 256 / 108 * 30
    for k, (mascara, texto) in enumerate([("circulo", "Adaptativo (círculo)"), ("cuadrado", "Adaptativo (redondeado)")]):
        x0 = 40 + k * 300
        icono = dibujar(256, escala_adaptativa, COLOR_FONDO)
        m = Image.new("L", (256, 256), 0)
        dm = ImageDraw.Draw(m)
        if mascara == "circulo":
            dm.ellipse((0, 0, 255, 255), fill=255)
        else:
            dm.rounded_rectangle((0, 0, 255, 255), radius=56, fill=255)
        lamina.paste(icono, (x0, 40), m)
        rotulo(x0, 310, texto)
    # 2) Tamaño real en el escritorio del teléfono (48 dp ≈ 144 px en xxhdpi, y a 48 px)
    x0 = 640
    for k, tam in enumerate([144, 48]):
        icono = dibujar(tam, tam / 108 * 30, COLOR_FONDO)
        m = Image.new("L", (tam, tam), 0)
        ImageDraw.Draw(m).ellipse((0, 0, tam - 1, tam - 1), fill=255)
        lamina.paste(icono, (x0 + k * 180, 40 + (144 - tam) // 2), m)
    rotulo(x0, 310, "Tamaño real (144 y 48 px)")
    # 3) Notificación: silueta sobre la barra de estado oscura y sobre una clara
    x0 = 40
    for k, (barra, color) in enumerate([((32, 32, 32), BLANCO), ((235, 235, 235), (70, 70, 70))]):
        y0 = 380 + k * 80
        d.rectangle((x0, y0, x0 + 560, y0 + 60), fill=barra)
        for j, tam in enumerate([48, 24]):
            sil = dibujar(tam, tam * 11 / 24, None, silueta=True)
            capa = Image.new("RGBA", sil.size, color + (255,))
            capa.putalpha(sil.getchannel("A"))
            lamina.paste(capa, (x0 + 20 + j * 70, y0 + (60 - tam) // 2), capa)
        d.text((x0 + 170, y0 + 16), "VigiaMerma · 3 productos en riesgo alto", fill=color, font=fuente)
    rotulo(640, 400, "Ícono de notificación (silueta) en la")
    rotulo(640, 430, "barra de estado oscura y clara, a 48 y 24 px")
    ruta.parent.mkdir(parents=True, exist_ok=True)
    lamina.save(ruta)


if __name__ == "__main__":
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("--vista-previa", type=Path, help="solo escribe la lámina de revisión en esta ruta")
    args = a.parse_args()
    if args.vista_previa:
        vista_previa(args.vista_previa)
        print(f"Vista previa en {args.vista_previa}")
    else:
        for r in generar_archivos():
            print(f"escrito {r.relative_to(RAIZ)}")
