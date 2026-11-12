# VigiaMerma · API

Backend en FastAPI que usan la app móvil y, más adelante, otros clientes. Lee el almacén de datos que carga el ETL (`../datos`) y **no calcula nada en línea**: el índice ya viene precalculado en `dw.hechos_riesgo` (RNF-06).

| Requerimiento | Implementación |
|---|---|
| RF-01, RNF-01 | `POST /auth/login` entrega un token JWT que dura 8 horas; todas las rutas, salvo `/salud`, lo exigen |
| RNF-02 | Contraseñas con hash bcrypt (12 rondas), nunca en texto plano |
| Roles | `operativo`, `jefatura`, `administrador`; solo el administrador gestiona usuarios |
| Trazabilidad | Cada intento de inicio de sesión queda en `app.registro_acceso` |
| RF-29 | `GET /riesgo`: listado priorizado, de mayor a menor índice |
| RF-02 | `GET /productos?q=`: búsqueda por SKU o nombre, sin distinguir tildes |
| RF-03, RF-04, RF-27, RF-34 | `GET /productos/{sku}`: stock, vencimiento, días restantes, fecha de retiro, VPD, DHR, DC, UR, IR y nivel, más el detalle de cada lote (unidades vendibles y a retirar) |
| RF-05 | `GET /productos/{sku}/historial`: stock, ventas y merma por día |
| RF-36 | `GET /alertas` y `PATCH /alertas/{id}` (marcar como revisada o atendida) |

## Endpoints

| Método | Ruta | Quién | Descripción |
|---|---|---|---|
| POST | `/auth/login` | todos | Formulario `username` y `password` → `access_token` |
| GET | `/auth/yo` | con sesión | Datos del usuario actual |
| GET | `/riesgo?nivel=alto&categoria=lacteos&limite=200` | con sesión | Listado priorizado con conteo por nivel, fecha de cálculo y hora de actualización |
| GET | `/productos?q=yogur&categoria=lacteos` | con sesión | Búsqueda |
| GET | `/productos/{sku}` | con sesión | Detalle e indicadores |
| GET | `/productos/{sku}/historial?desde=&hasta=` | con sesión | Últimos 30 días por defecto (máximo un año) |
| GET | `/alertas?estado=pendiente` | con sesión | Alertas de riesgo alto del último cálculo |
| PATCH | `/alertas/{id}` | con sesión | `{"estado": "revisada" \| "atendida"}` |
| GET / POST | `/usuarios` | administrador | Listar y crear usuarios |
| PATCH | `/usuarios/{id}` | administrador | Cambiar nombre, rol o clave, o desactivar |
| GET | `/salud` | público | Estado del servicio y hora de la última carga |

La documentación interactiva está en `/docs`. Para probar ahí, aprieten **Authorize** e ingresen usuario y contraseña.

Para usar la API, una solicitud lleva el encabezado `Authorization: Bearer <access_token>`. Un `401` significa que la sesión no es válida o expiró, y la app debe volver a la pantalla de inicio de sesión. Un `403` significa que el rol no tiene permiso para esa acción.

## Instalación local

Requiere que la base ya tenga el esquema (`python -m merma_etl esquema` en `../datos`).

```powershell
cd api
python -m venv .venv
.venv\Scripts\Activate.ps1           # Linux/Mac: source .venv/bin/activate
pip install -r requirements.txt
copy .env.example .env               # completar DATABASE_URL y JWT_SECRETO
python -c "import secrets; print(secrets.token_urlsafe(48))"   # copiar el resultado en JWT_SECRETO

# Primer usuario administrador (la contraseña se pide por teclado)
python -m app.cli crear-usuario --username oscar --nombre "Oscar Acevedo" --rol administrador

uvicorn app.main:app --reload        # http://localhost:8000/docs
```

Con el administrador creado, los demás usuarios se crean desde `/docs` con `POST /usuarios`, o con el mismo comando cambiando `--rol`.

Las contraseñas se guardan como hash bcrypt, así que **no se pueden ver ni recuperar**, solo reemplazar:

```powershell
python -m app.cli listar-usuarios                  # usuarios, rol y último acceso
python -m app.cli cambiar-clave --username oscar   # pide la contraseña nueva por teclado
```

## Despliegue en Render

El archivo `render.yaml`, en la raíz del repositorio, define el servicio.

1. En [render.com](https://render.com) inicien sesión con GitHub y den acceso al repositorio **VigiaMerma**.
2. **New → Blueprint** → elijan el repositorio. Render detecta `render.yaml`.
3. Cuando pida `DATABASE_URL`, peguen la misma cadena del `.env` (Session pooler con `?sslmode=require`). `JWT_SECRETO` se genera solo.
4. Al terminar, la API queda en `https://vigiamerma-api.onrender.com` (o un nombre parecido). Prueben `/salud` y `/docs`.

Cada *push* a `main` vuelve a desplegar la API automáticamente.

**Plan gratuito:** el servicio se duerme tras unos minutos sin uso y la primera solicitud puede tardar cerca de un minuto en despertarlo. Sirve para desarrollar. Para las pruebas con usuarios (RNF-06 y RNF-07) conviene el plan pagado más básico, que está considerado en los costos del informe.

## Pruebas

Usan una base PostgreSQL local cuyo nombre contenga `test`: la crean desde cero con el ETL de `../datos` y datos de prueba. **Nunca** apunten `TEST_DATABASE_URL` a Supabase.

```bash
pip install -r requirements-dev.txt
TEST_DATABASE_URL=postgresql://postgres:postgres@localhost:5432/merma_test python -m pytest
```

Son 47 pruebas: inicio de sesión, tokens alterados o expirados, contraseñas bcrypt, accesos sin sesión, permisos por rol, listado ordenado y filtros, detalle del producto de control (UR 45, IR 0,375) y del control con dos lotes (FEFO), búsqueda, historial sin duplicar ventas, alertas y tiempo de respuesta.
