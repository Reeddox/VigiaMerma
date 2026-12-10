# VigiaMerma

**Solución de inteligencia de negocios para la gestión preventiva de merma en productos perecibles: caso Tottus Los Carrera**

Proyecto de título · Ingeniería en Informática · INACAP Copiapó · 2026
Equipo: Oscar Acevedo, Sebastián Ojeda y Sondra Guerra · Profesor guía: Víctor Valenzuela

## Qué hace

Todos los días a las **06:23 (hora de Chile)** corre el ETL en GitHub Actions. Lo dispara [cron-job.org](docs/operacion/programador_externo.md), porque los `schedule` de GitHub no se activan en este repositorio.

**Qué hace el ETL:**
- carga cada día pendiente, desde el último cargado hasta **ayer**;
- valida la calidad de los datos y los integra en un almacén de datos en PostgreSQL (Supabase);
- calcula para cada producto perecible su **índice de riesgo de merma**.

Mientras no existan exportaciones reales de la sucursal, el día se genera con la simulación de la base mixta (ver [`datos/README.md`](datos/README.md)).

Los resultados se entregan por tres canales:

- **App móvil (Flutter, Android)** para el personal operativo, la jefatura y el administrador:
  - listado priorizado de productos en riesgo, con el detalle de cada producto y de sus lotes;
  - alertas por área;
  - avisos push con Firebase Cloud Messaging.
- **Portal web** ([vigiamerma.vercel.app](https://vigiamerma.vercel.app)) para la jefatura y la administración.
- **Reportes Power BI** con R1 dashboard general, R2 productos en riesgo por categoría, R3 histórico de merma y R4 rotación y stock.

```
cron-job.org ──→ GitHub Actions: ETL diario · respaldo cifrado · monitor de disponibilidad
                   │
                   ▼
                 PostgreSQL (Supabase) ──→ API FastAPI (Render) ──→ App Flutter (Android)
                   │                                            └─→ Portal web (Vercel)
                   └─→ Power BI (R1 a R4)

Firebase Cloud Messaging: el ETL y la API envían los avisos push a la app
```

## Estructura del repositorio

| Carpeta | Contenido | Estado |
|---|---|---|
| [`datos/`](datos/) | Esquemas SQL (`staging`, `dw`, `app`, `simulacion`, `monitoreo`), ETL, índice de riesgo, generador de datos de prueba y de la base mixta, y pruebas automáticas | ✅ Terminado |
| [`api/`](api/) | Backend FastAPI desplegado en Render: inicio de sesión con JWT y bcrypt, listado priorizado, detalle, historial, alertas, áreas y usuarios | ✅ Terminado |
| [`app/`](app/) | Aplicación Flutter para Android, para los roles operativo, jefatura y administrador | ✅ Terminada (APK 1.0.0 firmado) |
| [`.github/workflows/`](.github/workflows/) | `etl_diario.yml` (ETL diario), `respaldo.yml` (respaldo cifrado de la base) y `disponibilidad.yml` (monitor de disponibilidad de la API), disparados por cron-job.org | ✅ En operación |
| Portal web | Publicado en [vigiamerma.vercel.app](https://vigiamerma.vercel.app). Su código no está en este repositorio, y la rama `feature/modulo-web` no existe en el remoto | ✅ Publicado |
| `powerbi/` | Reportes R1 a R4 (.pbix). Las vistas que usan ya están en `dw` | ⏳ Pendiente |
| [`docs/`](docs/) | [Modelos de datos](docs/modelo-datos/) para erwin (DW, aplicación y auxiliares), [matriz de trazabilidad](docs/trazabilidad/matriz_trazabilidad.md), [estado de implementación](docs/estado_implementacion.md) y [operación](docs/operacion/) (carga diaria, respaldo y [programador externo](docs/operacion/programador_externo.md)) | 🔄 |
| [`herramientas/`](herramientas/) | `trazabilidad.py` (ejecuta todas las pruebas y regenera la matriz), restauración de respaldos y mediciones no funcionales | ✅ |

**Pruebas automatizadas**, en la última ejecución de `herramientas/trazabilidad.py` (10-12-2026): `datos/` 275, `api/` 81 y `app/` 208, todas aprobadas.

Cada carpeta tiene su propio README con las instrucciones de instalación. Para empezar, vea [`datos/README.md`](datos/README.md), luego [`api/README.md`](api/README.md) y [`app/README.md`](app/README.md). La API se despliega en Render con [`render.yaml`](render.yaml).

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

- Se trabajó directamente sobre `main`, con commits pequeños. Antes de cada push se ejecutan todas las pruebas (`herramientas/trazabilidad.py`), y en la app también `flutter analyze`.
- Cada prueba que verifica un requerimiento del informe lleva su ID (por ejemplo, `RF-13`), para la matriz de trazabilidad.
- Nunca se suben contraseñas, claves ni cadenas de conexión: van en archivos `.env`, que están en `.gitignore`, o en los secretos de GitHub Actions y Render. `datos/` y `api/` traen un `.env.example`.
- No se versionan datos reales de la sucursal.
