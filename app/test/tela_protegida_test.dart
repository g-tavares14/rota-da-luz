import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/componentes/tela_protegida.dart';

void main() {
  final mensageiro =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(
    () => mensageiro.setMockMethodCallHandler(canalDaTelaProtegida, null),
  );

  testWidgets('liga a proteção ao abrir e desliga ao sair', (tester) async {
    final chamadas = <Object?>[];
    mensageiro.setMockMethodCallHandler(canalDaTelaProtegida, (chamada) async {
      expect(chamada.method, 'proteger');
      chamadas.add(chamada.arguments);
      return null;
    });

    await tester.pumpWidget(
      const TelaProtegida(child: SizedBox(key: ValueKey('conteudo'))),
    );
    expect(find.byKey(const ValueKey('conteudo')), findsOneWidget);
    expect(chamadas, [true]);

    await tester.pumpWidget(const SizedBox());
    expect(chamadas, [true, false]);
  });

  testWidgets('sem o canal (iPhone), a tela abre normalmente', (tester) async {
    await tester.pumpWidget(
      const TelaProtegida(child: SizedBox(key: ValueKey('conteudo'))),
    );
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
