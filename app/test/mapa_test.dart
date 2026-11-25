import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/navegacao/casca_com_abas.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/telas/abas/tela_mapa.dart';
import 'package:rota_da_luz/telas/mapa/desenho_do_mapa.dart';
import 'package:rota_da_luz/telas/mapa/painel_do_mapa.dart';
import 'package:rota_da_luz/telas/mapa/tela_fora_da_rota.dart';

void main() {
  Future<void> abrir(
    WidgetTester tester,
    String rota, {
    ThemeMode modo = ThemeMode.light,
    Size tamanho = const Size(390, 844),
  }) async {
    tester.view.physicalSize = tamanho;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RotaDaLuzApp(localInicial: rota, modoTema: modo));
    await tester.pumpAndSettle();
  }

  bool filtroLigado(WidgetTester tester, String rotulo) => tester
      .widget<FiltroDoMapa>(find.widgetWithText(FiltroDoMapa, rotulo))
      .ligado;

  group('Mapa', () {
    testWidgets('mostra o mapa da etapa, quanto falta e os filtros', (
      tester,
    ) async {
      await abrir(tester, Rotas.mapa);

      expect(find.byType(DesenhoDoMapa), findsOneWidget);
      expect(find.text('Mapa offline · Etapa 4'), findsOneWidget);
      expect(find.text('Redenção da Serra'), findsOneWidget);
      expect(find.text('Travessia · 2,3 km'), findsOneWidget);
      expect(find.text('Você'), findsOneWidget);
      expect(find.text('FALTAM'), findsOneWidget);
      expect(find.text('12,4 km'), findsOneWidget);
      expect(find.text('≈ 3 h a pé'), findsOneWidget);
      expect(find.text('até Redenção da Serra'), findsOneWidget);
      expect(find.byType(FiltroDoMapa), findsNWidgets(3));
      expect(find.byType(BarraDeAbas), findsOneWidget);
    });

    testWidgets('os filtros ligam e desligam', (tester) async {
      await abrir(tester, Rotas.mapa);

      expect(filtroLigado(tester, 'Água'), isTrue);
      expect(filtroLigado(tester, 'Pouso'), isFalse);

      await tester.tap(find.text('Água'));
      await tester.pumpAndSettle();
      expect(filtroLigado(tester, 'Água'), isFalse);

      await tester.tap(find.text('Pouso'));
      await tester.pumpAndSettle();
      expect(filtroLigado(tester, 'Pouso'), isTrue);
    });

    testWidgets('camadas e centralizar avisam que ainda vão chegar', (
      tester,
    ) async {
      await abrir(tester, Rotas.mapa);

      await tester.tap(find.bySemanticsLabel('Camadas do mapa'));
      await tester.pumpAndSettle();
      expect(find.textContaining('próxima entrega'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Centralizar em mim'));
      await tester.pumpAndSettle();
      expect(find.textContaining('GPS'), findsOneWidget);
    });

    testWidgets('monta na Noite e em celular pequeno', (tester) async {
      await abrir(tester, Rotas.mapa, modo: ThemeMode.dark);
      expect(tester.takeException(), isNull);

      await abrir(tester, Rotas.mapa, tamanho: const Size(320, 640));
      expect(find.byType(TelaMapa), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('no app de teste, segurar o mapa simula sair da rota', (
    tester,
  ) async {
    await abrir(tester, Rotas.mapa);

    await tester.longPress(find.byType(DesenhoDoMapa));
    await tester.pumpAndSettle();
    expect(find.byType(TelaForaDaRota), findsOneWidget);
  });

  group('Fora da rota', () {
    testWidgets('mostra o aviso e quanto voltar', (tester) async {
      await abrir(tester, Rotas.foraDaRota);

      expect(find.text('Você saiu da rota'), findsOneWidget);
      expect(find.textContaining('Está a 230 m do caminho'), findsOneWidget);
      expect(find.text('Mostrar a volta'), findsOneWidget);
      expect(find.text('Estou desviando de propósito'), findsOneWidget);
      expect(find.text('VOLTE'), findsOneWidget);
      expect(find.text('230 m'), findsOneWidget);
      expect(find.text('depois siga a linha azul'), findsOneWidget);
      expect(find.text('Bifurcação'), findsOneWidget);
      // Continua dentro da aba Mapa.
      expect(find.byType(BarraDeAbas), findsOneWidget);
    });

    testWidgets('"Mostrar a volta" tira o aviso da frente do mapa', (
      tester,
    ) async {
      await abrir(tester, Rotas.foraDaRota);

      await tester.tap(find.text('Mostrar a volta'));
      await tester.pumpAndSettle();
      expect(find.text('Você saiu da rota'), findsNothing);
      expect(find.text('230 m'), findsOneWidget);
    });

    testWidgets('"Estou desviando de propósito" volta para o mapa', (
      tester,
    ) async {
      await abrir(tester, Rotas.foraDaRota);

      await tester.tap(find.text('Estou desviando de propósito'));
      await tester.pumpAndSettle();
      expect(find.byType(TelaForaDaRota), findsNothing);
      expect(find.byType(TelaMapa), findsOneWidget);
    });

    testWidgets('monta na Noite e em celular pequeno', (tester) async {
      await abrir(tester, Rotas.foraDaRota, modo: ThemeMode.dark);
      expect(tester.takeException(), isNull);

      await abrir(tester, Rotas.foraDaRota, tamanho: const Size(320, 640));
      expect(find.byType(TelaForaDaRota), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
