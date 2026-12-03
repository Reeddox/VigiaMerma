import 'package:flutter/material.dart';

import '../estado/sesion.dart';
import '../pantallas/pantalla_areas_personal.dart';

/// Menú de la barra superior: nombre, rol y áreas del usuario (RF-37),
/// "Áreas del personal" para la jefatura y el administrador, y
/// "Cerrar sesión".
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
          case _Opcion.areasPersonal:
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PantallaAreasPersonal(sesion: sesion),
              ),
            );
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
        if (usuario != null)
          PopupMenuItem<_Opcion>(
            enabled: false,
            child: ListTile(
              key: const ValueKey('menu_areas'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.storefront_outlined),
              title: const Text('Mis áreas'),
              subtitle: Text(usuario.textoAreas()),
            ),
          ),
        const PopupMenuDivider(),
        if (usuario?.puedeGestionar ?? false)
          const PopupMenuItem(
            value: _Opcion.areasPersonal,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.groups_outlined),
              title: Text('Áreas del personal'),
            ),
          ),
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

enum _Opcion { areasPersonal, cerrarSesion }
