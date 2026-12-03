"""Tareas de administración desde la terminal.

    python -m app.cli crear-usuario --username oscar --nombre "Oscar Acevedo" --rol administrador
    python -m app.cli listar-usuarios
    python -m app.cli cambiar-clave --username oscar
    python -m app.cli asignar-areas --username repositor1 --areas lacteos,quesos
    python -m app.cli asignar-areas --username omnicanal --areas todas

Las contraseñas se piden por teclado (no quedan en el historial de la terminal).
Se guardan como hash bcrypt: no se pueden ver ni recuperar, solo reemplazar.
"""
from __future__ import annotations

import argparse
import getpass
import sys

import psycopg
from fastapi import HTTPException
from psycopg.rows import dict_row
from pydantic import ValidationError

from .config import config
from .esquemas import UsuarioNuevo
from .rutas.usuarios import crear_usuario, reemplazar_areas
from .seguridad import MAX_BYTES_CLAVE, hashear_clave


def _pedir_clave(dada: str | None) -> str | None:
    if dada:
        return dada
    clave = getpass.getpass("Contraseña (mínimo 8 caracteres; no se ve al escribir): ")
    if clave != getpass.getpass("Repita la contraseña: "):
        print("Las contraseñas no coinciden", file=sys.stderr)
        return None
    return clave


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="python -m app.cli")
    sub = parser.add_subparsers(dest="comando", required=True)
    c = sub.add_parser("crear-usuario", help="crea un usuario (p. ej. el primer administrador)")
    c.add_argument("--username", required=True)
    c.add_argument("--nombre", required=True)
    c.add_argument("--email")
    c.add_argument("--rol", choices=["operativo", "jefatura", "administrador"], default="operativo")
    c.add_argument("--clave", help="solo para scripts; si se omite se pide por teclado")
    sub.add_parser("listar-usuarios", help="muestra los usuarios, su rol y su último acceso")
    k = sub.add_parser("cambiar-clave", help="asigna una contraseña nueva (la anterior no se puede recuperar)")
    k.add_argument("--username", required=True)
    k.add_argument("--clave", help="solo para scripts; si se omite se pide por teclado")
    a = sub.add_parser("asignar-areas", help="reemplaza las áreas (categorías) de un usuario")
    a.add_argument("--username", required=True)
    a.add_argument("--areas", required=True,
                   help='códigos separados por coma (p. ej. lacteos,quesos), "todas" o "" para quitarlas')
    args = parser.parse_args(argv)

    if not config.database_url:
        print("Falta DATABASE_URL en el archivo .env", file=sys.stderr)
        return 1

    with psycopg.connect(config.database_url, row_factory=dict_row) as conn:
        if args.comando == "listar-usuarios":
            filas = conn.execute("""
                SELECT u.username, u.nombre, r.nombre AS rol, u.activo, u.ultimo_acceso,
                       (SELECT string_agg(c.codigo, ',' ORDER BY c.codigo)
                        FROM app.usuario_area ua JOIN app.categoria c USING (categoria_id)
                        WHERE ua.usuario_id = u.usuario_id) AS areas
                FROM app.usuario u JOIN app.rol r USING (rol_id) ORDER BY u.username""").fetchall()
            if not filas:
                print("No hay usuarios. Cree uno con: python -m app.cli crear-usuario ...")
            for f in filas:
                acceso = f["ultimo_acceso"].astimezone(config.zona_horaria).strftime("%d-%m-%Y %H:%M") \
                    if f["ultimo_acceso"] else "nunca"
                print(f"{f['username']:<15} {f['nombre']:<25} {f['rol']:<14} "
                      f"{'activo' if f['activo'] else 'inactivo':<9} último acceso: {acceso:<16} "
                      f"áreas: {f['areas'] or 'ninguna'}")
            return 0

        if args.comando == "asignar-areas":
            fila = conn.execute("SELECT usuario_id FROM app.usuario WHERE lower(username) = lower(%s)",
                                (args.username.strip(),)).fetchone()
            if fila is None:
                print(f"No existe el usuario {args.username}. Vea los usuarios con: python -m app.cli listar-usuarios",
                      file=sys.stderr)
                return 1
            if args.areas.strip().lower() == "todas":
                codigos = [r["codigo"] for r in conn.execute("SELECT codigo FROM app.categoria WHERE activo")]
            else:
                codigos = args.areas.split(",")
            try:
                u = reemplazar_areas(conn, fila["usuario_id"], codigos, asignada_por=None)
            except HTTPException as exc:
                print(exc.detail, file=sys.stderr)
                return 1
            nombres = ", ".join(a["nombre"] for a in u["areas"]) or "ninguna"
            print(f"Áreas de {u['username']}: {nombres}")
            return 0

        clave = _pedir_clave(args.clave)
        if clave is None:
            return 1

        if args.comando == "cambiar-clave":
            if len(clave) < 8 or len(clave.encode("utf-8")) > MAX_BYTES_CLAVE:
                print("La contraseña debe tener entre 8 y 72 caracteres", file=sys.stderr)
                return 1
            fila = conn.execute("UPDATE app.usuario SET password_hash = %s WHERE lower(username) = lower(%s) "
                                "RETURNING username", (hashear_clave(clave), args.username.strip())).fetchone()
            if fila is None:
                print(f"No existe el usuario {args.username}. Vea los usuarios con: python -m app.cli listar-usuarios",
                      file=sys.stderr)
                return 1
            print(f"Contraseña actualizada para {fila['username']}")
            return 0

        try:
            datos = UsuarioNuevo(username=args.username, nombre=args.nombre, email=args.email,
                                 rol=args.rol, clave=clave)
        except ValidationError as exc:
            print(f"Datos inválidos: {exc.errors()[0]['loc'][0]}: {exc.errors()[0]['msg']}", file=sys.stderr)
            return 1
        try:
            u = crear_usuario(conn, datos)
        except HTTPException as exc:
            print(exc.detail, file=sys.stderr)
            return 1
    print(f"Usuario creado: {u['username']} ({u['rol']})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
