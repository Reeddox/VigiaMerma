# Base mixta: diccionario de datos y procedencia

Diccionario y procedencia del archivo `base_mixta_definitiva.xlsx`, exportado desde la base de VigiaMerma con `herramientas/exportar_base_mixta.py`. **El Excel no está en el repositorio**: tiene SKU y descripciones reales de la sucursal y se entrega por separado. Este documento no contiene datos.

## Hojas del Excel

| Hoja | Contenido |
|---|---|
| Productos | Una fila por producto (200 reales, 30 simulados y 2 de control) |
| Calendario por área | Días de anticipación, período de la VPD y umbrales de cada área |
| Movimientos diarios | Una fila por producto y día: ventas, stock al cierre, lotes y merma |
| Riesgo último día | Índice de riesgo de cada producto en el último cálculo |
| Diccionario | Esta descripción de columnas |
| Procedencia | Qué es real y qué es simulado (tabla de abajo) |

## Hoja «Productos»

| Columna | Descripción | Tipo | Unidad |
|---|---|---|---|
| `sku` | Código del producto en la sucursal (los simulados empiezan con 9007 o 9009; los de control son 20999999 y 20999998) | texto | — |
| `ean` | Código de barras EAN del catálogo (vacío en simulados y controles) | texto | — |
| `descripcion` | Descripción del producto | texto | — |
| `marca` | Marca | texto | — |
| `area` | Código del área (categoría) de VigiaMerma | texto | — |
| `area_nombre` | Nombre del área | texto | — |
| `unidad_medida` | Unidad en que se cuentan stock, ventas y merma | texto | UN |
| `unidad_por_caja` | Unidad de transporte (UT): unidades por caja; la reposición simulada se hace en cajas completas. Vacío en los controles | entero | unidades |
| `costo_unitario` | Costo unitario usado para valorizar la merma (simulado) | entero | pesos chilenos |
| `dias_anticipacion` | Días antes del vencimiento en que el producto se retira de la sala (los que usa el cálculo) | entero | días |
| `dias_anticipacion_area` | Días de anticipación del área, que se usan si el producto no tiene días propios | entero | días |
| `tipo_retiro` | Fila de la tabla de retiro que corresponde al producto | texto | — |
| `origen_dias` | De dónde salen los días: tabla (fila de la tabla de retiro), respaldo (fila de respaldo del área en la tabla), area (calendario del área) o control | texto | — |
| `origen` | real (catálogo de la sucursal), simulado (relleno de pescados y congelados) o control (casos de prueba del informe) | texto | — |

## Hoja «Calendario por área»

| Columna | Descripción | Tipo | Unidad |
|---|---|---|---|
| `area` | Código del área | texto | — |
| `area_nombre` | Nombre del área | texto | — |
| `dias_anticipacion` | Días de anticipación del área (respaldo para productos sin días propios) | entero | días |
| `dias_vpd` | Período n de la venta promedio diaria (VPD) | entero | días |
| `umbral_medio` | IR desde el cual el producto queda en riesgo medio | decimal | 0 a 1 |
| `umbral_alto` | IR desde el cual el producto queda en riesgo alto | decimal | 0 a 1 |
| `productos` | Productos del área en la base mixta | entero | productos |
| `productos_con_dias_del_area` | Productos del área que usan los días del área (sin días propios) | entero | productos |

## Hoja «Movimientos diarios»

| Columna | Descripción | Tipo | Unidad |
|---|---|---|---|
| `fecha` | Día del movimiento (cierre del día) | fecha | — |
| `sku` | Código del producto (ver hoja Productos) | texto | — |
| `area` | Código del área | texto | — |
| `unidades_vendidas` | Unidades vendidas en el día (simulado) | decimal | unidades |
| `stock` | Stock al cierre del día, sumando todos los lotes (simulado) | decimal | unidades |
| `lotes` | Cantidad de lotes con stock al cierre | entero | lotes |
| `vencimiento_proximo` | Vencimiento del lote que vence primero | fecha | — |
| `merma_cantidad` | Unidades mermadas en el día: retiro por calendario, retiros de alertas atendidas y deterioro (simulado) | decimal | unidades |
| `merma_costo` | Costo de la merma del día (unidades × costo unitario) | decimal | pesos chilenos |

## Hoja «Riesgo último día»

| Columna | Descripción | Tipo | Unidad |
|---|---|---|---|
| `fecha_calculo` | Fecha del último cálculo del índice (usa el cierre del día anterior) | fecha | — |
| `sku` | Código del producto | texto | — |
| `descripcion` | Descripción del producto | texto | — |
| `area` | Código del área | texto | — |
| `stock` | Stock total del cierre usado en el cálculo | decimal | unidades |
| `lotes` | Lotes con stock | entero | lotes |
| `fecha_vencimiento` | Vencimiento del lote que vence primero | fecha | — |
| `dias_hasta_vencimiento` | Días desde la fecha de cálculo hasta ese vencimiento | entero | días |
| `dias_anticipacion` | Días de anticipación usados | entero | días |
| `dhr` | DHR: días hasta el retiro (vencimiento − anticipación − fecha de cálculo) | entero | días |
| `vpd` | VPD: venta promedio diaria de los últimos n días con inventario | decimal | unidades por día |
| `dias_vpd` | Días realmente usados en la VPD | entero | días |
| `dc` | DC: días de cobertura (stock / VPD); vacío si la VPD es 0 | decimal | días |
| `ur` | UR: unidades en riesgo, calculadas por lote con salida FEFO | decimal | unidades |
| `ir` | IR: índice de riesgo = UR / stock | decimal | 0 a 1 |
| `nivel` | Nivel de riesgo según los umbrales del área: bajo, medio o alto | texto | — |
| `estado_calculo` | completo (n días de historial) o parcial (menos días) | texto | — |
| `dias_historial` | Días con inventario usados en la ventana de la VPD | entero | días |

## Procedencia

| Elemento | Origen | Fuente | Detalle |
|---|---|---|---|
| Productos reales (SKU, EAN, descripción, área) | Real | Catálogo de productos frescos de la sucursal (archivo Frescos) | 200 productos seleccionados: todos los utilizables de carnes, panadería y platos preparados, y el resto repartido entre lácteos, quesos, pastelería y frutas y verduras en proporción a sus productos utilizables, priorizando por unidades vendidas |
| Unidades vendidas del catálogo | Real (solo como peso) | Catálogo Frescos | No se usan como ventas diarias: solo reparten la demanda simulada del área entre sus productos |
| Unidad por caja (UT) | Real | Catálogo Frescos | La reposición simulada se hace en cajas completas de UT unidades |
| Días de anticipación y tipo de retiro por producto | Real | Tabla de retiro de la sucursal, revisada por el equipo | origen_dias = tabla o respaldo; las dudas se resolvieron con la tienda y los supuestos no confirmados quedan anotados en la selección |
| Calendario por área | Real (propuesta del equipo) | Hoja «Propuesta 9 áreas» de la tabla de retiro revisada | Se usan cuando el producto no tiene días propios: carnes 2, quesos 10, lacteos 10, pescados 2, panaderia 2, congelados 20, pasteleria 3, frutas_verduras 2, platos_preparados 5 |
| Productos de pescados y congelados | Simulado | Generador de la base mixta | El catálogo de la sucursal no trae estas áreas: 15 productos simulados por área (SKU 9007… y 9009…) |
| Productos de control 20999999 y 20999998 | Simulado (casos del informe) | Generador de la base mixta | Se renuevan cada día para que cada cálculo dé UR 45 e IR 0,375, y el caso FEFO con UR 10 |
| Ventas diarias | Simulado | Generador de la base mixta | Demanda diaria de Poisson; 30 % más alta el fin de semana; venta FEFO (primero el lote que vence antes) |
| Stock, lotes y vencimientos | Simulado | Generador de la base mixta | Cada recepción es un lote nuevo; vence a los días de vida útil desde la recepción |
| Vida útil | Simulado | Generador de la base mixta | Se sortea en el rango del área, pero siempre deja entre la recepción y el retiro los días para vender una caja con la demanda media, más uno (al menos 3) |
| Costos unitarios | Simulado | Generador de la base mixta | Se sortean dentro del rango de costos del área |
| Reposición | Simulado | Generador de la base mixta | Cuando el stock baja del punto de reorden llega un pedido, redondeado hacia arriba a cajas completas |
| Merma | Simulado | Generador de la base mixta | Retiro por calendario de los lotes que llegan a su fecha de retiro; mermas esporádicas por deterioro (6 % de los días, 1 a 3 unidades); y, en el modo diario, los retiros registrados al atender alertas |
| Período histórico | Simulado | Generador de la base mixta | 01-09-2026 a 30-11-2026, semilla 2026: la misma selección y la misma semilla generan siempre los mismos datos |
| Modo diario (desde el 01-12-2026) | Simulado | Carga diaria programada (ponerse-al-dia) | Genera cada día siguiente al último cierre con la semilla del día, partiendo del stock por lote de la base, y aplica las alertas atendidas ese día: un retiro baja el stock y queda como merma; una rebaja vende esas unidades además de la demanda; reubicación y sin acción no cambian nada |
| Índice de riesgo (VPD, DHR, DC, UR, IR, nivel) | Calculado | ETL de VigiaMerma | Se calcula con las mismas fórmulas que se usarán con datos reales |

Las reglas de simulación están en `datos/merma_etl/generador_mixto.py` y en la sección 5 de `datos/README.md`.
