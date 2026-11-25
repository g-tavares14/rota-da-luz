import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/componentes/aviso_de_alerta.dart';
import 'package:rota_da_luz/componentes/botao_voltar.dart';
import 'package:rota_da_luz/componentes/cartao_de_apoio.dart';
import 'package:rota_da_luz/componentes/distancia.dart';
import 'package:rota_da_luz/navegacao/casca_com_abas.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/telas/abas/tela_caminho.dart';
import 'package:rota_da_luz/telas/abas/tela_mapa.dart';
import 'package:rota_da_luz/telas/caminho/tela_etapa.dart';
import 'package:rota_da_luz/telas/carimbos/tela_chegada.dart';
import 'package:rota_da_luz/telas/caminho/tela_etapas.dart';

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

  // Tela alta para ver a lista inteira sem rolar (o ListView só monta o que
  // aparece).
  const alta = Size(390, 1400);

  Future<void> tocar(WidgetTester tester, Finder alvo) async {
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  group('formatarKm', () {
    test('usa vírgula e tira o ,0', () {
      expect(formatarKm(12.4), '12,4 km');
      expect(formatarKm(27), '27 km');
      expect(formatarKm(0.6), '0,6 km');
      expect(formatarKm(14.6, comUnidade: false), '14,6');
    });
  });

  group('Caminho de dia', () {
    testWidgets('mostra etapa, próximo ponto, apoios e alerta', (tester) async {
      await abrir(tester, Rotas.caminho, tamanho: alta);

      expect(find.text('Etapa 4 de 7'), findsOneWidget);
      expect(find.text('Sem sinal · salvo'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Paraibuna até Redenção da Serra'),
        findsOneWidget,
      );
      expect(find.text('34 °C'), findsOneWidget);
      expect(find.text('Anoitece 18:12'), findsOneWidget);
      expect(find.text('PRÓXIMO PONTO'), findsOneWidget);
      expect(find.text('Redenção da Serra'), findsOneWidget);
      expect(find.text('12,4 km'), findsWidgets);
      expect(find.text('14,6 de 27 km feitos'), findsOneWidget);
      expect(find.byType(CartaoDeApoio), findsNWidgets(3));
      expect(find.text('Água'), findsOneWidget);
      expect(find.text('Comida'), findsOneWidget);
      expect(find.text('Pouso'), findsOneWidget);
      expect(find.byType(AvisoDeAlerta), findsOneWidget);
      expect(find.text('Trecho de rodovia em 2,3 km'), findsOneWidget);
      expect(find.text('Lanterna'), findsNothing);
    });

    testWidgets('"Etapa 4 de 7" abre a lista e a etapa de hoje', (
      tester,
    ) async {
      await abrir(tester, Rotas.caminho);

      await tocar(tester, find.text('Etapa 4 de 7'));
      expect(find.byType(TelaEtapas), findsOneWidget);
      // Continua dentro das abas.
      expect(find.byType(BarraDeAbas), findsOneWidget);

      await tocar(tester, find.byKey(const ValueKey('etapa-4')));
      expect(find.byType(TelaEtapa), findsOneWidget);
      expect(find.text('ETAPA 4 DE 7'), findsOneWidget);
      expect(find.text('Hoje'), findsOneWidget);

      await tocar(tester, find.byType(BotaoVoltar));
      expect(find.byType(TelaEtapas), findsOneWidget);
    });

    testWidgets('"Ver no mapa" vai para a aba Mapa', (tester) async {
      await abrir(tester, Rotas.caminho);

      await tocar(tester, find.text('Ver no mapa ›'));
      expect(find.byType(TelaMapa), findsOneWidget);
    });

    testWidgets('cabe em celular pequeno sem estourar', (tester) async {
      await abrir(tester, Rotas.caminho, tamanho: const Size(320, 640));
      expect(tester.takeException(), isNull);
    });
  });

  group('Caminho à noite', () {
    testWidgets('mostra lanterna, pouso, abrigo e alerta da noite', (
      tester,
    ) async {
      await abrir(tester, Rotas.caminho, modo: ThemeMode.dark, tamanho: alta);

      expect(find.text('Noite · 19:05'), findsOneWidget);
      expect(find.text('Lanterna'), findsOneWidget);
      expect(find.text('1,8 km'), findsWidgets);
      expect(find.text('25,2 de 27 km feitos'), findsOneWidget);
      expect(find.text('Ponto de apoio'), findsOneWidget);
      expect(find.byType(CartaoDeApoio), findsNWidgets(2));
      expect(find.text('Escureceu: use a lanterna'), findsOneWidget);
      expect(find.text('34 °C'), findsNothing);
    });

    testWidgets('a lanterna avisa que ainda vai chegar', (tester) async {
      await abrir(tester, Rotas.caminho, modo: ThemeMode.dark);

      await tocar(tester, find.text('Lanterna'));
      expect(find.textContaining('próxima entrega'), findsOneWidget);
    });
  });

  group('Etapas', () {
    testWidgets('lista as 7 etapas com o total e o feito', (tester) async {
      await abrir(tester, Rotas.etapas, tamanho: alta);

      expect(find.text('Etapas'), findsOneWidget);
      expect(find.text('201 km · 7 dias'), findsOneWidget);
      expect(find.text('87 km feitos · faltam 114 km'), findsOneWidget);
      expect(find.byType(CartaoDaEtapa), findsNWidgets(7));
      expect(find.text('31 km · feita em 16/11'), findsOneWidget);
      expect(find.text('27 km · hoje · 54% feito'), findsOneWidget);
      expect(find.text('30 km · passa por Roseira'), findsOneWidget);
    });

    testWidgets('etapa futura também abre o detalhe', (tester) async {
      await abrir(tester, Rotas.etapas, tamanho: alta);

      await tocar(tester, find.byKey(const ValueKey('etapa-7')));
      expect(find.text('ETAPA 7 DE 7'), findsOneWidget);
      expect(find.text('Hoje'), findsNothing);
    });

    testWidgets('número de etapa que não existe volta para a lista', (
      tester,
    ) async {
      await abrir(tester, '/caminho/etapas/99');
      expect(find.byType(TelaEtapas), findsOneWidget);
    });
  });

  group('Etapa de hoje', () {
    testWidgets('mostra números, altimetria e o que vem à frente', (
      tester,
    ) async {
      await abrir(tester, Rotas.etapa(4), tamanho: alta);

      expect(find.text('27 km'), findsOneWidget);
      expect(find.text('≈ 7 h'), findsOneWidget);
      expect(find.text('+280 m'), findsOneWidget);
      expect(find.text('Altimetria'), findsOneWidget);
      expect(find.text('640 a 870 m'), findsOneWidget);
      expect(find.text('você · km 14,6'), findsOneWidget);
      expect(find.text('À FRENTE'), findsOneWidget);
      expect(find.text('km 15,8'), findsOneWidget);
      expect(find.text('Travessia de rodovia'), findsOneWidget);
      expect(find.text('Pouso e carimbo'), findsOneWidget);
      expect(find.textContaining('Pouca sombra'), findsOneWidget);
    });

    testWidgets('na última etapa, o atalho de teste abre a chegada', (
      tester,
    ) async {
      await abrir(tester, Rotas.etapa(7), tamanho: alta);

      await tocar(tester, find.text('Teste: simular chegada a Aparecida'));
      expect(find.byType(TelaChegada), findsOneWidget);
    });

    testWidgets('etapas do meio não têm o atalho de chegada', (tester) async {
      await abrir(tester, Rotas.etapa(4), tamanho: alta);
      expect(find.textContaining('simular chegada'), findsNothing);
    });

    testWidgets('monta também na paleta Noite', (tester) async {
      await abrir(tester, Rotas.etapa(4), modo: ThemeMode.dark);
      expect(find.byType(TelaEtapa), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('tocar de novo na aba Caminho volta ao começo da aba', (
    tester,
  ) async {
    await abrir(tester, Rotas.etapa(4));

    await tester.tap(find.byKey(const ValueKey('aba-Caminho')));
    await tester.pumpAndSettle();
    expect(find.byType(TelaCaminho), findsOneWidget);
    expect(find.byType(TelaEtapa), findsNothing);
  });
}
