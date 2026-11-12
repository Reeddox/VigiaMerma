import 'package:flutter_test/flutter_test.dart';
import 'package:vigiamerma/config.dart';
import 'package:vigiamerma/main.dart';

void main() {
  test('la API por defecto es la de Render', () {
    expect(urlApi, 'https://vigiamerma-api.onrender.com');
    expect(tiempoEsperaApi, const Duration(seconds: 75));
  });

  testWidgets('la app arranca', (tester) async {
    await tester.pumpWidget(const VigiaMermaApp());
    expect(find.text('VigiaMerma'), findsOneWidget);
  });
}
