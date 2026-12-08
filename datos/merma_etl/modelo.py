"""Exporta el modelo del esquema dw para erwin y para la documentación.

Lee el catálogo de PostgreSQL (no el código), por lo que el resultado siempre
coincide con la base real:

  dw_erwin.sql        DDL limpio (solo CREATE TABLE, restricciones, índices y comentarios)
                      para "Reverse Engineer → From script file" en erwin.
  diccionario_dw.md   Diccionario de datos: entidades, atributos, tipos, reglas y relaciones,
                      con un diagrama Mermaid que GitHub muestra como imagen.

Uso:  python -m merma_etl exportar-modelo --salida ../docs/modelo-datos
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

import psycopg

ESQUEMA = "dw"

# Nombres de negocio para el modelo lógico de erwin
NOMBRES_LOGICOS = {
    "dim_tiempo": "Tiempo",
    "dim_producto": "Producto",
    "dim_motivo": "Motivo de Merma",
    "hechos_inventario": "Inventario Diario",
    "hechos_ventas": "Venta Diaria",
    "hechos_merma": "Registro de Merma",
    "hechos_riesgo": "Indicador de Riesgo",
    "hechos_riesgo_lote": "Riesgo por Lote",
}
ATRIBUTOS_LOGICOS = {
    "fecha_key": "Fecha", "producto_key": "Producto", "motivo_key": "Motivo", "merma_key": "Registro de Merma",
    "fecha_vencimiento_key": "Fecha de Vencimiento", "sku": "SKU", "vpd": "Venta Promedio Diaria",
    "dhr": "Días Hasta Retiro", "dc": "Días de Cobertura", "ur": "Unidades en Riesgo", "ir": "Índice de Riesgo",
    "dias_vpd": "Días para VPD", "anio": "Año", "anio_iso": "Año ISO", "anio_mes": "Año Mes",
    "semana_iso": "Semana ISO", "dia_semana": "Día de la Semana", "dia": "Día", "es_fin_de_semana": "Es Fin de Semana",
    "dias_anticipacion": "Días de Anticipación", "dias_hasta_vencimiento": "Días Hasta Vencimiento",
    "descripcion": "Descripción", "codigo": "Código", "categoria_codigo": "Código de Categoría",
    "categoria_nombre": "Nombre de Categoría", "unidad_medida": "Unidad de Medida",
    "ejecucion_id": "Ejecución ETL", "fecha_actualizacion": "Fecha de Actualización",
    "fecha_calculo": "Fecha de Cálculo", "fecha_carga": "Fecha de Carga", "fecha_alta": "Fecha de Alta",
    "nombre_dia": "Nombre del Día", "nombre_mes": "Nombre del Mes", "es_prevenible": "Es Prevenible",
    "costo_unitario": "Costo Unitario", "costo_total": "Costo Total", "trimestre": "Trimestre",
    "lote": "Lote", "lotes": "Cantidad de Lotes", "unidades_vendibles": "Unidades Vendibles",
}
ORDEN = ["dim_tiempo", "dim_producto", "dim_motivo",
         "hechos_inventario", "hechos_ventas", "hechos_merma", "hechos_riesgo", "hechos_riesgo_lote"]


@dataclass
class Columna:
    nombre: str
    tipo: str
    nulo: bool
    defecto: str | None
    identidad: bool
    comentario: str | None


@dataclass
class Restriccion:
    nombre: str
    tipo: str            # p, u, f, c
    columnas: list[str]
    definicion: str
    tabla_ref: str | None = None
    columnas_ref: list[str] = field(default_factory=list)


@dataclass
class Tabla:
    nombre: str
    comentario: str | None
    columnas: list[Columna]
    restricciones: list[Restriccion]
    indices: list[tuple[str, str]]   # (nombre, definición)

    @property
    def pk(self) -> list[str]:
        return next((r.columnas for r in self.restricciones if r.tipo == "p"), [])

    @property
    def fks(self) -> list[Restriccion]:
        return [r for r in self.restricciones if r.tipo == "f"]


def leer_modelo(url: str) -> list[Tabla]:
    with psycopg.connect(url) as conn:
        tablas = {}
        for nombre, comentario in conn.execute("""
                SELECT c.relname, obj_description(c.oid, 'pg_class')
                FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                WHERE n.nspname = %s AND c.relkind = 'r'""", (ESQUEMA,)):
            tablas[nombre] = Tabla(nombre, comentario, [], [], [])

        for tabla, col, tipo, nulo, defecto, identidad, comentario in conn.execute("""
                SELECT c.relname, a.attname, format_type(a.atttypid, a.atttypmod), NOT a.attnotnull,
                       pg_get_expr(d.adbin, d.adrelid), a.attidentity <> '', col_description(c.oid, a.attnum)
                FROM pg_attribute a
                JOIN pg_class c ON c.oid = a.attrelid JOIN pg_namespace n ON n.oid = c.relnamespace
                LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
                WHERE n.nspname = %s AND c.relkind = 'r' AND a.attnum > 0 AND NOT a.attisdropped
                ORDER BY c.relname, a.attnum""", (ESQUEMA,)):
            tipo = tipo.replace("character varying(", "varchar(").replace("character(", "char(")
            if defecto:  # quita conversiones implícitas que erwin no necesita: 'UN'::bpchar -> 'UN'
                defecto = re.sub(r"::(bpchar|character varying|text)\b", "", defecto)
            tablas[tabla].columnas.append(Columna(col, tipo, nulo, defecto, identidad, comentario))

        for tabla, nombre, tipo, cols, definicion, ref, cols_ref in conn.execute("""
                SELECT t.relname, c.conname, c.contype,
                       ARRAY(SELECT a.attname FROM unnest(c.conkey) WITH ORDINALITY k(n, o)
                             JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n ORDER BY k.o),
                       pg_get_constraintdef(c.oid), r.relname,
                       ARRAY(SELECT a.attname FROM unnest(c.confkey) WITH ORDINALITY k(n, o)
                             JOIN pg_attribute a ON a.attrelid = c.confrelid AND a.attnum = k.n ORDER BY k.o)
                FROM pg_constraint c
                JOIN pg_class t ON t.oid = c.conrelid JOIN pg_namespace n ON n.oid = t.relnamespace
                LEFT JOIN pg_class r ON r.oid = c.confrelid
                WHERE n.nspname = %s AND c.contype IN ('p', 'u', 'f', 'c')
                ORDER BY t.relname, c.contype DESC, c.conname""", (ESQUEMA,)):
            tablas[tabla].restricciones.append(Restriccion(nombre, tipo, list(cols), definicion, ref, list(cols_ref)))

        for tabla, nombre, definicion in conn.execute("""
                SELECT tablename, indexname, indexdef FROM pg_indexes
                WHERE schemaname = %s AND indexname LIKE 'ix\\_%%' ORDER BY tablename, indexname""", (ESQUEMA,)):
            tablas[tabla].indices.append((nombre, definicion))

    orden = [t for t in ORDEN if t in tablas] + sorted(set(tablas) - set(ORDEN))
    return [tablas[t] for t in orden]


# ---------------------------------------------------------------- DDL para erwin

def _sql_texto(texto: str) -> str:
    return "'" + texto.replace("'", "''") + "'"


def limpiar_expresion(expr: str) -> str:
    """Hace legible la definición que devuelve PostgreSQL (sin conversiones implícitas),
    tal como se escribió en 03_dw.sql: más fácil de leer y de importar en erwin."""
    expr = re.sub(r"\((-?\d+(?:\.\d+)?)\)::numeric", r"\1", expr)
    expr = re.sub(r"::(text|bpchar|character varying)\[\]", "", expr)   # (ARRAY[...])::text[]
    expr = re.sub(r"::(text|numeric|bpchar|character varying|integer)\b", "", expr)
    expr = re.sub(r"= ANY \(\(ARRAY\[(.*?)\]\)\)", r"IN (\1)", expr)
    expr = re.sub(r"= ANY \(ARRAY\[(.*?)\]\)", r"IN (\1)", expr)
    expr = re.sub(r"\s+", " ", expr).strip()
    # (dia >= 1) AND (dia <= 31)  ->  dia BETWEEN 1 AND 31
    expr = re.sub(r"\(\((\w+) >= (-?[\d.]+)\) AND \(\1 <= (-?[\d.]+)\)\)", r"(\1 BETWEEN \2 AND \3)", expr)
    return expr


def generar_ddl(tablas: list[Tabla]) -> str:
    """DDL en el estilo que erwin genera para PostgreSQL: tablas con su PK, luego
    ALTER TABLE para únicas, checks y foráneas, índices y comentarios."""
    out = ["-- Modelo físico del data warehouse VigiaMerma (esquema dw) · PostgreSQL",
           "-- Generado desde la base con: python -m merma_etl exportar-modelo",
           "-- Para erwin: Actions → Reverse Engineer → From script file.",
           "-- Las llaves sustitutas son columnas de identidad en la base (autoincrementales).",
           "", f"CREATE SCHEMA {ESQUEMA};", ""]
    for t in tablas:
        lineas = []
        for c in t.columnas:
            linea = f"    {c.nombre:<24} {c.tipo:<26} {'NULL' if c.nulo else 'NOT NULL'}"
            if c.defecto and not c.identidad and "nextval" not in c.defecto:
                linea = f"    {c.nombre:<24} {c.tipo:<26} DEFAULT {c.defecto} {'NULL' if c.nulo else 'NOT NULL'}"
            lineas.append(linea)
        pk = next((r for r in t.restricciones if r.tipo == "p"), None)
        if pk:
            lineas.append(f"    CONSTRAINT {pk.nombre} PRIMARY KEY ({', '.join(pk.columnas)})")
        out.append(f"CREATE TABLE {ESQUEMA}.{t.nombre} (\n" + ",\n".join(lineas) + "\n);\n")

    for tipo, titulo in (("u", "Llaves únicas (llaves de negocio)"), ("c", "Reglas de validación (CHECK)"),
                         ("f", "Relaciones (llaves foráneas)")):
        out.append(f"-- {titulo}")
        for t in tablas:
            for r in t.restricciones:
                if r.tipo == tipo:
                    out.append(f"ALTER TABLE {ESQUEMA}.{t.nombre} ADD CONSTRAINT {r.nombre} "
                               f"{limpiar_expresion(r.definicion)};")
        out.append("")

    out.append("-- Índices")
    for t in tablas:
        out.extend(f"{definicion.replace(' USING btree', '')};" for _, definicion in t.indices)
    out.append("")

    out.append("-- Definiciones (erwin las importa como comentarios de tablas y columnas)")
    for t in tablas:
        if t.comentario:
            out.append(f"COMMENT ON TABLE {ESQUEMA}.{t.nombre} IS {_sql_texto(t.comentario)};")
        for c in t.columnas:
            if c.comentario:
                out.append(f"COMMENT ON COLUMN {ESQUEMA}.{t.nombre}.{c.nombre} IS {_sql_texto(c.comentario)};")
    return "\n".join(out) + "\n"


# ---------------------------------------------------------------- diccionario de datos

def _nombre_logico(columna: str) -> str:
    if columna in ATRIBUTOS_LOGICOS:
        return ATRIBUTOS_LOGICOS[columna]
    return " ".join(p.capitalize() if len(p) > 2 else p for p in columna.split("_")).replace("Anio", "Año")


def _reglas_columna(t: Tabla, col: str) -> list[str]:
    reglas = []
    for r in t.restricciones:
        if r.tipo == "c" and re.search(rf"\b{re.escape(col)}\b", r.definicion):
            reglas.append(f"`{r.nombre}`")
        if r.tipo == "u" and col in r.columnas:
            reglas.append(f"`{r.nombre}` (única)")
    return reglas


def _tipo_logico(tipo: str) -> str:
    if tipo.startswith(("integer", "smallint", "bigint")):
        return "Número entero"
    if tipo.startswith("numeric"):
        return "Número decimal"
    if tipo.startswith(("varchar", "char")):
        return "Texto"
    if tipo == "date":
        return "Fecha"
    if tipo.startswith("timestamp"):
        return "Fecha y hora"
    if tipo == "boolean":
        return "Sí/No"
    return tipo


def generar_diccionario(tablas: list[Tabla]) -> str:
    out = ["# Diccionario de datos · Data warehouse (esquema `dw`)", "",
           "Generado desde la base con `python -m merma_etl exportar-modelo`; no editar a mano.", "",
           "## Diagrama", "", "```mermaid", "erDiagram"]
    for t in tablas:
        out.append(f"    {t.nombre} {{")
        for c in t.columnas:
            marcas = []
            if c.nombre in t.pk:
                marcas.append("PK")
            if any(c.nombre in fk.columnas for fk in t.fks):
                marcas.append("FK")
            tipo = re.sub(r"[^a-zA-Z0-9_]", "_", c.tipo.split("(")[0].split(" ")[0])
            out.append(f"        {tipo} {c.nombre}{' ' + ','.join(marcas) if marcas else ''}")
        out.append("    }")
    for t in tablas:
        for fk in t.fks:
            identificante = set(fk.columnas) <= set(t.pk)
            opcional = any(c.nulo for c in t.columnas if c.nombre in fk.columnas)
            card = "o|" if opcional else "||"
            linea = "--" if identificante else ".."
            out.append(f'    {fk.tabla_ref} {card}{linea}o{{ {t.nombre} : "{", ".join(fk.columnas)}"')
    out += ["```", "",
            "Línea continua: relación identificante (la llave foránea forma parte de la PK). "
            "Línea punteada: no identificante.", "", "## Entidades", "",
            "| Tabla física | Entidad lógica (erwin) | Tipo | Llave primaria | Descripción |",
            "|---|---|---|---|---|"]
    for t in tablas:
        tipo = "Dimensión" if t.nombre.startswith("dim_") else "Hechos"
        out.append(f"| `{t.nombre}` | {NOMBRES_LOGICOS.get(t.nombre, t.nombre)} | {tipo} | "
                   f"{', '.join(t.pk)} | {t.comentario or ''} |")

    out += ["", "## Relaciones", "",
            "| Restricción | Padre (1) | Hijo (N) | Columnas | Tipo | Cardinalidad |", "|---|---|---|---|---|---|"]
    for t in tablas:
        for fk in t.fks:
            identificante = set(fk.columnas) <= set(t.pk)
            opcional = any(c.nombre in fk.columnas and c.nulo for c in t.columnas)
            out.append(f"| `{fk.nombre}` | {fk.tabla_ref} | {t.nombre} | {', '.join(fk.columnas)} | "
                       f"{'Identificante' if identificante else 'No identificante'} | "
                       f"{'0..1' if opcional else '1'} a 0..N |")

    for t in tablas:
        out += ["", f"## `{t.nombre}` · {NOMBRES_LOGICOS.get(t.nombre, t.nombre)}", "", t.comentario or "", "",
                "| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |",
                "|---|---|---|---|---|---|---|---|"]
        for c in t.columnas:
            llaves = []
            if c.nombre in t.pk:
                llaves.append("PK")
            for fk in t.fks:
                if c.nombre in fk.columnas:
                    llaves.append(f"FK → {fk.tabla_ref}")
            tipo = c.tipo + (" (identidad)" if c.identidad else "")
            if c.defecto and not c.identidad:
                tipo += f" · por defecto {c.defecto}"
            out.append(f"| `{c.nombre}` | {_nombre_logico(c.nombre)} | {tipo} | {_tipo_logico(c.tipo)} | "
                       f"{'Sí' if c.nulo else 'No'} | {', '.join(llaves)} | {', '.join(_reglas_columna(t, c.nombre))} | "
                       f"{c.comentario or ''} |")
        checks = [r for r in t.restricciones if r.tipo == "c"]
        if checks:
            out += ["", "Reglas de validación:", ""]
            for r in checks:  # (sin barras invertidas dentro de f-strings: compatible con Python 3.11)
                definicion = limpiar_expresion(r.definicion).replace("|", "&#124;")
                out.append(f"- `{r.nombre}`: `{definicion}`")
    return "\n".join(out) + "\n"


def exportar(url: str, carpeta: Path) -> list[Path]:
    carpeta = Path(carpeta)
    carpeta.mkdir(parents=True, exist_ok=True)
    tablas = leer_modelo(url)
    if not tablas:
        raise SystemExit("El esquema dw está vacío: ejecute primero python -m merma_etl esquema")
    ddl = carpeta / "dw_erwin.sql"
    dic = carpeta / "diccionario_dw.md"
    ddl.write_text(generar_ddl(tablas), encoding="utf-8")
    dic.write_text(generar_diccionario(tablas), encoding="utf-8")
    return [ddl, dic]
