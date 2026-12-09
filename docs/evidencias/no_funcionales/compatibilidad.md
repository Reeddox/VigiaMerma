# Compatibilidad con dispositivos Android y navegadores (RNF-09)

**Criterio del informe:** los reportes y la aplicación funcionan en los navegadores y dispositivos definidos.

## Versiones soportadas por la app

| Dato | Valor | Fuente |
|---|---|---|
| Versión de la app | 1.0.0 (código de versión 1) | `app/pubspec.yaml` |
| Android mínimo | 7.0 (API 24) | `minSdkVersion` por defecto de Flutter 3.44.1 |
| Android objetivo | 16 (API 36) | `targetSdkVersion` por defecto de Flutter 3.44.1 |
| Flutter / Dart | 3.44.1 / 3.12.1 | `flutter --version` |
| Arquitecturas del APK | arm64-v8a, armeabi-v7a, x86_64 | `flutter build apk --release` |

Las notificaciones push piden permiso en Android 13 o superior (API 33); en versiones anteriores se conceden al instalar.

## Lista de verificación

Marquen cada caso con ✅ (funciona), ❌ (falla; anotar qué pasó) o — (no aplica). Los casos de la app se prueban con el **APK de release 1.0.0 firmado** contra la API de Render.

### Dispositivos Android

| Caso | Redmi 15 (teléfono real) | Emulador Pixel 8 |
|---|---|---|
| Versión de Android / sistema | Modelo 25057RN09G, Android 16 (API 36), HyperOS 3.0 (OS3.0.304.0.WOUMIXM), leído con `adb` | Imagen `android-37.0`, Google Play, x86_64 |
| Fecha de la prueba | ☐ | ☐ |
| Instalar el APK de release firmado | ✅ 09-12-2026 con `adb install`, tras desinstalar la versión de debug y activar «Instalar vía USB» en las opciones de desarrollador | ☐ |
| Ícono y nombre «VigiaMerma» en el escritorio | ☐ | ☐ |
| Iniciar sesión (operativo y jefatura) | ☐ | ☐ |
| Listado de riesgo por secciones y búsqueda | ☐ | ☐ |
| Detalle con lotes, «¿Cómo se calcula?» e historial | ☐ | ☐ |
| Alertas: marcar vista y atender con *Listo* | ☐ | ☐ |
| Notificación push con el ícono monocromo (app cerrada) | ☐ | ☐ (la imagen trae Google Play Services) |
| Sin conexión: muestra el listado guardado | ☐ | ☐ |
| Textos legibles (14 sp o más) y botones de 48 dp | ☐ | ☐ |
| Pantalla girada (horizontal) | ☐ | ☐ |

**Antecedentes con la versión de depuración:** el 07-12-2026 se verificaron en el Redmi 15 el inicio de sesión, las alertas y las notificaciones push con la app abierta, en segundo plano y cerrada (ver la matriz de trazabilidad, RF-40, y `docs/evidencias/notificaciones/`). Falta repetir la lista con el APK de release 1.0.0.

### Navegadores (página web de la jefatura)

La página web la publica el otro integrante del equipo. Completen una columna por navegador probado.

| Caso | Chrome | Edge | Firefox |
|---|---|---|---|
| Versión del navegador (menú → Ayuda → Acerca de) | ☐ | ☐ | ☐ |
| Sistema operativo | ☐ | ☐ | ☐ |
| Iniciar sesión contra la API de Render (CORS) | ☐ | ☐ | ☐ |
| Listado y detalle de productos | ☐ | ☐ | ☐ |
| Enviar una alerta a un área | ☐ | ☐ | ☐ |
| Ver el cumplimiento de alertas | ☐ | ☐ | ☐ |

La web está publicada en `https://vigiamerma.vercel.app`. CORS se verificó el 09-12-2026: la API acepta ese origen y rechaza uno ajeno (`cors_20261209.md`). Si cambia el dominio, repitan:

```powershell
api\.venv\Scripts\python.exe herramientas\verificar_cors.py --origen https://<dominio-de-la-web> --informe docs\evidencias\no_funcionales\cors_AAAAMMDD.md
```

### Reportes Power BI

Pendientes (sprints 6 y 7): cuando estén, agregar aquí Power BI Desktop y el servicio web de Power BI con su versión.
