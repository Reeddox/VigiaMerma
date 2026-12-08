# VigiaMerma — guía para Claude Code

Proyecto de título (INACAP Copiapó, 2026) de Oscar Acevedo y Sebastián Ojeda: *Solución de inteligencia de negocios para la gestión preventiva de merma en productos perecibles: caso Tottus Los Carrera*.

Responde y escribe en **español de Chile**. Los nombres de variables, funciones, clases y archivos también van en español (como en el resto del código), salvo los términos técnicos habituales.

## Estructura del repositorio

| Carpeta | Qué es | Estado |
|---|---|---|
| `datos/` | ETL en Python + pandas, esquema PostgreSQL (`staging`, `dw`, `app`), índice de riesgo FEFO por lote, generador de datos de prueba y de la base mixta | Terminado |
| `api/` | Backend FastAPI con JWT y bcrypt, desplegado en Render: `https://vigiamerma-api.onrender.com` | Terminado |
| `app/` | **App Flutter para Android (personal de sala).** Especificación en `app/ESPECIFICACION.md` | **En desarrollo** |
| `docs/` | Modelo de datos para erwin, matriz de trazabilidad, estado de implementación | Generado en parte |
| `herramientas/` | `trazabilidad.py`: corre todas las pruebas y regenera la matriz | — |

El número de pruebas de cada carpeta y su resultado están en `docs/trazabilidad/matriz_trazabilidad.md` (se regenera con `herramientas\trazabilidad.py`).

## Reglas de trabajo

- **No modifiques `datos/` ni `api/`** salvo que se pida explícitamente. Si la app necesita algo que la API no entrega, avísalo en vez de cambiar la API.
- La base de datos real está en Supabase. **Nunca** la uses para pruebas ni escribas su cadena de conexión en el código. Los secretos van en archivos `.env`, que ya están en `.gitignore`.
- Antes de dar algo por terminado en `app/`, ejecuta `flutter analyze` y `flutter test`, y corrige los errores.
- Haz cambios pequeños y verificables. Al terminar cada paso, resume qué cambió y cómo probarlo en el emulador.
- El sistema operativo es **Windows** con PowerShell: los comandos que sugieras deben funcionar ahí (una instrucción por línea, rutas con `\`).
- Cada prueba nueva que verifique un requerimiento del informe lleva su ID en un comentario o en el nombre (por ejemplo, `// RF-29`), para la matriz de trazabilidad.

## Comandos

```powershell
# App (desde app\)
flutter pub get
flutter analyze
flutter test
flutter run                                         # usa la API de Render
flutter run --dart-define=API_URL=http://10.0.2.2:8000   # usa la API local (10.0.2.2 = el PC visto desde el emulador)

# API local (desde api\, con .venv activo)
uvicorn app.main:app --reload

# ETL (desde datos\, con .venv activo)
python -m merma_etl cargar
python -m merma_etl resumen

# Matriz de trazabilidad (desde la raíz; con el Python de api\.venv, que tiene las dependencias de datos y api, y con TEST_DATABASE_URL definida)
api\.venv\Scripts\python.exe herramientas\trazabilidad.py
```

## Contexto del negocio, en breve

- El ETL carga cada día el stock (por lote), las ventas y la merma, y calcula para cada producto un **índice de riesgo (IR)** entre 0 y 1, que lo clasifica como **bajo, medio o alto**.
- **Indicadores:**
  - VPD: venta promedio diaria;
  - DHR: días hasta retiro;
  - DC: días de cobertura;
  - UR: unidades en riesgo, calculadas por lote con salida FEFO;
  - IR: UR / stock.
- **Usuarios de la app:** personal de sala (rol `operativo`). Necesitan saber **qué productos revisar primero** y **cuántas unidades de cada lote** habría que retirar si no se actúa.
