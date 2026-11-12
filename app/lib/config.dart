/// Configuración global de la app.
library;

/// Dirección base de la API. Se cambia al compilar con
/// `--dart-define=API_URL=http://10.0.2.2:8000` para usar la API local.
const String urlApi = String.fromEnvironment(
  'API_URL',
  defaultValue: 'https://vigiamerma-api.onrender.com',
);

/// Tiempo máximo de espera por solicitud. Es alto porque Render duerme el
/// servicio gratuito y la primera solicitud puede tardar cerca de un minuto.
const Duration tiempoEsperaApi = Duration(seconds: 75);

/// Pasado este tiempo, el inicio de sesión avisa que el servidor se está
/// activando.
const Duration avisoServidorDormido = Duration(seconds: 6);

/// Color base de la app (verde azulado).
const int colorBase = 0xFF00796B;
