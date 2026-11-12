import 'package:flutter_test/flutter_test.dart';
import 'package:vigiamerma/config.dart';
import 'package:vigiamerma/main.dart';
import 'package:vigiamerma/pantallas/pantalla_login.dart';
import 'package:vigiamerma/servicios/copia_local.dart';

import 'apoyo.dart';

void main() {
  test('la API por defecto es la de Render', () {
    expect(urlApi, 'https://vigiamerma-api.onrender.com');
    expect(tiempoEsperaApi, const Duration(seconds: 75));
  });

  testWidgets('la app arranca: muestra carga y luego el inicio de sesión', (
    tester,
  ) async {
    final sesion = sesionDePrueba(apiFalsa());
    await tester.pumpWidget(
      VigiaMermaApp(sesion: sesion, copia: CopiaLocalListado()),
    );
    expect(find.byType(PantallaLogin), findsNothing); // restaurando

    await sesion.restaurar();
    await tester.pump();
    expect(find.byType(PantallaLogin), findsOneWidget);
  });
}
