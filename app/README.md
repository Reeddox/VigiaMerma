# VigiaMerma — app de sala (Flutter, Android)

La especificación completa está en [ESPECIFICACION.md](ESPECIFICACION.md).

## Estructura

```
lib/
  main.dart        Raíz de la app y tema (Material 3, color 0xFF00796B)
  config.dart      URL de la API (API_URL), tiempos de espera
  modelos/         Clases de datos que decodifican el JSON de la API
  servicios/       Cliente HTTP de la API, token seguro y copia local
  estado/          ChangeNotifier: Sesion y estado de cada pantalla
  pantallas/       Inicio de sesión, listado, detalle, historial, alertas
  widgets/         Componentes reutilizables (chip de nivel, tarjetas, gráfico)
  utilidades/      Formatos chilenos (fechas, números, unidades), texto de retiro
test/              Misma estructura que lib/; la API se simula con MockClient
```

## Comandos (PowerShell, desde `app\`)

```powershell
flutter pub get
flutter analyze
flutter test
flutter run
flutter run --dart-define=API_URL=http://10.0.2.2:8000
```
