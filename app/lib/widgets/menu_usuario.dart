import 'package:flutter/material.dart';

import '../estado/sesion.dart';

/// Menú de la barra superior con el nombre, el rol y "Cerrar sesión".
class MenuUsuario extends StatelessWidget {
  const MenuUsuario({super.key, required this.sesion});

  final Sesion sesion;

  @override
  Widget build(BuildContext context) {
    final usuario = sesion.usuario;
    return PopupMenuButton<_Opcion>(
      key: const ValueKey('menu_usuario'),
      tooltip: 'Menú de usuario',
      icon: const Icon(Icons.account_circle_outlined),
      onSelected: (opcion) {
        switch (opcion) {
          case _Opcion.cerrarSesion:
            sesion.cerrarSesion();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<_Opcion>(
          enabled: false,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_outline),
            title: Text(usuario?.nombre ?? ''),
            subtitle: Text(usuario?.rolLegible ?? ''),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: _Opcion.cerrarSesion,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout),
            title: Text('Cerrar sesión'),
          ),
        ),
      ],
    );
  }
}

enum _Opcion { cerrarSesion }
