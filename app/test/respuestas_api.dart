// Respuestas de ejemplo de la API, copiadas del contrato de
// ESPECIFICACION.md. Las usan las pruebas de modelos y del cliente.

import 'dart:convert';

import 'package:http/http.dart' as http;

/// Crea una respuesta como la de la API real: JSON en UTF-8 y sin `charset`
/// en el Content-Type.
http.Response respuestaJson(Object? cuerpo, [int codigo = 200]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(cuerpo)),
      codigo,
      headers: {'content-type': 'application/json'},
    );

const Map<String, dynamic> jsonLogin = {
  'access_token': 'eyJ.prueba',
  'token_type': 'bearer',
  'expira_en': 28800,
  'usuario': {
    'usuario_id': 1,
    'username': 'oscar',
    'nombre': 'Oscar Acevedo',
    'email': null,
    'rol': 'administrador',
    'activo': true,
    'areas': [],
  },
};

// ---------------------------------------------------------------- áreas (RF-37)

const Map<String, dynamic> jsonAreaCarnes = {
  'codigo': 'carnes',
  'nombre': 'Carnes',
};
const Map<String, dynamic> jsonAreaFrutas = {
  'codigo': 'frutas_verduras',
  'nombre': 'Frutas y verduras',
};
const Map<String, dynamic> jsonAreaLacteos = {
  'codigo': 'lacteos',
  'nombre': 'Lácteos',
};

/// `GET /areas` (en la tienda real son 9; aquí bastan 3).
const List<Map<String, dynamic>> jsonAreas = [
  jsonAreaCarnes,
  jsonAreaFrutas,
  jsonAreaLacteos,
];

const Map<String, dynamic> jsonUsuarioJefa = {
  'usuario_id': 2,
  'username': 'jefa',
  'nombre': 'Jefa de Departamento',
  'email': null,
  'rol': 'jefatura',
  'activo': true,
  'areas': [],
};

/// Operativo del área Carnes.
const Map<String, dynamic> jsonUsuarioCarnes = {
  'usuario_id': 5,
  'username': 'carnes',
  'nombre': 'Ana Carnes',
  'email': null,
  'rol': 'operativo',
  'activo': true,
  'areas': [jsonAreaCarnes],
};

/// Operativo al que todavía no le asignan áreas.
const Map<String, dynamic> jsonUsuarioSinAreas = {
  'usuario_id': 6,
  'username': 'nuevo',
  'nombre': 'Repositor Nuevo',
  'email': null,
  'rol': 'operativo',
  'activo': true,
  'areas': [],
};

/// `GET /usuarios`.
const List<Map<String, dynamic>> jsonUsuarios = [
  jsonUsuarioCarnes,
  jsonUsuarioJefa,
  jsonUsuarioSinAreas,
];

const Map<String, dynamic> jsonRiesgo = {
  'fecha_calculo': '2026-11-12',
  'actualizado_en': '2026-11-12T02:05:10.123456-03:00',
  'total': 3,
  'resumen': {'alto': 1, 'medio': 1, 'bajo': 1},
  'productos': [
    {
      'sku': '20080004',
      'descripcion': 'Lechuga costina',
      'categoria': 'Frutas y verduras',
      'unidad_medida': 'UN',
      'stock': 22.0,
      'lotes': 1,
      'fecha_vencimiento': '2026-11-13',
      'dhr': 0,
      'ur': 22.0,
      'ir': 1.0,
      'nivel': 'alto',
    },
    {
      'sku': '20999999',
      'descripcion': 'Yogur control (caso de prueba)',
      'categoria': 'Lácteos',
      'unidad_medida': 'UN',
      'stock': 120,
      'lotes': 1,
      'fecha_vencimiento': '2026-11-15',
      'dhr': 2,
      'ur': 45,
      'ir': 0.375,
      'nivel': 'medio',
    },
    {
      'sku': '20500001',
      'descripcion': 'Plátano',
      'categoria': 'Frutas y verduras',
      'unidad_medida': 'KG',
      'stock': 0.0,
      'lotes': 0,
      'fecha_vencimiento': null,
      'dhr': null,
      'ur': 0.0,
      'ir': 0.0,
      'nivel': 'bajo',
    },
  ],
};

const Map<String, dynamic> jsonDetalleFefo = {
  'sku': '20999998',
  'descripcion': 'Yogur control FEFO (caso de prueba)',
  'categoria': 'Lácteos',
  'marca': 'Control',
  'unidad_medida': 'UN',
  'costo_unitario': 300,
  'fecha_calculo': '2026-11-12',
  'stock': 90,
  'fecha_vencimiento': '2026-11-16',
  'dias_hasta_vencimiento': 4,
  'dias_anticipacion': 3,
  'fecha_retiro': '2026-11-13',
  'dhr': 1,
  'vpd': 20,
  'dias_vpd': 7,
  'dc': 4.5,
  'ur': 10,
  'ir': 0.1111,
  'nivel': 'bajo',
  'umbral_medio': 0.25,
  'umbral_alto': 0.5,
  'merma_30_dias': 0,
  'merma_30_dias_costo': 0,
  'lotes': [
    {
      'lote': 'LC-A',
      'fecha_vencimiento': '2026-11-16',
      'fecha_retiro': '2026-11-13',
      'dhr': 1,
      'stock': 30,
      'unidades_vendibles': 20,
      'ur': 10,
    },
    {
      'lote': 'LC-B',
      'fecha_vencimiento': '2026-11-19',
      'fecha_retiro': '2026-11-16',
      'dhr': 4,
      'stock': 60,
      'unidades_vendibles': 60,
      'ur': 0,
    },
  ],
};

/// Caso de control con un solo lote: UR 45, IR 0,375 y nivel medio.
const Map<String, dynamic> jsonDetalleControl = {
  'sku': '20999999',
  'descripcion': 'Yogur control (caso de prueba)',
  'categoria': 'Lácteos',
  'marca': 'Control',
  'unidad_medida': 'UN',
  'costo_unitario': 250,
  'fecha_calculo': '2026-11-12',
  'stock': 120,
  'fecha_vencimiento': '2026-11-17',
  'dias_hasta_vencimiento': 5,
  'dias_anticipacion': 3,
  'fecha_retiro': '2026-11-14',
  'dhr': 2,
  'vpd': 37.5,
  'dias_vpd': 7,
  'dc': 3.2,
  'ur': 45,
  'ir': 0.375,
  'nivel': 'medio',
  'umbral_medio': 0.25,
  'umbral_alto': 0.5,
  'merma_30_dias': 12,
  'merma_30_dias_costo': 3000,
  'lotes': [
    {
      'lote': 'LC-1',
      'fecha_vencimiento': '2026-11-17',
      'fecha_retiro': '2026-11-14',
      'dhr': 2,
      'stock': 120,
      'unidades_vendibles': 75,
      'ur': 45,
    },
  ],
};

/// Producto sin cálculo: todos los indicadores en `null` y sin lotes.
const Map<String, dynamic> jsonDetalleSinCalculo = {
  'sku': '20000001',
  'descripcion': 'Producto nuevo',
  'categoria': 'Lácteos',
  'marca': null,
  'unidad_medida': 'KG',
  'costo_unitario': null,
  'fecha_calculo': null,
  'stock': null,
  'fecha_vencimiento': null,
  'dias_hasta_vencimiento': null,
  'dias_anticipacion': 3,
  'fecha_retiro': null,
  'dhr': null,
  'vpd': null,
  'dias_vpd': 7,
  'dc': null,
  'ur': null,
  'ir': null,
  'nivel': null,
  'umbral_medio': null,
  'umbral_alto': null,
  'merma_30_dias': 0,
  'merma_30_dias_costo': 0,
  'lotes': [],
};

const Map<String, dynamic> jsonHistorial = {
  'sku': '20999998',
  'desde': '2026-10-13',
  'hasta': '2026-11-11',
  'dias': [
    {'fecha': '2026-10-13', 'stock': 90.0, 'ventas': 20.0, 'merma': 0.0},
    {'fecha': '2026-10-14', 'stock': null, 'ventas': 0, 'merma': 2.5},
  ],
};

/// Campos de la alerta que solo tienen valor si la jefatura la envió.
const Map<String, dynamic> _sinInstruccion = {
  'instruccion': null,
  'comentario': null,
  'lote': null,
  'enviada_por': null,
  'enviada_en': null,
};

/// Campos de la alerta que solo tienen valor si se atendió.
const Map<String, dynamic> _sinAtencion = {
  'accion': null,
  'unidades_accion': null,
  'comentario_atencion': null,
};

/// Alerta automática pendiente.
const Map<String, dynamic> jsonAlerta = {
  ..._sinInstruccion,
  ..._sinAtencion,
  'alerta_id': 7,
  'fecha': '2026-11-12',
  'sku': '20080004',
  'descripcion': 'Lechuga costina',
  'categoria': 'Frutas y verduras',
  'area': 'frutas_verduras',
  'unidad_medida': 'UN',
  'indice_riesgo': 1.0,
  'unidades_riesgo': 22.0,
  'estado': 'pendiente',
  'origen': 'automatica',
  'atendida_por': null,
  'actualizada_en': '2026-11-12T02:05:10.5-03:00',
};

/// Una alerta ya revisada, para comprobar que los estados se muestran
/// distinto y que marcar otra alerta no la cambia.
const Map<String, dynamic> jsonAlertaRevisada = {
  ..._sinInstruccion,
  ..._sinAtencion,
  'alerta_id': 8,
  'fecha': '2026-11-12',
  'sku': '20999998',
  'descripcion': 'Yogur control FEFO (caso de prueba)',
  'categoria': 'Lácteos',
  'area': 'lacteos',
  'unidad_medida': 'UN',
  'indice_riesgo': 0.62,
  'unidades_riesgo': 18.0,
  'estado': 'revisada',
  'origen': 'automatica',
  'atendida_por': 'Sebastián Ojeda',
  'actualizada_en': '2026-11-12T08:30:00-03:00',
};

/// Alerta enviada por la jefatura con instrucción, comentario y lote (RF-39).
const Map<String, dynamic> jsonAlertaJefatura = {
  ..._sinAtencion,
  'alerta_id': 9,
  'fecha': '2026-11-11',
  'sku': '20999999',
  'descripcion': 'Yogur control (caso de prueba)',
  'categoria': 'Lácteos',
  'area': 'lacteos',
  'unidad_medida': 'UN',
  'indice_riesgo': 0.375,
  'unidades_riesgo': 45.0,
  'estado': 'pendiente',
  'origen': 'jefatura',
  'instruccion': 'retirar',
  'comentario': 'Retirar antes de abrir',
  'lote': 'LC-1',
  'enviada_por': 'Jefa de Departamento',
  'enviada_en': '2026-11-12T08:15:00-03:00',
  'atendida_por': null,
  'actualizada_en': '2026-11-12T08:15:00-03:00',
};

/// Alerta atendida de un producto por kilo, con la acción registrada (RF-39).
const Map<String, dynamic> jsonAlertaAtendida = {
  ..._sinInstruccion,
  'alerta_id': 10,
  'fecha': '2026-11-12',
  'sku': '20500001',
  'descripcion': 'Plátano',
  'categoria': 'Frutas y verduras',
  'area': 'frutas_verduras',
  'unidad_medida': 'KG',
  'indice_riesgo': 0.8,
  'unidades_riesgo': 12.5,
  'estado': 'atendida',
  'origen': 'automatica',
  'atendida_por': 'Ana Carnes',
  'accion': 'rebaja',
  'unidades_accion': 2.5,
  'comentario_atencion': 'Rebajado al 50 %',
  'actualizada_en': '2026-11-12T11:00:00-03:00',
};

const List<Map<String, dynamic>> jsonBusqueda = [
  {
    'sku': '20999999',
    'descripcion': 'Yogur control (caso de prueba)',
    'categoria': 'Lácteos',
    'marca': 'Control',
    'unidad_medida': 'UN',
    'stock': 120.0,
    'nivel': 'medio',
  },
];
