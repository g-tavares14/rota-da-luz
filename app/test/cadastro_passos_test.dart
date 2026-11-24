import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/componentes/caixa_de_marcar.dart';
import 'package:rota_da_luz/componentes/cartao_de_permissao.dart';
import 'package:rota_da_luz/componentes/item_com_estado.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/telas/abas/tela_caminho.dart';
import 'package:rota_da_luz/telas/entrada/tela_cadastro.dart';
import 'package:rota_da_luz/telas/entrada/tela_largada.dart';
import 'package:rota_da_luz/telas/entrada/tela_pacote.dart';
import 'package:rota_da_luz/telas/entrada/tela_permissoes.dart';
import 'package:rota_da_luz/tema/tema.dart';

void main() {
  void usarTelaDeReferencia(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> abrir(WidgetTester tester, String rota) async {
    usarTelaDeReferencia(tester);
    await tester.pumpWidget(RotaDaLuzApp(localInicial: rota));
    await tester.pumpAndSettle();
  }

  /// Monta uma tela solta, com o tema do app, sem o roteador.
  Future<void> montar(
    WidgetTester tester,
    Widget tela, {
    ThemeData? tema,
  }) async {
    usarTelaDeReferencia(tester);
    await tester.pumpWidget(
      MaterialApp(theme: tema ?? TemaRota.sol, home: tela),
    );
  }

  Future<void> tocar(WidgetTester tester, Finder alvo) async {
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  group('Permissões', () {
    testWidgets('mostra o passo 2 de 3 e as três permissões', (tester) async {
      await abrir(tester, Rotas.permissoes);

      expect(find.text('PASSO 2 DE 3'), findsOneWidget);
      expect(find.text('Permita para o app cuidar de você'), findsOneWidget);
      for (final titulo in [
        'Localização o tempo todo',
        'Notificações',
        'Atividade física',
      ]) {
        expect(find.text(titulo), findsOneWidget, reason: titulo);
      }
      expect(find.text('Permitir'), findsNWidgets(3));
      expect(find.textContaining('Sua trilha GPS serve só'), findsOneWidget);
    });

    testWidgets('Permitir troca o botão por "Ativa"', (tester) async {
      await abrir(tester, Rotas.permissoes);

      final localizacao = find.byKey(const ValueKey('permissao-localizacao'));
      await tocar(
        tester,
        find.descendant(of: localizacao, matching: find.text('Permitir')),
      );

      expect(tester.widget<CartaoDePermissao>(localizacao).permitida, isTrue);
      expect(
        find.descendant(of: localizacao, matching: find.text('Ativa')),
        findsOneWidget,
      );
      expect(find.text('Permitir'), findsNWidgets(2));
    });

    testWidgets('o leitor de tela diz o que cada botão permite', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await abrir(tester, Rotas.permissoes);

      expect(find.bySemanticsLabel('Permitir Notificações'), findsOneWidget);
      semantica.dispose();
    });

    testWidgets('Continuar leva ao pacote offline', (tester) async {
      await abrir(tester, Rotas.permissoes);

      await tocar(tester, find.text('Continuar'));
      expect(find.byType(TelaPacote), findsOneWidget);
    });
  });

  group('Pacote offline', () {
    const duracao = Duration(seconds: 182);

    List<EstadoDoItem> estados(WidgetTester tester) => [
      for (var i = 0; i < partesDoPacote.length; i++)
        tester.widget<ItemComEstado>(find.byKey(ValueKey('parte-$i'))).estado,
    ];

    testWidgets('começa do zero, com tudo na fila', (tester) async {
      await montar(tester, const TelaPacote(duracao: duracao));

      expect(find.text('PASSO 3 DE 3'), findsOneWidget);
      expect(find.text('BAIXANDO O PACOTE'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('0 de 182 MB'), findsOneWidget);
      expect(estados(tester).first, EstadoDoItem.emAndamento);
      expect(estados(tester).skip(1), everyElement(EstadoDoItem.pendente));
    });

    testWidgets('no meio, marca o que já baixou e o que está baixando', (
      tester,
    ) async {
      await montar(tester, const TelaPacote(duracao: duracao));
      // 68% de 182 s.
      await tester.pump(const Duration(milliseconds: 123760));

      expect(find.text('68%'), findsOneWidget);
      expect(find.text('123 de 182 MB'), findsOneWidget);
      expect(find.text('≈ 1 min no Wi-Fi'), findsOneWidget);
      expect(estados(tester), [
        EstadoDoItem.pronto,
        EstadoDoItem.pronto,
        EstadoDoItem.emAndamento,
        EstadoDoItem.pendente,
      ]);
      expect(find.text('baixando agora'), findsOneWidget);
      expect(find.text('Não saia do Wi-Fi até chegar a 100%.'), findsOneWidget);
    });

    testWidgets('ao chegar a 100%, avisa que pode sair do Wi-Fi', (
      tester,
    ) async {
      await montar(tester, const TelaPacote(duracao: duracao));
      await tester.pumpAndSettle();

      expect(find.text('PACOTE BAIXADO'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('182 MB'), findsOneWidget);
      expect(estados(tester), everyElement(EstadoDoItem.pronto));
      expect(find.text('Pronto. Pode sair do Wi-Fi.'), findsOneWidget);
    });

    testWidgets('"Baixar só no Wi-Fi" começa marcado e desmarca', (
      tester,
    ) async {
      await montar(tester, const TelaPacote(duracao: duracao));
      CaixaDeMarcar caixa() =>
          tester.widget(find.byKey(const ValueKey('so-no-wifi')));

      expect(caixa().marcada, isTrue);
      await tester.ensureVisible(find.byKey(const ValueKey('so-no-wifi')));
      await tester.tap(find.byKey(const ValueKey('so-no-wifi')));
      await tester.pump();
      expect(caixa().marcada, isFalse);
    });

    test('tempo restante em minutos', () {
      expect(tempoRestante(58), '≈ 1 min no Wi-Fi');
      expect(tempoRestante(20), 'menos de 1 min no Wi-Fi');
      expect(tempoRestante(300), '≈ 5 min no Wi-Fi');
      expect(tempoRestante(0), 'tudo no celular');
    });

    testWidgets('Continuar leva à largada', (tester) async {
      await abrir(tester, Rotas.pacote);

      await tocar(tester, find.text('Continuar'));
      expect(find.byType(TelaLargada), findsOneWidget);
    });
  });

  group('Largada', () {
    testWidgets('mostra o ponto de largada e o que acontece ao iniciar', (
      tester,
    ) async {
      await abrir(tester, Rotas.largada);

      expect(find.text('Tudo pronto, Ana!'), findsOneWidget);
      expect(find.text('PONTO DE LARGADA'), findsOneWidget);
      expect(find.text('Estação Estudantes'), findsOneWidget);
      expect(find.text('Mogi das Cruzes · você está a 120 m'), findsOneWidget);
      expect(find.text('Ao tocar em Iniciar'), findsOneWidget);
      expect(find.textContaining('1º carimbo'), findsOneWidget);
      expect(find.text('Ver as etapas antes'), findsOneWidget);
    });

    testWidgets('Iniciar peregrinação abre o app nas abas', (tester) async {
      await abrir(tester, Rotas.largada);

      await tocar(tester, find.text('Iniciar peregrinação'));
      expect(find.byType(TelaCaminho), findsOneWidget);
    });

    testWidgets('Ver as etapas antes avisa que ainda não tem', (tester) async {
      await abrir(tester, Rotas.largada);

      await tocar(tester, find.text('Ver as etapas antes'));
      expect(find.text('A lista de etapas chega em breve.'), findsOneWidget);
    });
  });

  testWidgets('do cadastro à largada, passo a passo', (tester) async {
    await abrir(tester, Rotas.permissoes);
    await tocar(tester, find.text('Continuar'));
    await tocar(tester, find.text('Continuar'));
    expect(find.byType(TelaLargada), findsOneWidget);
    // A largada não tem voltar: o cadastro ficou para trás.
    expect(find.byType(BackButton), findsNothing);
    expect(find.byType(TelaCadastro), findsNothing);
  });

  testWidgets('as três telas também montam na paleta Noite', (tester) async {
    for (final tela in const [
      TelaPermissoes(jaPermitidas: {PermissaoDoApp.localizacao}),
      TelaPacote(duracao: Duration(seconds: 10)),
      TelaLargada(),
    ]) {
      await montar(tester, tela, tema: TemaRota.noite);
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull, reason: '${tela.runtimeType}');
    }
    // Termina o download simulado para não deixar timer pendente.
    await tester.pumpAndSettle();
  });
}
