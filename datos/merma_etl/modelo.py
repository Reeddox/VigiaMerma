"""Exporta el modelo de la base para erwin y para la documentación.

Lee el catálogo de PostgreSQL (no el código) en una transacción de solo lectura, por lo que
el resultado siempre coincide con la base y la exportación nunca escribe en ella:

  dw_erwin.sql          DDL limpio del data warehouse (solo CREATE TABLE, restricciones,
                        índices y comentarios) para "Reverse Engineer → From script file" en erwin.
  diccionario_dw.md     Diccionario de datos del DW: entidades, atributos, tipos, reglas y
                        relaciones, con un diagrama Mermaid que GitHub muestra como imagen.
  app_erwin.sql         Lo mismo para el esquema app (modelo relacional de la aplicación). Incluye
  diccionario_app.md    las dimensiones del DW a las que apunta app.alerta, solo con su llave,
                        para que erwin dibuje las relaciones entre esquemas.
  auxiliares_erwin.sql  Esquemas auxiliares (staging, simulacion y monitoreo), para mostrarlos
                        aparte del modelo operacional.

Uso:  python -m merma_etl exportar-modelo --salida ../docs/modelo-datos
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

import psycopg

ESQUEMA = "dw"
AUXILIARES = ("staging", "simulacion", "monitoreo")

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
    # app
    "rol": "Rol",
    "usuario": "Usuario",
    "usuario_area": "Área del Usuario",
    "categoria": "Categoría",
    "umbral_riesgo": "Umbral de Riesgo",
    "alerta": "Alerta",
    "registro_acceso": "Registro de Acceso",
    "etl_ejecucion": "Ejecución ETL",
    "etl_archivo": "Archivo Cargado",
    "etl_rechazo": "Registro Rechazado",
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
# Solo para el esquema app (no cambian los nombres del DW)
ATRIBUTOS_LOGICOS_APP = {
    "rol_id": "Rol", "usuario_id": "Usuario", "categoria_id": "Categoría", "alerta_id": "Alerta",
    "archivo_id": "Archivo", "rechazo_id": "Rechazo", "acceso_id": "Acceso",
    "username": "Nombre de Usuario", "email": "Correo Electrónico", "password_hash": "Hash de Contraseña",
    "creado_en": "Fecha de Creación", "ultimo_acceso": "Último Acceso", "actualizado_en": "Fecha de Actualización",
    "actualizado_por": "Actualizado Por", "hash_sha256": "Hash SHA-256", "procesado_en": "Fecha de Proceso",
    "indice_riesgo": "Índice de Riesgo", "unidades_riesgo": "Unidades en Riesgo",
    "creada_en": "Fecha de Creación", "actualizada_en": "Fecha de Actualización",
    "instruccion": "Instrucción", "accion": "Acción", "unidades_accion": "Unidades de la Acción",
    "comentario_atencion": "Comentario de la Atención", "enviada_por": "Enviada Por",
    "enviada_en": "Fecha de Envío", "atendida_en": "Fecha de Atención",
    "asignada_por": "Asignada Por", "asignada_en": "Fecha de Asignación",
    "exito": "Éxito", "ip": "Dirección IP", "agente": "Agente de Usuario",
}
ORDEN = {
    "dw": ["dim_tiempo", "dim_producto", "dim_motivo",
           "hechos_inventario", "hechos_ventas", "hechos_merma", "hechos_riesgo", "hechos_riesgo_lote"],
    "app": ["rol", "usuario", "usuario_area", "categoria", "umbral_riesgo", "alerta", "registro_acceso",
            "etl_ejecucion", "etl_archivo", "etl_rechazo"],
    "staging": ["calendario_retiro", "productos", "stock", "ventas", "merma"],
    "simulacion": ["parametro", "producto"],
    "monitoreo": ["verificacion_salud"],
}


@dataclass
class Columna:
    nombre: str
    tipo: str
    nulo: bool
    defecto: str | None
    identidad: bool
    comentario: str | None
    generada: bool = False        # columna calculada (GENERATED ALWAYS AS ... STORED): defecto es su expresión


@dataclass
class Restriccion:
    nombre: str
    tipo: str            # p, u, f, c
    columnas: list[str]
    definicion: str
    tabla_ref: str | None = None
    columnas_ref: list[str] = field(default_factory=list)
    esquema_ref: str | None = None


@dataclass
class Tabla:
    nombre: str
    comentario: str | None
    columnas: list[Columna]
    restricciones: list[Restriccion]
    indices: list[tuple[str, str]]   # (nombre, definición)
    esquema: str = ESQUEMA
    externa: bool = False            # entidad de otro esquema, incluida solo con su llave

    @property
    def pk(self) -> list[str]:
        return next((r.columnas for r in self.restricciones if r.tipo == "p"), [])

    @property
    def fks(self) -> list[Restriccion]:
        return [r for r in self.restricciones if r.tipo == "f"]

    @property
    def completo(self) -> str:
        return f"{self.esquema}.{self.nombre}"


def _leer(conn: psycopg.Connection, esquemas: list[str]) -> dict[tuple[str, str], Tabla]:
    tablas: dict[tuple[str, str], Tabla] = {}
    for esquema, nombre, comentario in conn.execute("""
            SELECT n.nspname, c.relname, obj_description(c.oid, 'pg_class')
            FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE n.nspname = ANY(%s) AND c.relkind = 'r'""", (esquemas,)):
        tablas[(esquema, nombre)] = Tabla(nombre, comentario, [], [], [], esquema)

    for esquema, tabla, col, tipo, nulo, defecto, identidad, generada, comentario in conn.execute("""
            SELECT n.nspname, c.relname, a.attname, format_type(a.atttypid, a.atttypmod), NOT a.attnotnull,
                   pg_get_expr(d.adbin, d.adrelid), a.attidentity <> '', a.attgenerated <> '',
                   col_description(c.oid, a.attnum)
            FROM pg_attribute a
            JOIN pg_class c ON c.oid = a.attrelid JOIN pg_namespace n ON n.oid = c.relnamespace
            LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
            WHERE n.nspname = ANY(%s) AND c.relkind = 'r' AND a.attnum > 0 AND NOT a.attisdropped
            ORDER BY n.nspname, c.relname, a.attnum""", (esquemas,)):
        tipo = tipo.replace("character varying(", "varchar(").replace("character(", "char(")
        if defecto:  # quita conversiones implícitas que erwin no necesita: 'UN'::bpchar -> 'UN'
            defecto = re.sub(r"::(bpchar|character varying|text)\b", "", defecto)
        tablas[(esquema, tabla)].columnas.append(
            Columna(col, tipo, nulo, defecto, identidad, comentario, generada))

    for esquema, tabla, nombre, tipo, cols, definicion, esquema_ref, ref, cols_ref in conn.execute("""
            SELECT n.nspname, t.relname, c.conname, c.contype,
                   ARRAY(SELECT a.attname FROM unnest(c.conkey) WITH ORDINALITY k(n, o)
                         JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = k.n ORDER BY k.o),
                   pg_get_constraintdef(c.oid), nr.nspname, r.relname,
                   ARRAY(SELECT a.attname FROM unnest(c.confkey) WITH ORDINALITY k(n, o)
                         JOIN pg_attribute a ON a.attrelid = c.confrelid AND a.attnum = k.n ORDER BY k.o)
            FROM pg_constraint c
            JOIN pg_class t ON t.oid = c.conrelid JOIN pg_namespace n ON n.oid = t.relnamespace
            LEFT JOIN pg_class r ON r.oid = c.confrelid
            LEFT JOIN pg_namespace nr ON nr.oid = r.relnamespace
            WHERE n.nspname = ANY(%s) AND c.contype IN ('p', 'u', 'f', 'c')
            ORDER BY n.nspname, t.relname, c.contype DESC, c.conname""", (esquemas,)):
        tablas[(esquema, tabla)].restricciones.append(
            Restriccion(nombre, tipo, list(cols), definicion, ref, list(cols_ref), esquema_ref))

    # Índices propios: todos los que no respaldan una PK o una UNIQUE (esas ya están como restricción)
    for esquema, tabla, nombre, definicion in conn.execute("""
            SELECT n.nspname, t.relname, i.relname, pg_get_indexdef(x.indexrelid)
            FROM pg_index x
            JOIN pg_class i ON i.oid = x.indexrelid
            JOIN pg_class t ON t.oid = x.indrelid JOIN pg_namespace n ON n.oid = t.relnamespace
            WHERE n.nspname = ANY(%s)
              AND NOT EXISTS (SELECT 1 FROM pg_constraint c
                              WHERE c.conindid = x.indexrelid AND c.conrelid = x.indrelid
                                AND c.contype IN ('p', 'u', 'x'))
            ORDER BY t.relname, i.relname""", (esquemas,)):
        tablas[(esquema, tabla)].indices.append((nombre, definicion))
    return tablas


def _ordenar(tablas: list[Tabla], esquemas: list[str]) -> list[Tabla]:
    def clave(t: Tabla):
        orden = ORDEN.get(t.esquema, [])
        return (not t.externa, esquemas.index(t.esquema) if t.esquema in esquemas else -1,
                orden.index(t.nombre) if t.nombre in orden else len(orden), t.nombre)
    return sorted(tablas, key=clave)


def leer_modelo(url: str, esquemas: tuple[str, ...] | list[str] = (ESQUEMA,)) -> list[Tabla]:
    """Lee las tablas de los esquemas pedidos. Si una llave foránea apunta a otro esquema, la tabla
    referenciada se agrega como externa, solo con su llave primaria (para dibujar la relación)."""
    esquemas = list(esquemas)
    with psycopg.connect(url) as conn:
        conn.read_only = True          # BEGIN READ ONLY: la exportación nunca escribe en la base
        tablas = _leer(conn, esquemas)
        externas = {(r.esquema_ref, r.tabla_ref) for t in tablas.values() for r in t.fks
                    if r.esquema_ref not in esquemas}
        if externas:
            otras = _leer(conn, sorted({e for e, _ in externas}))
            for clave in externas:
                t = otras[clave]
                t.externa = True
                t.columnas = [c for c in t.columnas if c.nombre in t.pk]
                t.restricciones = [r for r in t.restricciones if r.tipo == "p"]
                t.indices = []
                tablas[clave] = t
    return _ordenar(list(tablas.values()), esquemas)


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


SERIALES = {"smallint": "smallserial", "integer": "serial", "bigint": "bigserial"}

ENCABEZADO_DW = [
    "-- Modelo físico del data warehouse VigiaMerma (esquema dw) · PostgreSQL",
    "-- Generado desde la base con: python -m merma_etl exportar-modelo",
    "-- Para erwin: Actions → Reverse Engineer → From script file.",
    "-- Las llaves sustitutas son columnas de identidad en la base (autoincrementales).",
]
ENCABEZADO_APP = [
    "-- Modelo físico de la aplicación VigiaMerma (esquema app, tercera forma normal) · PostgreSQL",
    "-- Generado desde la base con: python -m merma_etl exportar-modelo",
    "-- Para erwin: Actions → Reverse Engineer → From script file.",
    "-- Las llaves sustitutas son serial (autoincrementales).",
    "-- dw.dim_tiempo y dw.dim_producto se incluyen solo con su llave primaria: son las dimensiones",
    "-- del DW a las que apunta app.alerta (relaciones entre esquemas). Su definición completa está",
    "-- en dw_erwin.sql.",
]
ENCABEZADO_AUXILIARES = [
    "-- Componentes auxiliares de VigiaMerma (esquemas staging, simulacion y monitoreo) · PostgreSQL",
    "-- Generado desde la base con: python -m merma_etl exportar-modelo",
    "-- Para erwin: Actions → Reverse Engineer → From script file.",
    "-- No forman parte del modelo operacional (dw y app) y no tienen llaves foráneas hacia él:",
    "--   staging     copia fiel de los archivos de la sucursal (todo texto), antes de validarlos;",
    "--   simulacion  parámetros de la base mixta simulada (se elimina cuando haya datos reales);",
    "--   monitoreo   verificaciones de disponibilidad de la API (RNF-07).",
    "-- monitoreo.verificacion_salud.verificacion_id es una columna de identidad (autoincremental).",
]


def _linea_columna(c: Columna) -> str:
    tipo = c.tipo
    if c.defecto and "nextval" in c.defecto and tipo in SERIALES:
        tipo = SERIALES[tipo]
    if c.generada:
        return f"    {c.nombre:<24} {tipo:<26} GENERATED ALWAYS AS ({limpiar_expresion(c.defecto or '')}) STORED"
    nulo = "NULL" if c.nulo else "NOT NULL"
    if c.defecto and not c.identidad and "nextval" not in c.defecto:
        return f"    {c.nombre:<24} {tipo:<26} DEFAULT {c.defecto} {nulo}"
    return f"    {c.nombre:<24} {tipo:<26} {nulo}"


def generar_ddl(tablas: list[Tabla], encabezado: list[str] | None = None,
                comentarios_esquema: dict[str, str] | None = None) -> str:
    """DDL en el estilo que erwin genera para PostgreSQL: tablas con su PK, luego
    ALTER TABLE para únicas, checks y foráneas, índices y comentarios."""
    out = list(encabezado or ENCABEZADO_DW) + [""]
    esquemas = list(dict.fromkeys(t.esquema for t in tablas))
    out += [f"CREATE SCHEMA {e};" for e in esquemas] + [""]
    for t in tablas:
        if t.externa:
            out.append(f"-- Entidad del esquema {t.esquema}, solo con su llave (ver {t.esquema}_erwin.sql)")
        lineas = [_linea_columna(c) for c in t.columnas]
        pk = next((r for r in t.restricciones if r.tipo == "p"), None)
        if pk:
            lineas.append(f"    CONSTRAINT {pk.nombre} PRIMARY KEY ({', '.join(pk.columnas)})")
        out.append(f"CREATE TABLE {t.completo} (\n" + ",\n".join(lineas) + "\n);\n")

    for tipo, titulo in (("u", "Llaves únicas (llaves de negocio)"), ("c", "Reglas de validación (CHECK)"),
                         ("f", "Relaciones (llaves foráneas)")):
        filas = [f"ALTER TABLE {t.completo} ADD CONSTRAINT {r.nombre} {limpiar_expresion(r.definicion)};"
                 for t in tablas for r in t.restricciones if r.tipo == tipo]
        if not filas and tipo == "f" and len(esquemas) > 1:
            filas = ["-- Ninguna: estas tablas no se relacionan con otras por llave foránea."]
        if filas or tipo != "u" or len(esquemas) == 1:   # el DDL del DW conserva siempre las tres secciones
            out += [f"-- {titulo}"] + filas + [""]

    out.append("-- Índices")
    for t in tablas:
        out.extend(f"{limpiar_expresion(definicion.replace(' USING btree', ''))};" for _, definicion in t.indices)
    out.append("")

    out.append("-- Definiciones (erwin las importa como comentarios de tablas y columnas)")
    for e, texto in (comentarios_esquema or {}).items():
        out.append(f"COMMENT ON SCHEMA {e} IS {_sql_texto(texto)};")
    for t in tablas:
        if t.externa:
            continue
        if t.comentario:
            out.append(f"COMMENT ON TABLE {t.completo} IS {_sql_texto(t.comentario)};")
        for c in t.columnas:
            if c.comentario:
                out.append(f"COMMENT ON COLUMN {t.completo}.{c.nombre} IS {_sql_texto(c.comentario)};")
    return "\n".join(out) + "\n"


# ---------------------------------------------------------------- diccionario de datos

def _nombre_logico(columna: str, esquema: str = ESQUEMA) -> str:
    if esquema == "app" and columna in ATRIBUTOS_LOGICOS_APP:
        return ATRIBUTOS_LOGICOS_APP[columna]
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
    if tipo.startswith(("varchar", "char", "text")):
        return "Texto"
    if tipo == "date":
        return "Fecha"
    if tipo.startswith("timestamp"):
        return "Fecha y hora"
    if tipo == "boolean":
        return "Sí/No"
    if tipo == "jsonb":
        return "Documento JSON"
    return tipo


def _a_lo_sumo_uno(t: Tabla, fk: Restriccion) -> bool:
    """La llave foránea es también PK o única: cada padre tiene a lo sumo un hijo (1 a 0..1)."""
    return any(r.tipo in ("p", "u") and set(r.columnas) == set(fk.columnas) for r in t.restricciones)


def _etiqueta(t: Tabla, principal: str, mermaid: bool = False) -> str:
    if t.esquema == principal:
        return t.nombre
    return f"{t.esquema}_{t.nombre}" if mermaid else t.completo


def _padre(tablas: list[Tabla], fk: Restriccion) -> Tabla | None:
    return next((p for p in tablas if p.nombre == fk.tabla_ref and p.esquema == fk.esquema_ref), None)


def _tipo_entidad(t: Tabla) -> str:
    if t.externa:
        return f"Referencia ({t.esquema})"
    if t.esquema == "dw":
        return "Dimensión" if t.nombre.startswith("dim_") else "Hechos"
    return "Tabla"


def generar_diccionario(tablas: list[Tabla], principal: str = ESQUEMA, titulo: str | None = None,
                        introduccion: list[str] | None = None) -> str:
    titulo = titulo or "Diccionario de datos · Data warehouse (esquema `dw`)"
    out = [f"# {titulo}", "",
           "Generado desde la base con `python -m merma_etl exportar-modelo`; no editar a mano.", ""]
    if introduccion:
        out += introduccion + [""]
    out += ["## Diagrama", "", "```mermaid", "erDiagram"]
    for t in tablas:
        out.append(f"    {_etiqueta(t, principal, True)} {{")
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
            padre = _padre(tablas, fk)
            identificante = set(fk.columnas) <= set(t.pk)
            opcional = any(c.nulo for c in t.columnas if c.nombre in fk.columnas)
            card = "o|" if opcional else "||"
            linea = "--" if identificante else ".."
            hijo = "o|" if _a_lo_sumo_uno(t, fk) else "o{"
            nombre_padre = _etiqueta(padre, principal, True) if padre else fk.tabla_ref
            out.append(f'    {nombre_padre} {card}{linea}{hijo} {_etiqueta(t, principal, True)} : '
                       f'"{", ".join(fk.columnas)}"')
    out += ["```", "",
            "Línea continua: relación identificante (la llave foránea forma parte de la PK). "
            "Línea punteada: no identificante.", "", "## Entidades", "",
            "| Tabla física | Entidad lógica (erwin) | Tipo | Llave primaria | Descripción |",
            "|---|---|---|---|---|"]
    for t in tablas:
        descripcion = t.comentario or ""
        if t.externa:
            descripcion = f"Definida en `{t.esquema}_erwin.sql`; aquí solo su llave, para las relaciones entre esquemas."
        out.append(f"| `{_etiqueta(t, principal)}` | {NOMBRES_LOGICOS.get(t.nombre, t.nombre)} | {_tipo_entidad(t)} | "
                   f"{', '.join(t.pk)} | {descripcion} |")

    out += ["", "## Relaciones", "",
            "| Restricción | Padre (1) | Hijo (N) | Columnas | Tipo | Cardinalidad |", "|---|---|---|---|---|---|"]
    for t in tablas:
        for fk in t.fks:
            padre = _padre(tablas, fk)
            identificante = set(fk.columnas) <= set(t.pk)
            opcional = any(c.nombre in fk.columnas and c.nulo for c in t.columnas)
            hijos = "0..1" if _a_lo_sumo_uno(t, fk) else "0..N"
            nombre_padre = _etiqueta(padre, principal) if padre else fk.tabla_ref
            out.append(f"| `{fk.nombre}` | {nombre_padre} | {_etiqueta(t, principal)} | {', '.join(fk.columnas)} | "
                       f"{'Identificante' if identificante else 'No identificante'} | "
                       f"{'0..1' if opcional else '1'} a {hijos} |")

    for t in tablas:
        if t.externa:
            continue
        out += ["", f"## `{_etiqueta(t, principal)}` · {NOMBRES_LOGICOS.get(t.nombre, t.nombre)}", "",
                t.comentario or "", "",
                "| Columna | Atributo lógico | Tipo físico | Tipo lógico | Nulo | Llave | Reglas | Descripción |",
                "|---|---|---|---|---|---|---|---|"]
        for c in t.columnas:
            llaves = []
            if c.nombre in t.pk:
                llaves.append("PK")
            for fk in t.fks:
                if c.nombre in fk.columnas:
                    padre = _padre(tablas, fk)
                    llaves.append(f"FK → {_etiqueta(padre, principal) if padre else fk.tabla_ref}")
            tipo = c.tipo + (" (identidad)" if c.identidad else "")
            if c.defecto and "nextval" in c.defecto and c.tipo in SERIALES:
                tipo = f"{c.tipo} ({SERIALES[c.tipo]})"
            elif c.generada:
                tipo += f" · calculada: {limpiar_expresion(c.defecto or '')}"
            elif c.defecto and not c.identidad:
                tipo += f" · por defecto {c.defecto}"
            out.append(f"| `{c.nombre}` | {_nombre_logico(c.nombre, t.esquema)} | {tipo} | {_tipo_logico(c.tipo)} | "
                       f"{'Sí' if c.nulo else 'No'} | {', '.join(llaves)} | {', '.join(_reglas_columna(t, c.nombre))} | "
                       f"{c.comentario or ''} |")
        checks = [r for r in t.restricciones if r.tipo == "c"]
        if checks:
            out += ["", "Reglas de validación:", ""]
            for r in checks:  # (sin barras invertidas dentro de f-strings: compatible con Python 3.11)
                definicion = limpiar_expresion(r.definicion).replace("|", "&#124;")
                out.append(f"- `{r.nombre}`: `{definicion}`")
        if t.indices:
            out += ["", "Índices:", ""]
            for nombre, definicion in t.indices:
                detalle = re.sub(r"^CREATE (UNIQUE )?INDEX \S+ ON \S+ (USING btree )?", "", definicion)
                unico = " (único)" if definicion.startswith("CREATE UNIQUE") else ""
                out.append(f"- `{nombre}`{unico}: `{limpiar_expresion(detalle)}`")
    return "\n".join(out) + "\n"


# ---------------------------------------------------------------- DDL genérico (erwin 7.3, ODBC/Generic)
# erwin 7.3 (2008) no tiene PostgreSQL como destino. Esta variante usa solo SQL estándar: tipos
# estándar con sus largos y precisiones exactos, PK, UNIQUE, FK y CHECK simples con ALTER TABLE,
# sin CREATE SCHEMA, COMMENT ON, valores por defecto, índices ni columnas generadas.

TEXTO_GENERICO = "varchar(4000)"
EQUIVALENCIAS_GENERICAS = {
    "timestamp with time zone": "timestamp",
    "text": TEXTO_GENERICO,
    "jsonb": TEXTO_GENERICO,
}
_TIPO_ESTANDAR = re.compile(r"^(varchar\(\d+\)|char\(\d+\)|integer|smallint|bigint|numeric\(\d+,\d+\)"
                            r"|date|timestamp|boolean)$")


def tipo_generico(tipo: str) -> str:
    """Tipo estándar equivalente al de PostgreSQL. Falla con un tipo sin equivalencia definida,
    para que un tipo nuevo en la base no pase sin revisar."""
    generico = EQUIVALENCIAS_GENERICAS.get(tipo, tipo)
    if not _TIPO_ESTANDAR.match(generico):
        raise ValueError(f"Tipo sin equivalencia estándar para erwin 7.3: {tipo}")
    return generico


def check_simple(definicion: str) -> str | None:
    """Expresión del CHECK en SQL estándar simple (comparaciones, BETWEEN, IN, IS [NOT] NULL,
    AND, OR y aritmética), o None si usa algo que erwin 7.3 no interpreta: expresiones regulares,
    CASE, IS DISTINCT FROM, funciones o una igualdad entre condiciones, como (a IS NULL) = (b IS NULL)."""
    expr = limpiar_expresion(definicion)
    if expr.startswith("CHECK"):
        expr = expr[len("CHECK"):].strip()
    if re.search(r"~|::|\bCASE\b|\bDISTINCT\b|\bANY\b|\bARRAY\b", expr, re.IGNORECASE):
        return None
    funciones = {m.lower() for m in re.findall(r"\b([A-Za-z_]\w*)\s*\(", expr)} - {"in", "and", "or", "not"}
    if funciones:
        return None
    if re.search(r"\)\s*(=|<>)\s*\(|=\s*\(\w+ IN \(", expr):   # igualdad entre condiciones
        return None
    return re.sub(r"(?<!IN )(?<!\w)\(([A-Za-z_]\w*)\)", r"\1", expr)   # (origen) IN (...) -> origen IN (...)


ENCABEZADO_GENERICO = [
    "-- Variante en SQL estándar para CA ERwin 7.3, destino ODBC/Generic (no tiene PostgreSQL).",
    "-- Generado desde la base con: python -m merma_etl exportar-modelo",
    "-- La base real es PostgreSQL: el DDL completo está en {original}.",
    "-- Diferencias con él: tipos estándar (ver la tabla de equivalencias en docs/modelo-datos/README.md),",
    "-- sin valores por defecto, índices, comentarios ni columnas calculadas, y solo los CHECK simples.",
    "-- Las restricciones van dentro de cada CREATE TABLE, sin nombre y sin ON DELETE (el parser de",
    "-- erwin 7.3 no acepta ALTER TABLE ... ADD CONSTRAINT). Sus nombres originales, las reglas",
    "-- ON DELETE y los CHECK que quedaron fuera están en docs/modelo-datos/README.md.",
    "-- Las tablas van en orden: cada tabla referenciada se crea antes de la que la referencia.",
]


def ordenar_por_dependencias(tablas: list[Tabla]) -> list[Tabla]:
    """Orden topológico estable: cada tabla va después de las que referencia por llave foránea."""
    pendientes = list(tablas)
    claves = {(t.esquema, t.nombre) for t in tablas}
    hechas: set[tuple[str, str]] = set()
    orden: list[Tabla] = []
    while pendientes:
        for t in pendientes:
            refs = {(r.esquema_ref, r.tabla_ref) for r in t.fks} & claves - {(t.esquema, t.nombre)}
            if refs <= hechas:
                orden.append(t)
                hechas.add((t.esquema, t.nombre))
                pendientes.remove(t)
                break
        else:
            raise ValueError("Llaves foráneas circulares: " + ", ".join(t.completo for t in pendientes))
    return orden


def generar_ddl_generico(tablas: list[Tabla], original: str, con_esquema: bool = True
                         ) -> tuple[str, list[tuple[str, Restriccion]]]:
    """DDL en SQL estándar para erwin 7.3: un CREATE TABLE por tabla, con la PK, las únicas, los
    CHECK simples y las llaves foráneas como restricciones de tabla sin nombre y sin ON DELETE.
    Devuelve el texto y los CHECK que quedaron fuera, como (tabla, restricción). Sin esquema,
    los nombres de tabla deben ser únicos entre esquemas."""
    def nombre(esquema: str, tabla: str) -> str:
        return f"{esquema}.{tabla}" if con_esquema else tabla

    if not con_esquema:
        nombres = [t.nombre for t in tablas]
        repetidos = {n for n in nombres if nombres.count(n) > 1}
        if repetidos:
            raise ValueError(f"Tablas con el mismo nombre en distintos esquemas: {sorted(repetidos)}")

    out = [linea.format(original=original) for linea in ENCABEZADO_GENERICO]
    out.append("-- Nombres " + ("con el esquema como prefijo (dw.dim_producto)." if con_esquema else
                                "sin el esquema como prefijo, por si erwin 7.3 no acepta el punto."))
    out.append("")
    fuera: list[tuple[str, Restriccion]] = []
    for t in ordenar_por_dependencias(tablas):
        if t.externa:
            out.append(f"-- Entidad del esquema {t.esquema}, solo con su llave (ver {t.esquema}_generico.sql)")
        elif t.comentario:
            out.append(f"-- {t.comentario}")
        lineas = [f"    {c.nombre:<24} {tipo_generico(c.tipo):<16} {'NULL' if c.nulo else 'NOT NULL'}"
                  for c in t.columnas]
        for r in t.restricciones:
            if r.tipo == "p":
                lineas.append(f"    PRIMARY KEY ({', '.join(r.columnas)})")
        for r in t.restricciones:
            if r.tipo == "u":
                lineas.append(f"    UNIQUE ({', '.join(r.columnas)})")
        for r in t.restricciones:
            if r.tipo == "c":
                expr = check_simple(r.definicion)
                if expr is None:
                    fuera.append((t.completo, r))
                else:
                    lineas.append(f"    CHECK {expr}")
        for r in t.fks:
            lineas.append(f"    FOREIGN KEY ({', '.join(r.columnas)}) REFERENCES "
                          f"{nombre(r.esquema_ref, r.tabla_ref)} ({', '.join(r.columnas_ref)})")
        out.append(f"CREATE TABLE {nombre(t.esquema, t.nombre)} (\n" + ",\n".join(lineas) + "\n);\n")
    return "\n".join(out), fuera


def accion_al_borrar(r: Restriccion) -> str:
    accion = re.search(r"ON DELETE (CASCADE|SET NULL|RESTRICT|SET DEFAULT)", r.definicion)
    return accion.group(1) if accion else "NO ACTION"


def restricciones_markdown(tablas: list[Tabla]) -> list[str]:
    """Nombres originales de las restricciones de cada tabla, en el orden en que aparecen en el
    DDL genérico, y la regla ON DELETE de cada llave foránea (para el README y el informe)."""
    out = ["| Tabla | PK | Únicas | CHECK (en el DDL genérico) | Llaves foráneas → padre (ON DELETE) |",
           "|---|---|---|---|---|"]
    for t in ordenar_por_dependencias(tablas):
        if t.externa:
            continue
        pk = ", ".join(f"`{r.nombre}`" for r in t.restricciones if r.tipo == "p")
        unicas = ", ".join(f"`{r.nombre}` ({', '.join(r.columnas)})" for r in t.restricciones if r.tipo == "u")
        checks = ", ".join(f"`{r.nombre}`" for r in t.restricciones
                           if r.tipo == "c" and check_simple(r.definicion) is not None)
        fks = "<br>".join(f"`{r.nombre}` ({', '.join(r.columnas)}) → {r.esquema_ref}.{r.tabla_ref} "
                          f"({accion_al_borrar(r)})" for r in t.fks)
        out.append(f"| `{t.completo}` | {pk or '—'} | {unicas or '—'} | {checks or '—'} | {fks or '—'} |")
    return out


def a_ascii(texto: str) -> str:
    """Quita tildes y símbolos: erwin 7.3 lee los scripts como texto ANSI, no UTF-8."""
    import unicodedata
    for simbolo, reemplazo in (("→", "->"), ("≤", "<="), ("≥", ">="), ("·", "-"), ("…", "...")):
        texto = texto.replace(simbolo, reemplazo)
    texto = unicodedata.normalize("NFKD", texto).encode("ascii", "ignore").decode("ascii")
    return texto


def checks_fuera_markdown(fuera: list[tuple[str, Restriccion]]) -> list[str]:
    """Lista en Markdown de los CHECK que no van en el DDL genérico (para el README)."""
    return [f"- `{tabla}` · `{r.nombre}`: `{limpiar_expresion(r.definicion).replace('|', '&#124;')}`"
            for tabla, r in fuera]


INTRODUCCION_APP = [
    "Modelo relacional de la aplicación, en tercera forma normal: usuarios, roles y áreas, categorías y "
    "umbrales del índice, alertas, registro de accesos y bitácora del ETL.",
    "",
    "`app.alerta` apunta a dos dimensiones del DW (`dw.dim_producto` y `dw.dim_tiempo`): son las únicas "
    "relaciones entre esquemas, y van de `app` hacia `dw`, nunca al revés (el DW es autocontenido). "
    "Esas dos dimensiones aparecen aquí solo con su llave; su detalle está en `diccionario_dw.md`.",
]


def _comentarios_esquema(url: str, esquemas: list[str]) -> dict[str, str]:
    with psycopg.connect(url) as conn:
        conn.read_only = True
        filas = conn.execute("SELECT nspname, obj_description(oid, 'pg_namespace') FROM pg_namespace "
                             "WHERE nspname = ANY(%s)", (esquemas,)).fetchall()
    comentarios = dict(filas)
    return {e: comentarios[e] for e in esquemas if comentarios.get(e)}


def exportar(url: str, carpeta: Path) -> list[Path]:
    carpeta = Path(carpeta)
    carpeta.mkdir(parents=True, exist_ok=True)
    dw = leer_modelo(url, [ESQUEMA])
    if not dw:
        raise SystemExit("El esquema dw está vacío: ejecute primero python -m merma_etl esquema")
    app = leer_modelo(url, ["app"])
    auxiliares = leer_modelo(url, list(AUXILIARES))

    archivos = {
        "dw_erwin.sql": generar_ddl(dw),
        "diccionario_dw.md": generar_diccionario(dw),
        "app_erwin.sql": generar_ddl(app, ENCABEZADO_APP, _comentarios_esquema(url, ["app"])),
        "diccionario_app.md": generar_diccionario(
            app, "app", "Diccionario de datos · Aplicación (esquema `app`)", INTRODUCCION_APP),
        "auxiliares_erwin.sql": generar_ddl(auxiliares, ENCABEZADO_AUXILIARES,
                                            _comentarios_esquema(url, list(AUXILIARES))),
    }
    # Variante para erwin 7.3 (ODBC/Generic), con y sin el esquema como prefijo
    for base, tablas in (("dw", dw), ("app", app), ("auxiliares", auxiliares)):
        for con_esquema, sufijo in ((True, ""), (False, "_sin_esquema")):
            texto, _ = generar_ddl_generico(tablas, f"docs/modelo-datos/{base}_erwin.sql", con_esquema)
            archivos[f"erwin73/{base}_generico{sufijo}.sql"] = a_ascii(texto)
    (carpeta / "erwin73").mkdir(exist_ok=True)

    rutas = []
    for nombre, texto in archivos.items():
        ruta = carpeta / nombre
        ruta.write_text(texto, encoding="utf-8")
        rutas.append(ruta)
    return rutas
