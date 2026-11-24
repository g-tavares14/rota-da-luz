import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/componentes/avatar_de_iniciais.dart';
import 'package:rota_da_luz/componentes/botao_voltar.dart';
import 'package:rota_da_luz/componentes/cartao_de_aviso.dart';
import 'package:rota_da_luz/componentes/interruptor_com_texto.dart';
import 'package:rota_da_luz/modelos/aviso.dart';
import 'package:rota_da_luz/navegacao/casca_com_abas.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/telas/abas/tela_caminho.dart';
import 'package:rota_da_luz/telas/avisos/tela_avisos.dart';

void main() {
  Future<void> abrir(
    WidgetTester tester,
    String rota, {
    ThemeMode modo = ThemeMode.light,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RotaDaLuzApp(localInicial: rota, modoTema: modo));
    await tester.pumpAndSettle();
  }

  // A lista só monta o que aparece na tela, então rola até o alvo.
  Future<void> tocar(WidgetTester tester, Finder alvo) async {
    await tester.scrollUntilVisible(
      alvo,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  group('Perfil', () {
    testWidgets('mostra o peregrino, a segurança e os ajustes do design', (
      tester,
    ) async {
      // Tela alta: a fonte dos testes é mais larga que a do app e quebra
      // mais linhas, então a tela de 844 não mostraria tudo de uma vez.
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const RotaDaLuzApp(localInicial: Rotas.perfil));
      await tester.pumpAndSettle();

      expect(find.text('AR'), findsOneWidget);
      expect(find.text('Ana Paula Ribeiro'), findsOneWidget);
      expect(find.text('A pé · etapa 4 de 7'), findsOneWidget);
      expect(find.text('Editar'), findsOneWidget);
      for (final texto in [
        'SEGURANÇA',
        'Contato de emergência',
        'Marcos · (12) 99876-5432',
        'Saúde (opcional)',
        'LEITURA NO SOL',
        'Sol',
        'Noite',
        'Auto',
        'Tamanho do texto',
        'Grande',
        'CELULAR',
        'Economia de bateria',
        'Sim',
        'Pacote offline',
        '182 MB · baixado em 15/11',
        'Atualizar',
      ]) {
        expect(find.text(texto), findsOneWidget, reason: texto);
      }
      expect(find.byType(BarraDeAbas), findsOneWidget);
    });

    testWidgets('a opção de leitura escolhida ganha o ✓', (tester) async {
      await abrir(tester, Rotas.perfil);
      final sol = find.byKey(const ValueKey('segmento-Sol'));
      final noite = find.byKey(const ValueKey('segmento-Noite'));

      expect(
        find.descendant(of: sol, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      await tocar(tester, noite);
      expect(
        find.descendant(of: noite, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sol, matching: find.byIcon(Icons.check)),
        findsNothing,
      );
      expect(tester.getSemantics(noite), isSemantics(isSelected: true));
    });

    testWidgets('A− e A+ mudam o tamanho e param nas pontas', (tester) async {
      await abrir(tester, Rotas.perfil);
      final menos = find.text('A−');
      final mais = find.text('A+');

      await tocar(tester, mais);
      expect(find.text('Muito grande'), findsOneWidget);
      await tocar(tester, mais);
      expect(find.text('Muito grande'), findsOneWidget);

      await tocar(tester, menos);
      await tocar(tester, menos);
      expect(find.text('Normal'), findsOneWidget);
      await tocar(tester, menos);
      expect(find.text('Normal'), findsOneWidget);
    });

    testWidgets('a economia de bateria liga e desliga com Sim/Não', (
      tester,
    ) async {
      await abrir(tester, Rotas.perfil);

      await tocar(tester, find.byType(InterruptorComTexto));
      expect(find.text('Não'), findsOneWidget);
      expect(find.text('Sim'), findsNothing);
      expect(
        tester.getSemantics(find.byType(InterruptorComTexto)),
        isSemantics(label: 'Economia de bateria', isToggled: false),
      );
      await tocar(tester, find.byType(InterruptorComTexto));
      expect(find.text('Sim'), findsOneWidget);
    });

    testWidgets('o que ainda não existe avisa em vez de não fazer nada', (
      tester,
    ) async {
      await abrir(tester, Rotas.perfil);

      await tocar(tester, find.text('Atualizar'));
      expect(
        find.text('Atualizar o pacote offline vem numa próxima versão.'),
        findsOneWidget,
      );
    });

    testWidgets('funciona na paleta Noite', (tester) async {
      await abrir(tester, Rotas.perfil, modo: ThemeMode.dark);
      expect(find.text('Ana Paula Ribeiro'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Avisos', () {
    testWidgets('abre dentro da aba Caminho e volta para ela', (tester) async {
      await abrir(tester, Rotas.avisos);

      expect(find.byType(TelaAvisos), findsOneWidget);
      expect(find.text('Avisos'), findsOneWidget);
      expect(
        find.text('Chegam quando há sinal e ficam salvos no celular.'),
        findsOneWidget,
      );
      expect(find.byType(BarraDeAbas), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const ValueKey('aba-Caminho'))),
        isSemantics(isSelected: true),
      );

      await tocar(tester, find.byType(BotaoVoltar));
      expect(find.byType(TelaCaminho), findsOneWidget);
    });

    testWidgets('lista os avisos do design, o urgente primeiro', (
      tester,
    ) async {
      // Tela alta para ver a lista inteira e comparar a ordem.
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const RotaDaLuzApp(localInicial: Rotas.avisos));
      await tester.pumpAndSettle();

      const titulos = [
        'Rodovia em 2,3 km',
        'Calor forte: até 34 °C',
        'Anoitece às 18:12',
        'Desvio na etapa 6',
      ];
      const rodapes = [
        'Automático · agora',
        'Associação · 07:10',
        'Automático · 11:30',
        'Associação · ontem',
      ];
      expect(find.byType(CartaoDeAviso), findsNWidgets(4));
      var anterior = 0.0;
      for (final (i, titulo) in titulos.indexed) {
        expect(find.text(titulo), findsOneWidget, reason: titulo);
        expect(find.text(rodapes[i]), findsOneWidget, reason: rodapes[i]);
        final y = tester.getTopLeft(find.text(titulo)).dy;
        expect(y, greaterThan(anterior), reason: titulo);
        anterior = y;
      }
    });

    testWidgets('sem avisos mostra uma frase em vez da lista vazia', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: TelaAvisos(avisos: const [])));

      expect(find.text('Nenhum aviso por enquanto.'), findsOneWidget);
      expect(find.byType(CartaoDeAviso), findsNothing);
    });

    testWidgets('funciona na paleta Noite', (tester) async {
      await abrir(tester, Rotas.avisos, modo: ThemeMode.dark);
      expect(find.text('Rodovia em 2,3 km'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Regras', () {
    final agora = DateTime(2027, 7, 14, 13, 0);

    test('iniciais pegam o primeiro e o último nome', () {
      expect(iniciais('Ana Paula Ribeiro'), 'AR');
      expect(iniciais('  marcos  '), 'M');
      expect(iniciais('Élio da Silva'), 'ÉS');
      expect(iniciais(''), '');
    });

    test('quando o aviso aconteceu', () {
      expect(quandoAconteceu(agora, agora), 'agora');
      expect(
        quandoAconteceu(agora.subtract(const Duration(seconds: 30)), agora),
        'agora',
      );
      expect(quandoAconteceu(DateTime(2027, 7, 14, 7, 5), agora), '07:05');
      expect(quandoAconteceu(DateTime(2027, 7, 13, 23, 59), agora), 'ontem');
      expect(quandoAconteceu(DateTime(2027, 7, 2, 9), agora), '02/07');
    });

    test('ordena por nível e, no mesmo nível, o mais novo primeiro', () {
      Aviso aviso(NivelDeAviso nivel, int hora) => Aviso(
        tipo: TipoDeAviso.geral,
        nivel: nivel,
        titulo: '$nivel $hora',
        texto: '',
        origem: OrigemDoAviso.automatico,
        momento: DateTime(2027, 7, 14, hora),
      );
      final ordem = ordenarAvisos([
        aviso(NivelDeAviso.informativo, 8),
        aviso(NivelDeAviso.urgente, 9),
        aviso(NivelDeAviso.informativo, 11),
        aviso(NivelDeAviso.atencao, 7),
      ]).map((a) => a.titulo);
      expect(ordem, [
        'NivelDeAviso.urgente 9',
        'NivelDeAviso.atencao 7',
        'NivelDeAviso.informativo 11',
        'NivelDeAviso.informativo 8',
      ]);
    });
  });
}
