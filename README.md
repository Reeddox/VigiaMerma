# VigiaMerma

**Solución de inteligencia de negocios para la gestión preventiva de merma en productos perecibles: caso Tottus Los Carrera**

Proyecto de título · Ingeniería en Informática · INACAP Copiapó · 2026
Equipo: Oscar Acevedo y Sebastián Ojeda · Profesor guía: Víctor Valenzuela

## Qué hace

Cada día, a las 06:00, un proceso ETL carga los archivos de stock, ventas, merma y calendarios de retiro de la sucursal. Valida su calidad y los integra en un almacén de datos en PostgreSQL (Supabase). Después calcula para cada producto perecible su **índice de riesgo de merma**. Los resultados se entregan por dos canales:

- **App móvil (Flutter, Android)** para el personal operativo: listado priorizado de productos en riesgo, detalle de cada producto y alertas.
- **Reportes web (Power BI)** para la jefatura y la gerencia: R1 dashboard general, R2 productos en riesgo por categoría, R3 histórico de merma y R4 rotación y stock.

```
Archivos de la sucursal → ETL (Python, Render) → PostgreSQL (Supabase) → API (FastAPI, Render) → App Flutter
                                                                       └→ Power BI
```

## Estructura del repositorio

| Carpeta | Contenido | Estado |
|---|---|---|
| [`datos/`](datos/) | Esquema SQL (`staging`, `dw`, `app`), ETL, índice de riesgo, generador de datos de prueba y pruebas automáticas | ✅ Sprints 2 a 4 |
| [`api/`](api/) | Backend FastAPI: inicio de sesión con JWT y bcrypt, listado priorizado, detalle, historial y alertas | ✅ Sprint 5 |
| `app/` | Aplicación Flutter para Android | ⏳ Sprint 5 |
| `powerbi/` | Reportes R1 a R4 (.pbix) | ⏳ Sprints 6 y 7 |
| [`docs/`](docs/) | [Modelos de datos](docs/modelo-datos/) para erwin (DW, aplicación y auxiliares), [matriz de trazabilidad](docs/trazabilidad/matriz_trazabilidad.md) y [estado de implementación](docs/estado_implementacion.md) y [operación](docs/operacion/) (carga diaria, respaldo y [programador externo](docs/operacion/programador_externo.md)) | 🔄 |
| [`herramientas/`](herramientas/) | `trazabilidad.py`: ejecuta todas las pruebas y regenera la matriz de trazabilidad | ✅ |

Cada carpeta tiene su propio README con las instrucciones de instalación. Para empezar, vea [`datos/README.md`](datos/README.md) y luego [`api/README.md`](api/README.md). La API se despliega en Render con [`render.yaml`](render.yaml).

## Índice de riesgo

| Indicador | Fórmula |
|---|---|
| VPD (venta promedio diaria) | ventas de los últimos n días / n |
| DHR (días hasta retiro) | fecha de vencimiento − días de anticipación de la categoría − fecha actual |
| DC (días de cobertura) | stock / VPD |
| UR (unidades en riesgo) | máx(0; stock − VPD × DHR) |
| IR (índice de riesgo) | UR / stock → bajo, medio o alto según los umbrales de cada categoría |

Ejemplo: stock 120, VPD 15 y DHR 5 dan UR = 45 e IR = 0,375.

Cuando un producto tiene varios lotes, la UR se calcula **por lote**, asignando la venta esperada primero al lote que vence antes (FEFO). La UR del producto es la suma de sus lotes. Detalle en [`datos/README.md`](datos/README.md#6-índice-de-riesgo).

## Convenciones del equipo

- Rama principal: `main`. Para cada tarea se crea una rama (`feature/api-login`, `fix/etl-fechas`) y se integra con un *pull request* revisado por el otro integrante.
- Nunca se suben contraseñas ni cadenas de conexión: van en archivos `.env`, que están en `.gitignore`. Cada carpeta trae un `.env.example`.
- No se versionan datos reales de la sucursal.
