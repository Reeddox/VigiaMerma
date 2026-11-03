"""Tareas de administración desde la terminal.

    python -m app.cli crear-usuario --username admin --nombre "Oscar Acevedo" --rol administrador

La contraseña se pide por teclado (no queda en el historial de la terminal).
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
from .rutas.usuarios import crear_usuario


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="python -m app.cli")
    sub = parser.add_subparsers(dest="comando", required=True)
    c = sub.add_parser("crear-usuario", help="crea un usuario (p. ej. el primer administrador)")
    c.add_argument("--username", required=True)
    c.add_argument("--nombre", required=True)
    c.add_argument("--email")
    c.add_argument("--rol", choices=["operativo", "jefatura", "administrador"], default="operativo")
    c.add_argument("--clave", help="solo para scripts; si se omite se pide por teclado")
    args = parser.parse_args(argv)

    if not config.database_url:
        print("Falta DATABASE_URL en el archivo .env", file=sys.stderr)
        return 1
    clave = args.clave or getpass.getpass("Contraseña (mínimo 8 caracteres): ")
    if not args.clave and clave != getpass.getpass("Repita la contraseña: "):
        print("Las contraseñas no coinciden", file=sys.stderr)
        return 1
    try:
        datos = UsuarioNuevo(username=args.username, nombre=args.nombre, email=args.email, rol=args.rol, clave=clave)
    except ValidationError as exc:
        print(f"Datos inválidos: {exc.errors()[0]['loc'][0]}: {exc.errors()[0]['msg']}", file=sys.stderr)
        return 1
    with psycopg.connect(config.database_url, row_factory=dict_row) as conn:
        try:
            u = crear_usuario(conn, datos)
        except HTTPException as exc:
            print(exc.detail, file=sys.stderr)
            return 1
    print(f"Usuario creado: {u['username']} ({u['rol']})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
