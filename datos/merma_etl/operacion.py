"""Operación de la base: restaurar un respaldo (RNF-10) y recargar la base mixta.

Lo usan herramientas/restaurar_respaldo.py y herramientas/recarga_supabase.py. Aquí queda
la lógica que se puede probar: qué URL es local, dónde están pg_dump, pg_restore y gpg,
los conteos por tabla y los pasos de la recarga.
"""
from __future__ import annotations

import os
import re
import shutil
import subprocess
import tempfile
import time
from dataclasses import dataclass, field
from datetime import date, datetime, time as hora, timedelta
from pathlib import Path
from urllib.parse import urlparse, urlunparse
from zoneinfo import ZoneInfo

import psycopg

ESQUEMAS = ("staging", "dw", "app", "simulacion", "monitoreo")
HOSTS_LOCALES = {"localhost", "127.0.0.1", "::1"}

# Mismos conteos que escribe el flujo de respaldo (conteos.txt): tabla;filas
SQL_CONTEOS = """
SELECT n.nspname || '.' || c.relname AS tabla,
       (xpath('/row/n/text()', query_to_xml(format('SELECT count(*) AS n FROM %%I.%%I', n.nspname, c.relname),
                                           false, true, '')))[1]::text::bigint AS filas
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'r' AND n.nspname = ANY(%s)
ORDER BY 1"""

# Tablas que deben coincidir entre dos bases recargadas igual (usuarios y accesos no)
TABLAS_COMPARABLES = re.compile(r"^(dw\.|simulacion\.|app\.(alerta|etl_rechazo|categoria|umbral_riesgo)$)")


# ------------------------------------------------------------------ URLs

def es_local(url: str) -> bool:
    return (urlparse(url).hostname or "") in HOSTS_LOCALES


def describir_url(url: str) -> str:
    """host:puerto/base, sin usuario ni contraseña (para mostrar en pantalla)."""
    u = urlparse(url)
    return f"{u.hostname}:{u.port or 5432}{u.path}"


def con_base(url: str, base: str) -> str:
    """La misma URL apuntando a otra base del mismo servidor."""
    return urlunparse(urlparse(url)._replace(path="/" + base))


def exigir_local(url: str) -> None:
    if not es_local(url):
        raise PermissionError(f"la base {describir_url(url)} no es local: esta operación solo se hace en localhost")


# ------------------------------------------------------------------ herramientas externas

def _version(ruta: Path) -> tuple[int, ...]:
    m = re.search(r"(\d+)(?:\.(\d+))?", subprocess.run([str(ruta), "--version"], capture_output=True,
                                                       text=True).stdout)
    return tuple(int(x) for x in m.groups() if x) if m else (0,)


def buscar_herramienta(nombre: str) -> Path:
    """Ruta de pg_dump, pg_restore, psql o gpg: primero el PATH, luego las carpetas de
    instalación habituales en Windows (PostgreSQL más nuevo y el gpg de Git)."""
    en_path = shutil.which(nombre)
    if en_path:
        return Path(en_path)
    exe = nombre + ".exe"
    candidatos: list[Path] = []
    if nombre == "gpg":
        candidatos = [Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "Git" / "usr" / "bin" / exe]
    else:
        raiz = Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "PostgreSQL"
        if raiz.exists():
            versiones = sorted((p for p in raiz.iterdir() if (p / "bin" / exe).exists()),
                               key=lambda p: int(p.name) if p.name.isdigit() else 0, reverse=True)
            candidatos = [v / "bin" / exe for v in versiones]
    for c in candidatos:
        if c.exists():
            return c
    raise FileNotFoundError(f"no se encontró {nombre}: instálelo o agréguelo al PATH")


def version_servidor(url: str) -> int:
    with psycopg.connect(url) as c:
        return int(c.execute("SELECT current_setting('server_version_num')::int / 10000").fetchone()[0])


# ------------------------------------------------------------------ conteos

def contar_tablas(url: str, esquemas: tuple[str, ...] = ESQUEMAS) -> dict[str, int]:
    with psycopg.connect(url) as c:
        return {t: int(n) for t, n in c.execute(SQL_CONTEOS, (list(esquemas),))}


def leer_conteos(texto: str) -> dict[str, int]:
    """Lee conteos.txt (una línea `esquema.tabla;filas` por tabla)."""
    conteos = {}
    for linea in texto.splitlines():
        if ";" in linea:
            tabla, n = linea.strip().rsplit(";", 1)
            conteos[tabla] = int(n)
    return conteos


def comparar_conteos(esperados: dict[str, int], obtenidos: dict[str, int],
                     solo: re.Pattern | None = None) -> list[tuple[str, int | None, int | None]]:
    """Tablas cuyo conteo difiere (o que faltan en uno de los dos)."""
    tablas = sorted(set(esperados) | set(obtenidos))
    if solo is not None:
        tablas = [t for t in tablas if solo.search(t)]
    return [(t, esperados.get(t), obtenidos.get(t)) for t in tablas if esperados.get(t) != obtenidos.get(t)]


# ------------------------------------------------------------------ restauración (RNF-10)

@dataclass
class ResultadoRestauracion:
    base: str
    tiempos: dict[str, float] = field(default_factory=dict)
    conteos: dict[str, int] = field(default_factory=dict)
    diferencias: list = field(default_factory=list)

    @property
    def total_segundos(self) -> float:
        return sum(self.tiempos.values())


def restaurar(archivo: Path, destino: str, clave: str | None = None, reemplazar: bool = False,
              conteos_esperados: dict[str, int] | None = None) -> ResultadoRestauracion:
    """Descifra (si es .gpg) y restaura un respaldo en una base local nueva, midiendo cada etapa.

    La base de destino debe estar en localhost. Si existe, solo se reemplaza con reemplazar=True."""
    exigir_local(destino)
    archivo = Path(archivo)
    base = urlparse(destino).path.lstrip("/")
    if not re.fullmatch(r"[a-z0-9_]+", base):
        raise ValueError(f"nombre de base no válido: {base!r}")
    r = ResultadoRestauracion(base=base)
    with tempfile.TemporaryDirectory(prefix="vigiamerma_restaurar_") as tmp:
        dump = archivo
        if archivo.suffix == ".gpg":
            if not clave:
                raise ValueError("falta la clave del respaldo (RESPALDO_CLAVE)")
            t = time.perf_counter()
            dump = Path(tmp) / archivo.with_suffix("").name
            subprocess.run([str(buscar_herramienta("gpg")), "--batch", "--yes", "--pinentry-mode", "loopback",
                            "--passphrase-fd", "0", "--decrypt", "--output", str(dump), str(archivo)],
                           input=clave.encode(), check=True, capture_output=True)
            r.tiempos["descifrar"] = time.perf_counter() - t

        t = time.perf_counter()
        with psycopg.connect(con_base(destino, "postgres"), autocommit=True) as c:
            existe = c.execute("SELECT 1 FROM pg_database WHERE datname = %s", (base,)).fetchone()
            if existe and not reemplazar:
                raise FileExistsError(f"la base {base} ya existe: use --reemplazar para borrarla y restaurar")
            if existe:
                c.execute(f'DROP DATABASE "{base}" WITH (FORCE)')
            c.execute(f'CREATE DATABASE "{base}"')
        r.tiempos["crear_base"] = time.perf_counter() - t

        t = time.perf_counter()
        subprocess.run([str(buscar_herramienta("pg_restore")), "--no-owner", "--no-privileges", "--exit-on-error",
                        "--dbname", destino, str(dump)], check=True, capture_output=True)
        r.tiempos["pg_restore"] = time.perf_counter() - t

    t = time.perf_counter()
    r.conteos = contar_tablas(destino)
    r.tiempos["verificar"] = time.perf_counter() - t
    if conteos_esperados is not None:
        r.diferencias = comparar_conteos(conteos_esperados, r.conteos)
    return r


def respaldar(origen: str, archivo: Path, esquemas: tuple[str, ...] = ESQUEMAS) -> Path:
    """pg_dump en formato custom de los esquemas del sistema (sin dueños ni permisos)."""
    pg_dump = buscar_herramienta("pg_dump")
    servidor = version_servidor(origen)
    if _version(pg_dump)[0] < servidor:
        raise RuntimeError(f"{pg_dump} es más antiguo que el servidor (PostgreSQL {servidor}): "
                           "instale un cliente de la misma versión o más nuevo")
    archivo = Path(archivo)
    archivo.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([str(pg_dump), "--format=custom", "--no-owner", "--no-privileges",
                    *[f"--schema={e}" for e in esquemas], "--file", str(archivo), origen],
                   check=True, capture_output=True)
    return archivo


# ------------------------------------------------------------------ recarga de la base mixta

@dataclass
class Paso:
    titulo: str
    explicacion: str
    comando: list[str] | None = None    # comando de merma_etl (sin "python -m merma_etl")


def pasos_recarga(seleccion: Path, carpeta: Path) -> list[Paso]:
    """Pasos de la recarga, en orden. El respaldo previo y la comparación final los ejecuta
    el script; el resto son comandos de merma_etl. Ninguna carga envía notificaciones."""
    return [
        Paso("Respaldo previo", "pg_dump de staging, dw, app y simulacion a un archivo local."),
        Paso("Esquema", "Aplica los scripts 01 a 12 (incluye 10_base_mixta.sql, 11_simulacion.sql y 12_monitoreo.sql). "
             "Son idempotentes.", ["esquema"]),
        Paso("Reiniciar el DW", "Borra el DW, las alertas y la bitácora. Conserva usuarios, áreas y umbrales.",
             ["reiniciar-dw", "--confirmar"]),
        Paso("Generar la base mixta", f"Archivos del 01-09 al 30-11 desde {seleccion.name}, en {carpeta}.",
             ["generar-mixto", "--seleccion", str(seleccion), "--salida", str(carpeta)]),
        Paso("Cargar la base mixta", "Carga histórica, sin notificaciones.",
             ["cargar", "--entrada", str(carpeta), "--sin-notificaciones"]),
        Paso("Registrar la simulación", "Guarda los parámetros en el esquema simulacion (los usa el flujo diario).",
             ["registrar-simulacion", "--carpeta", str(carpeta)]),
        Paso("Ponerse al día", "Genera y carga desde el 01-12 hasta ayer, sin notificaciones.",
             ["ponerse-al-dia", "--origen", "manual", "--sin-notificaciones"]),
        Paso("Comparar con la base de referencia", "Conteos del DW, las alertas y la simulación."),
    ]


def entorno_recarga(destino: str) -> dict[str, str]:
    """Variables para los comandos de la recarga: la base de destino y Firebase desactivado."""
    return {**os.environ, "DATABASE_URL": destino, "FIREBASE_CREDENCIALES": "", "PYTHONIOENCODING": "utf-8"}


# ------------------------------------------------------------------ disponibilidad (RNF-07)

ZONA_CHILE = ZoneInfo("America/Santiago")
# Verificaciones programadas en cron-job.org (*/10 9-21 * * *, hora de Chile): la primera a las 09:00
# y la última a las 21:50, 78 por día.
HORARIO_VERIFICACION = (hora(9, 0), hora(21, 50))
PERIODO_MONITOR_MIN = 10          # el flujo disponibilidad.yml consulta /salud cada 10 minutos
# Cada verificación corre unos segundos o minutos después de su hora (el llamado y el arranque del
# flujo). Por eso la ventana cierra un período después de la última: la de las 21:50 cuenta si se
# hizo antes de las 22:00.
CIERRE_VERIFICACION = hora(22, 0)
HUECO_MIN = 2 * PERIODO_MONITOR_MIN   # más de 20 minutos sin verificar = el monitor no corrió
META_DISPONIBILIDAD = 95.0        # RNF-07: operativo en al menos el 95 % de las verificaciones


@dataclass
class Hueco:
    desde: datetime
    hasta: datetime

    @property
    def minutos(self) -> int:
        return round((self.hasta - self.desde).total_seconds() / 60)


@dataclass
class DiaDisponibilidad:
    fecha: date
    verificaciones: int = 0
    operativas: int = 0
    caidas: list[datetime] = field(default_factory=list)
    huecos: list[Hueco] = field(default_factory=list)

    @property
    def porcentaje(self) -> float | None:
        return round(100 * self.operativas / self.verificaciones, 2) if self.verificaciones else None

    @property
    def esperadas(self) -> int:
        inicio, ultima = HORARIO_VERIFICACION
        return (ultima.hour * 60 + ultima.minute - inicio.hour * 60 - inicio.minute) // PERIODO_MONITOR_MIN + 1


def en_horario(momento: datetime) -> bool:
    t = momento.astimezone(ZONA_CHILE).time()
    return HORARIO_VERIFICACION[0] <= t < CIERRE_VERIFICACION


def resumir_disponibilidad(verificaciones: list[tuple[datetime, int | None]], desde: date, hasta: date,
                           ahora: datetime | None = None) -> list[DiaDisponibilidad]:
    """Disponibilidad por día en el horario de verificación (09:00 a 21:50, con cierre a las 22:00).

    verificaciones: (momento con zona horaria, código HTTP o None si no hubo respuesta).
    El porcentaje usa solo las verificaciones que sí se hicieron. Los huecos son los tramos de
    más de HUECO_MIN minutos sin verificar dentro del horario (incluidos el inicio y el cierre):
    son momentos en que el monitor no corrió, no caídas de la API."""
    ahora = (ahora or datetime.now(ZONA_CHILE)).astimezone(ZONA_CHILE)
    por_dia: dict[date, list] = {}
    for momento, codigo in verificaciones:
        m = momento.astimezone(ZONA_CHILE)
        if en_horario(m) and desde <= m.date() <= hasta:
            por_dia.setdefault(m.date(), []).append((m, codigo))
    dias = []
    d = desde
    while d <= hasta:
        inicio = datetime.combine(d, HORARIO_VERIFICACION[0], ZONA_CHILE)
        fin = min(datetime.combine(d, CIERRE_VERIFICACION, ZONA_CHILE), ahora)
        if fin <= inicio:
            break
        filas = sorted(f for f in por_dia.get(d, []) if f[0] <= fin)
        dia = DiaDisponibilidad(d, len(filas), sum(c == 200 for _, c in filas),
                                caidas=[m for m, c in filas if c != 200])
        anterior = inicio
        for m in [m for m, _ in filas] + [fin]:
            if (m - anterior) > timedelta(minutes=HUECO_MIN):
                dia.huecos.append(Hueco(anterior, m))
            anterior = m
        dias.append(dia)
        d += timedelta(days=1)
    return dias


def leer_verificaciones(url: str, desde: date, hasta: date) -> list[tuple[datetime, int | None]]:
    with psycopg.connect(url) as c:
        return [(m, cod) for m, cod in c.execute(
            """SELECT verificado_en, codigo_http FROM monitoreo.verificacion_salud
               WHERE (verificado_en AT TIME ZONE 'America/Santiago')::date BETWEEN %s AND %s
               ORDER BY verificado_en""", (desde, hasta))]


def informe_disponibilidad(dias: list[DiaDisponibilidad]) -> str:
    total = sum(d.verificaciones for d in dias)
    ok = sum(d.operativas for d in dias)
    porcentaje = round(100 * ok / total, 2) if total else None
    huecos = [h for d in dias for h in d.huecos]
    caidas = [m for d in dias for m in d.caidas]
    f = lambda v: "—" if v is None else f"{v:.2f}".replace(".", ",")  # noqa: E731
    lineas = [
        "# Disponibilidad de la API en horario de atención (RNF-07)", "",
        f"- Período: {dias[0].fecha:%d-%m-%Y} a {dias[-1].fecha:%d-%m-%Y}" if dias else "- Período: sin días",
        f"- Horario de verificación: {HORARIO_VERIFICACION[0]:%H:%M} a {HORARIO_VERIFICACION[1]:%H:%M} (hora de Chile), "
        f"cada {PERIODO_MONITOR_MIN} minutos: {dias[0].esperadas if dias else 0} verificaciones esperadas por día. "
        f"Una verificación atrasada cuenta si se hizo antes de las {CIERRE_VERIFICACION:%H:%M}",
        "- Monitor: flujo `disponibilidad.yml` de GitHub Actions, disparado por cron-job.org, `GET /salud` "
        "(responde HTTP 200 solo si la API y la base de datos funcionan)",
        f"- Criterio: operativo en al menos el {META_DISPONIBILIDAD:.0f} % de las verificaciones hechas", "",
        f"**Resultado: {ok} de {total} verificaciones operativas ({f(porcentaje)} %)"
        + (f" → {'cumple' if porcentaje >= META_DISPONIBILIDAD else 'no cumple'} el RNF-07.**" if total else ".**"),
        "",
        "| Fecha | Verificaciones (de " + str(dias[0].esperadas if dias else 0) + " esperadas) | Operativas | % | "
        "Huecos del monitor | Minutos sin monitor |",
        "|---|---|---|---|---|---|",
    ]
    lineas += [f"| {d.fecha:%d-%m-%Y} | {d.verificaciones} | {d.operativas} | {f(d.porcentaje)} | {len(d.huecos)} | "
               f"{sum(h.minutos for h in d.huecos)} |" for d in dias]
    lineas += ["", "## Verificaciones no operativas", ""]
    lineas += [f"- {m:%d-%m-%Y %H:%M}" for m in caidas] or ["Ninguna."]
    lineas += ["", "## Huecos del monitor", "",
               f"Tramos de más de {HUECO_MIN} minutos sin verificación dentro del horario. No cuentan como caídas: "
               "son momentos en que el programador externo (cron-job.org) no disparó el flujo, o el flujo no se "
               "ejecutó o no pudo guardar el resultado. No entran en el porcentaje.", ""]
    lineas += [f"- {h.desde:%d-%m-%Y %H:%M} a {h.hasta:%H:%M} ({h.minutos} min)" for h in huecos] or ["Ninguno."]
    return "\n".join(lineas) + "\n"
