# Trazabilidad de requerimientos

| Archivo | Contenido |
|---|---|
| `requisitos.json` | Catálogo de requerimientos del informe (Tablas 3, 4 y 18): descripción, criterio de aceptación, Sprint, componentes y quién valida. Si cambia la especificación, se actualiza aquí. |
| `matriz_trazabilidad.md` | Matriz requerimiento → criterio → pruebas → resultado → estado, con el detalle de cada prueba. **Generada**: no se edita a mano. |
| `resultados_pruebas.json` | Evidencia: cada prueba ejecutada, su resultado y los requerimientos que verifica, con fecha y hora. **Generado**. |

## Cómo se arma

Cada prueba automática declara qué requerimientos verifica. Hay dos formas.

**En `datos/` y `api/`** (pytest), con una marca:

```python
@pytest.mark.requisito("RF-24", "RF-27")
def test_producto_con_dos_lotes_suma_el_riesgo_de_cada_lote():
    ...
```

**En `app/`** (Flutter), con los IDs `RF-xx` o `RNF-xx` escritos en el nombre de la prueba:

```dart
testWidgets('RF-39: "Sin acción" oculta las unidades y no las envía', (tester) async {
  ...
});
```

Solo cuenta el nombre de la prueba. Los IDs que aparecen en el nombre de un `group` no cuentan, así que cada prueba debe llevar los suyos.

**Verificación manual.** Lo que se prueba a mano (por ejemplo, en un teléfono real o de punta a punta) se registra en la lista `verificaciones_manuales`, al final de `requisitos.json`. Cada verificación lleva:
- su nombre y su fecha;
- los requerimientos que cubre (una misma prueba puede cubrir varios);
- el entorno;
- cada caso con su resultado y sus capturas en `docs/evidencias/` (rutas desde la raíz del repositorio).

La matriz marca esos requerimientos con 📱 y muestra la tabla de casos en el detalle de cada uno. Complementa a las pruebas automáticas; no las reemplaza.

```json
"verificaciones_manuales": [{"nombre": "Notificaciones push en un teléfono real", "fecha": "07-12-2026",
  "requisitos": ["RF-40"], "entorno": "Teléfono real ...",
  "casos": [{"caso": "App abierta", "resultado": "...", "evidencia": ["docs/evidencias/notificaciones/Prueba_1.jpg"]}]}]
```

`herramientas/trazabilidad.py` hace tres cosas:

1. Ejecuta las pruebas de `datos/` y `api/` con pytest, y las de `app/` con `flutter test --machine`.
2. Registra el resultado de cada prueba.
3. Cruza esos resultados con el catálogo.

El estado de cada requerimiento se calcula así:

- ✅ **Verificado:** todas sus pruebas pasan y todos sus componentes están implementados.
- 🟡 **Parcial:** sus pruebas pasan, pero falta un componente (por ejemplo, la app o Power BI).
- ⏳ **Pendiente:** no tiene pruebas y depende de un componente que aún no existe.
- 🔎 **Requiere verificación manual:** se comprueba con usuarios o en operación, no con una prueba automática.
- ❌ **Con fallas:** alguna de sus pruebas falla.

## Regenerar

Se necesita lo siguiente:

- **Python** con las dependencias de `datos/` y `api/`. Por ejemplo, el entorno de `api` con `pip install -r api/requirements-dev.txt`, que también incluye las del ETL.
- **PostgreSQL local**, para las pruebas de integración (ver `datos/README.md`).
- **Flutter en el `PATH`**, para las pruebas de la app. El script ejecuta `flutter test` desde `app/`. Si no encuentra `flutter`, avisa y las pruebas de la app no se ejecutan.

Desde la raíz del repositorio:

```bash
TEST_DATABASE_URL=postgresql://postgres:postgres@localhost:5432/merma_test python herramientas/trazabilidad.py
```

En PowerShell:

```powershell
$env:TEST_DATABASE_URL="postgresql://postgres:postgres@localhost:5432/merma_test"; python herramientas/trazabilidad.py
```

Sin `TEST_DATABASE_URL`, las pruebas de integración y las de la API quedan como no ejecutadas. Las pruebas de la app no usan base de datos, porque simulan la API. Conviene generar la matriz al cierre de cada Sprint y adjuntarla como evidencia en el informe.
