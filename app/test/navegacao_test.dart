import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/navegacao/casca_com_abas.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/telas/abas/tela_caminho.dart';
import 'package:rota_da_luz/telas/abas/tela_carimbos.dart';
import 'package:rota_da_luz/telas/abas/tela_mapa.dart';
import 'package:rota_da_luz/telas/abas/tela_perfil.dart';
import 'package:rota_da_luz/telas/entrada/tela_cadastro.dart';
import 'package:rota_da_luz/telas/entrada/tela_entrar.dart';
import 'package:rota_da_luz/telas/sos/tela_sos.dart';

void main() {
  // Tela do tamanho de referência do design (390 × 844).
  void usarTelaDeReferencia(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('abre na tela de boas-vindas', (tester) async {
    usarTelaDeReferencia(tester);
    await tester.pumpWidget(const RotaDaLuzApp());
    await tester.pumpAndSettle();

    expect(find.text('Rota da Luz'), findsOneWidget);
    expect(find.text('Começar'), findsOneWidget);
    expect(find.text('Já tenho conta'), findsOneWidget);
    expect(find.byType(BarraDeAbas), findsNothing);
  });

  testWidgets('Começar leva ao cadastro e Já tenho conta leva a Entrar', (
    tester,
  ) async {
    usarTelaDeReferencia(tester);
    await tester.pumpWidget(const RotaDaLuzApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Começar'));
    await tester.pumpAndSettle();
    expect(find.byType(TelaCadastro), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Já tenho conta'));
    await tester.pumpAndSettle();
    expect(find.byType(TelaEntrar), findsOneWidget);
  });

  testWidgets('a barra de abas troca entre as quatro abas', (tester) async {
    usarTelaDeReferencia(tester);
    await tester.pumpWidget(const RotaDaLuzApp(localInicial: Rotas.caminho));
    await tester.pumpAndSettle();
    expect(find.byType(TelaCaminho), findsOneWidget);
    // A barra fica embaixo e não toma a tela.
    expect(tester.getSize(find.byType(BarraDeAbas)).height, lessThan(120));
    expect(tester.getBottomLeft(find.byType(BarraDeAbas)).dy, 844);

    final abas = {
      'Mapa': TelaMapa,
      'Carimbos': TelaCarimbos,
      'Perfil': TelaPerfil,
      'Caminho': TelaCaminho,
    };
    for (final MapEntry(key: rotulo, value: tipo) in abas.entries) {
      await tester.tap(find.byKey(ValueKey('aba-$rotulo')));
      await tester.pumpAndSettle();
      expect(find.byType(tipo), findsOneWidget, reason: 'aba $rotulo');
    }
  });

  testWidgets('o SOS abre por cima das abas e fecha voltando para a aba', (
    tester,
  ) async {
    usarTelaDeReferencia(tester);
    await tester.pumpWidget(const RotaDaLuzApp(localInicial: Rotas.mapa));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(BotaoSos));
    await tester.pumpAndSettle();
    expect(find.byType(TelaSos), findsOneWidget);
    expect(find.byType(BarraDeAbas), findsNothing);

    await tester.tap(find.text('Fechar'));
    await tester.pumpAndSettle();
    expect(find.byType(TelaMapa), findsOneWidget);
  });

  testWidgets('o atalho provisório do cadastro leva às abas', (tester) async {
    usarTelaDeReferencia(tester);
    await tester.pumpWidget(const RotaDaLuzApp(localInicial: Rotas.cadastro));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ir para o app'));
    await tester.pumpAndSettle();
    expect(find.byType(TelaCaminho), findsOneWidget);
    expect(find.byType(BarraDeAbas), findsOneWidget);
  });

  testWidgets('a paleta Noite também monta as telas', (tester) async {
    usarTelaDeReferencia(tester);
    await tester.pumpWidget(
      const RotaDaLuzApp(modoTema: ThemeMode.dark, localInicial: Rotas.caminho),
    );
    await tester.pumpAndSettle();

    final contexto = tester.element(find.byType(TelaCaminho));
    expect(Theme.of(contexto).brightness, Brightness.dark);
    expect(tester.takeException(), isNull);
  });
}
