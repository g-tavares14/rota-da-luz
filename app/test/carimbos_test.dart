import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/componentes/selo_de_carimbo.dart';
import 'package:rota_da_luz/dados/passaporte_exemplo.dart';
import 'package:rota_da_luz/navegacao/casca_com_abas.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/telas/abas/tela_caminho.dart';
import 'package:rota_da_luz/telas/abas/tela_carimbos.dart';
import 'package:rota_da_luz/telas/carimbos/tela_carimbo_recebido.dart';
import 'package:rota_da_luz/telas/carimbos/tela_certificado.dart';
import 'package:rota_da_luz/telas/carimbos/tela_chegada.dart';
import 'package:rota_da_luz/telas/carimbos/tela_ler_qr.dart';

import 'app_de_teste.dart';

void main() {
  Future<void> abrir(
    WidgetTester tester,
    String rota, {
    ThemeMode modo = ThemeMode.light,
    ClienteApi? api,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppDeTeste(localInicial: rota, modoTema: modo, api: api),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder alvo) async {
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  group('Aba Carimbos', () {
    testWidgets('mostra o passaporte com 4 de 9 e os 9 carimbos', (
      tester,
    ) async {
      await abrir(tester, Rotas.carimbos);

      expect(find.text('Carimbos'), findsWidgets);
      expect(find.text('4 de 9'), findsOneWidget);
      expect(find.text('Passaporte digital da Rota da Luz'), findsOneWidget);
      expect(
        find.text(
          '2 carimbos guardados no celular. Enviam sozinhos quando houver '
          'sinal.',
        ),
        findsOneWidget,
      );
      expect(find.byType(SeloDeCarimbo), findsNWidgets(9));
      expect(find.text('próximo'), findsOneWidget);
      expect(find.text('chegada'), findsOneWidget);
      expect(find.text('Carimbo não chegou? Ler QR'), findsOneWidget);
      expect(find.text('Ver modelo sem validade oficial'), findsOneWidget);
      expect(find.byType(BarraDeAbas), findsOneWidget);
    });

    testWidgets('o leitor de tela fala a situação de cada carimbo', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await abrir(tester, Rotas.carimbos);

      expect(
        find.bySemanticsLabel(
          'Paraibuna, carimbado em 18/11, guardado no celular',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Redenção da Serra, próximo carimbo'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Aparecida, chegada, ainda não carimbado'),
        findsOneWidget,
      );
      semantica.dispose();
    });

    testWidgets('tocar num carimbo recebido abre o carimbo', (tester) async {
      await abrir(tester, Rotas.carimbos);

      await tocar(tester, find.byKey(const ValueKey('selo-paraibuna')));
      expect(find.byType(TelaCarimboRecebido), findsOneWidget);
      expect(find.text('Você ganhou o carimbo de Paraibuna'), findsOneWidget);
      expect(find.byType(BarraDeAbas), findsNothing);
    });

    testWidgets('carimbo que ainda falta não abre nada', (tester) async {
      await abrir(tester, Rotas.carimbos);

      await tocar(tester, find.byKey(const ValueKey('selo-taubate')));
      expect(find.byType(TelaCarimbos), findsOneWidget);
      expect(find.byType(TelaCarimboRecebido), findsNothing);
    });

    testWidgets('o cartão do certificado abre o certificado com as abas', (
      tester,
    ) async {
      await abrir(tester, Rotas.carimbos);

      await tocar(tester, find.text('Ver modelo sem validade oficial'));
      expect(find.byType(TelaCertificado), findsOneWidget);
      expect(find.byType(BarraDeAbas), findsOneWidget);

      await tocar(tester, find.bySemanticsLabel('Voltar'));
      expect(find.byType(TelaCarimbos), findsOneWidget);
    });
  });

  group('Ler QR', () {
    testWidgets('abre em tela cheia por cima das abas e fecha', (tester) async {
      await abrir(tester, Rotas.carimbos);

      await tocar(tester, find.text('Carimbo não chegou? Ler QR'));
      expect(find.byType(TelaLerQr), findsOneWidget);
      expect(find.byType(BarraDeAbas), findsNothing);
      expect(find.text('Ler QR do painel'), findsOneWidget);
      expect(
        find.text('Use só se o carimbo automático não chegou.'),
        findsOneWidget,
      );
      expect(find.text('Ou encoste o celular no painel (NFC)'), findsOneWidget);

      await tocar(tester, find.bySemanticsLabel('Fechar'));
      expect(find.byType(TelaCarimbos), findsOneWidget);
    });

    testWidgets('a lanterna liga e desliga', (tester) async {
      await abrir(tester, Rotas.lerQr);

      expect(find.text('Lanterna'), findsOneWidget);
      await tocar(tester, find.byKey(const ValueKey('botao-lanterna')));
      expect(find.text('Lanterna ligada'), findsOneWidget);
      await tocar(tester, find.byKey(const ValueKey('botao-lanterna')));
      expect(find.text('Lanterna'), findsOneWidget);
    });

    testWidgets('digitar o código carimba a próxima cidade pelo QR', (
      tester,
    ) async {
      await abrir(tester, Rotas.carimbos);
      await tocar(tester, find.text('Carimbo não chegou? Ler QR'));

      await tocar(tester, find.text('Digitar código'));
      expect(find.text('Código do painel'), findsOneWidget);

      await tocar(tester, find.text('Confirmar'));
      expect(
        find.text('Digite o código que está embaixo do QR.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('campo-codigo-painel')),
        'rds-0418',
      );
      await tocar(tester, find.text('Confirmar'));

      expect(find.byType(TelaCarimboRecebido), findsOneWidget);
      expect(
        find.text('Você ganhou o carimbo de Redenção da Serra'),
        findsOneWidget,
      );
      expect(find.textContaining('confirmado pelo QR'), findsOneWidget);
      expect(find.text('5 de 9 cidades'), findsOneWidget);
    });

    testWidgets('cancelar não carimba nada', (tester) async {
      await abrir(tester, Rotas.lerQr);

      await tocar(tester, find.text('Digitar código'));
      await tocar(tester, find.text('Cancelar'));
      expect(find.byType(TelaLerQr), findsOneWidget);
      expect(find.byType(TelaCarimboRecebido), findsNothing);
    });
  });

  group('Carimbo recebido', () {
    testWidgets('mostra o carimbo, o GPS, o aviso e o progresso', (
      tester,
    ) async {
      await abrir(tester, Rotas.carimboDe('paraibuna'));

      expect(find.byType(SeloGrande), findsOneWidget);
      expect(find.text('ROTA DA LUZ'), findsOneWidget);
      expect(find.text('18 NOV 2026'), findsOneWidget);
      expect(find.textContaining('confirmado pelo GPS'), findsOneWidget);
      expect(
        find.text(
          'Salvo no celular. Vai para a associação quando houver sinal.',
        ),
        findsOneWidget,
      );
      expect(find.text('4 de 9 cidades'), findsOneWidget);
    });

    testWidgets('carimbo já enviado não mostra o aviso de sinal', (
      tester,
    ) async {
      await abrir(tester, Rotas.carimboDe('guararema'));

      expect(find.text('Você ganhou o carimbo de Guararema'), findsOneWidget);
      expect(find.textContaining('Salvo no celular'), findsNothing);
    });

    testWidgets('Continuar caminhada volta para a aba Caminho', (tester) async {
      await abrir(tester, Rotas.carimboDe('paraibuna'));

      await tocar(tester, find.text('Continuar caminhada'));
      expect(find.byType(TelaCaminho), findsOneWidget);
      expect(find.byType(BarraDeAbas), findsOneWidget);
    });

    testWidgets('endereço de cidade errada ou sem carimbo avisa', (
      tester,
    ) async {
      await abrir(tester, Rotas.carimboDe('lisboa'));
      expect(find.text('Carimbo não encontrado'), findsOneWidget);

      await tocar(tester, find.text('Ver meus carimbos'));
      expect(find.byType(TelaCarimbos), findsOneWidget);
    });

    testWidgets('cidade que ainda falta não aparece como ganha', (
      tester,
    ) async {
      await abrir(tester, Rotas.carimboDe('taubate'));
      expect(find.text('Taubaté ainda não foi carimbada'), findsOneWidget);
    });
  });

  group('Chegada', () {
    testWidgets('mostra a chegada e os passos até o certificado', (
      tester,
    ) async {
      await abrir(tester, Rotas.chegada);

      expect(find.text('SIMULAÇÃO · ETAPA 7'), findsOneWidget);
      expect(find.text('Você chegou a Aparecida!'), findsOneWidget);
      expect(find.text('201 km em 7 dias · 9 de 9 carimbos'), findsOneWidget);
      expect(find.byType(PassoDaLiberacao), findsNWidgets(4));
      expect(find.text('Carimbos enviados · 6 de 9'), findsOneWidget);
      expect(
        find.textContaining('Nada será salvo ou enviado nesta simulação.'),
        findsOneWidget,
      );
      expect(find.byType(BarraDeAbas), findsNothing);
    });

    testWidgets(
      'pedido simulado distingue falta de sinal, recebimento e revisão',
      (tester) async {
        final api = ClienteApi(
          clienteHttp: MockClient((_) async => fail('Prévia não usa rede.')),
        );
        addTearDown(api.fechar);
        await abrir(tester, Rotas.chegada, api: api);
        final botao = find.text('Pedir sem sinal');
        await tester.tap(botao);
        await tester.tap(botao);
        await tester.pumpAndSettle();
        expect(find.text('Pedido guardado no celular'), findsOneWidget);
        expect(find.text('Carimbos enviados · 6 de 9'), findsOneWidget);
        expect(
          find.textContaining('Não é preciso pedir de novo.'),
          findsOneWidget,
        );
        expect(botao, findsNothing);

        await tocar(tester, find.text('Simular volta do sinal'));
        expect(find.text('Pedido recebido'), findsOneWidget);
        expect(find.text('Carimbos enviados · 9 de 9'), findsOneWidget);
        expect(
          find.textContaining('O certificado ainda não foi liberado.'),
          findsOneWidget,
        );
        expect(find.byType(TelaCertificado), findsNothing);

        await tocar(tester, find.text('Simular revisão'));
        expect(find.text('Pedido em revisão'), findsOneWidget);
        expect(find.byIcon(Icons.schedule), findsOneWidget);
        expect(
          find.textContaining('Nada é recusado automaticamente.'),
          findsOneWidget,
        );
        expect(find.byType(TelaCertificado), findsNothing);

        await tocar(tester, find.text('Ver modelo'));
        expect(find.byType(TelaCertificado), findsOneWidget);
        expect(find.text('Sem validade oficial'), findsOneWidget);
        expect(find.byType(BarraDeAbas), findsOneWidget);
      },
    );

    testWidgets('sair da prévia descarta o pedido de exemplo', (tester) async {
      await abrir(tester, Rotas.chegada, modo: ThemeMode.dark);
      await tocar(tester, find.text('Pedir sem sinal'));
      expect(find.text('Pedido guardado no celular'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await abrir(tester, Rotas.chegada);
      expect(find.text('Pedir sem sinal'), findsOneWidget);
      expect(find.text('Pedido guardado no celular'), findsNothing);
    });
  });

  group('Certificado', () {
    testWidgets('mostra o certificado de exemplo', (tester) async {
      await abrir(tester, Rotas.certificado);

      expect(find.text('Exemplo de 22/11/2026'), findsOneWidget);
      expect(find.text('Certificado de peregrinação'), findsOneWidget);
      expect(find.text('Ana Paula Ribeiro'), findsOneWidget);
      expect(
        find.text(
          'percorreu a pé os 201 km entre Mogi das Cruzes e Aparecida, '
          'de 16 a 22 de novembro de 2026.',
        ),
        findsOneWidget,
      );
      expect(find.text('EXEMPLO-001'), findsOneWidget);
      expect(find.text('Sem validade oficial'), findsOneWidget);
    });

    testWidgets('PDF e compartilhar avisam que ainda não existem', (
      tester,
    ) async {
      await abrir(tester, Rotas.certificado);

      await tocar(tester, find.text('Baixar PDF'));
      expect(
        find.text('O PDF chega numa próxima versão do app.'),
        findsOneWidget,
      );

      await tocar(tester, find.text('Compartilhar'));
      expect(
        find.text('Compartilhar chega numa próxima versão do app.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('a paleta Noite monta todas as telas sem erro', (tester) async {
    for (final rota in [
      Rotas.carimbos,
      Rotas.lerQr,
      Rotas.carimboDe('paraibuna'),
      Rotas.chegada,
      Rotas.certificado,
    ]) {
      await abrir(tester, rota, modo: ThemeMode.dark);
      expect(tester.takeException(), isNull, reason: rota);
    }
  });

  group('Passaporte de exemplo', () {
    test('tem as 9 cidades na ordem da rota', () {
      expect(PassaporteExemplo.carimbos.map((c) => c.cidade), [
        'Mogi das Cruzes',
        'Guararema',
        'Santa Branca',
        'Paraibuna',
        'Redenção da Serra',
        'Taubaté',
        'Pindamonhangaba',
        'Roseira',
        'Aparecida',
      ]);
      expect(PassaporteExemplo.recebidos, 4);
      expect(PassaporteExemplo.guardadosNoCelular, 2);
    });

    test('carimbar a próxima cidade passa o "próximo" adiante', () {
      final depois = PassaporteExemplo.carimbar(
        'redencao-da-serra',
        quando: DateTime(2026, 11, 19, 10),
      );
      expect(contarRecebidos(depois), 5);
      final redencao = depois.firstWhere((c) => c.id == 'redencao-da-serra');
      expect(redencao.confirmacao, ConfirmacaoDoCarimbo.qr);
      expect(redencao.guardadoNoCelular, isTrue);
      expect(
        depois.firstWhere((c) => c.id == 'taubate').situacao,
        SituacaoDoCarimbo.proximo,
      );
      // O passaporte original não muda.
      expect(PassaporteExemplo.recebidos, 4);
    });

    test('formata as datas como no design', () {
      final d = DateTime(2026, 11, 18, 16, 42);
      expect(diaEMes(d), '18/11');
      expect(dataCompleta(d), '18/11/2026');
      expect(dataDoCarimbo(d), '18 NOV 2026');
      expect(quandoFoi(d, agora: DateTime(2026, 11, 18, 20)), 'Hoje, 16:42');
      expect(quandoFoi(d, agora: DateTime(2026, 11, 19, 8)), '18/11, 16:42');
      expect(
        periodo(DateTime(2026, 11, 16), DateTime(2026, 11, 22)),
        'de 16 a 22 de novembro de 2026',
      );
      expect(
        periodo(DateTime(2026, 11, 28), DateTime(2026, 12, 3)),
        'de 28 de novembro a 3 de dezembro de 2026',
      );
    });
  });
}
