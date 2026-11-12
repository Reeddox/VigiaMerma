# Trazabilidad de requerimientos

| Archivo | Contenido |
|---|---|
| `requisitos.json` | Catálogo de requerimientos del informe (Tablas 3, 4 y 18): descripción, criterio de aceptación, Sprint, componentes y quién valida. Si cambia la especificación, se actualiza aquí. |
| `matriz_trazabilidad.md` | Matriz requerimiento → criterio → pruebas → resultado → estado, con el detalle de cada prueba. **Generada**: no se edita a mano. |
| `resultados_pruebas.json` | Evidencia: cada prueba ejecutada, su resultado y los requerimientos que verifica, con fecha y hora. **Generado**. |

## Cómo se arma

Cada prueba automática declara qué requerimientos verifica:

```python
@pytest.mark.requisito("RF-24", "RF-27")
def test_producto_con_dos_lotes_suma_el_riesgo_de_cada_lote():
    ...
```

`herramientas/trazabilidad.py` ejecuta las pruebas de `datos/` y `api/`, registra el resultado de cada una y lo cruza con el catálogo. El estado de cada requerimiento se calcula así:

- ✅ **Verificado:** todas sus pruebas pasan y todos sus componentes están implementados.
- 🟡 **Parcial:** sus pruebas pasan, pero falta un componente (por ejemplo, la app o Power BI).
- ⏳ **Pendiente:** no tiene pruebas y depende de un componente que aún no existe.
- 🔎 **Requiere verificación manual:** se comprueba con usuarios o en operación, no con una prueba automática.
- ❌ **Con fallas:** alguna de sus pruebas falla.

## Regenerar

Se necesita un entorno de Python con las dependencias de las dos carpetas. Por ejemplo, el de `api` con `pip install -r api/requirements-dev.txt`, que incluye también las del ETL. Además se necesita PostgreSQL local para las pruebas de integración (ver `datos/README.md`). Desde la raíz del repositorio:

```bash
TEST_DATABASE_URL=postgresql://postgres:postgres@localhost:5432/merma_test python herramientas/trazabilidad.py
```

En PowerShell:

```powershell
$env:TEST_DATABASE_URL="postgresql://postgres:postgres@localhost:5432/merma_test"; python herramientas/trazabilidad.py
```

Sin `TEST_DATABASE_URL`, las pruebas de integración y las de la API quedan como no ejecutadas. Por eso conviene generar la matriz al cierre de cada Sprint, y adjuntarla como evidencia en el informe.
