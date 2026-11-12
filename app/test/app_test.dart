import 'package:flutter_test/flutter_test.dart';
import 'package:vigiamerma/config.dart';
import 'package:vigiamerma/main.dart';
import 'package:vigiamerma/pantallas/pantalla_login.dart';

import 'apoyo.dart';
import 'respuestas_api.dart';

void main() {
  test('la API por defecto es la de Render', () {
    expect(urlApi, 'https://vigiamerma-api.onrender.com');
    expect(tiempoEsperaApi, const Duration(seconds: 75));
  });

  testWidgets('la app arranca: muestra carga y luego el inicio de sesión', (
    tester,
  ) async {
    final sesion = sesionDePrueba((_) async => respuestaJson(jsonLogin));
    await tester.pumpWidget(VigiaMermaApp(sesion: sesion));
    expect(find.byType(PantallaLogin), findsNothing); // restaurando

    await sesion.restaurar();
    await tester.pump();
    expect(find.byType(PantallaLogin), findsOneWidget);
  });
}
