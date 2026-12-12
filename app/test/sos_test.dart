import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/componentes/botao_voltar.dart';
import 'package:rota_da_luz/componentes/secao_recolhivel.dart';
import 'package:rota_da_luz/navegacao/casca_com_abas.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/telas/abas/tela_mapa.dart';
import 'package:rota_da_luz/telas/sos/tela_alerta_enviado.dart';
import 'package:rota_da_luz/telas/sos/tela_primeiros_socorros.dart';
import 'package:rota_da_luz/telas/sos/tela_sos.dart';
import 'package:rota_da_luz/telas/sos/tela_tudo_bem.dart';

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

  /// Abre a aba Mapa e toca no SOS da barra, como o peregrino faria.
  Future<void> abrirSosPelaBarra(WidgetTester tester) async {
    await abrir(tester, Rotas.mapa);
    await tester.tap(find.byType(BotaoSos));
    await tester.pumpAndSettle();
    expect(find.byType(TelaSos), findsOneWidget);
  }

  Future<void> segurar(WidgetTester tester, Duration tempo) async {
    final botao = find.byKey(const ValueKey('botao-segurar-sos'));
    final gesto = await tester.startGesture(tester.getCenter(botao));
    // O primeiro quadro liga a animação; o segundo avança o tempo.
    await tester.pump();
    await tester.pump(tempo);
    await gesto.up();
    await tester.pumpAndSettle();
  }

  /// Rola até o alvo aparecer (as listas só montam o que está perto da tela).
  Future<void> mostrar(WidgetTester tester, Finder alvo) async {
    if (alvo.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        alvo,
        200,
        scrollable: find.byType(Scrollable).first,
      );
    }
  }

  Future<void> tocar(WidgetTester tester, Finder alvo) async {
    await mostrar(tester, alvo);
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  group('Pedir ajuda', () {
    testWidgets('mostra o botão, para onde vai e os números', (tester) async {
      await abrir(tester, Rotas.sos);

      expect(find.text('Pedir ajuda'), findsOneWidget);
      expect(find.text('SOS'), findsOneWidget);
      expect(find.text('Segure 3 s'), findsOneWidget);
      expect(find.textContaining('Sem internet, vai por SMS'), findsOneWidget);
      expect(find.text('OU LIGUE DIRETO'), findsOneWidget);
      for (final numero in ['193', '192', '190']) {
        expect(find.text(numero), findsOneWidget, reason: numero);
      }
    });

    testWidgets('soltar antes de 3 segundos não envia nada', (tester) async {
      await abrirSosPelaBarra(tester);

      final botao = find.byKey(const ValueKey('botao-segurar-sos'));
      final gesto = await tester.startGesture(tester.getCenter(botao));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      expect(find.text('Segure… 2 s'), findsOneWidget);
      await gesto.up();
      await tester.pumpAndSettle();

      expect(find.byType(TelaSos), findsOneWidget);
      expect(find.byType(TelaAlertaEnviado), findsNothing);
      expect(find.text('Segure 3 s'), findsOneWidget);
    });

    testWidgets('segurar 3 segundos abre o alerta enviado', (tester) async {
      await abrirSosPelaBarra(tester);

      await segurar(tester, const Duration(milliseconds: 3100));
      expect(find.byType(TelaAlertaEnviado), findsOneWidget);
      expect(find.byType(TelaSos), findsNothing);
    });

    testWidgets('o X fecha e volta para a aba', (tester) async {
      await abrirSosPelaBarra(tester);

      await tester.tap(find.bySemanticsLabel('Fechar'));
      await tester.pumpAndSettle();
      expect(find.byType(TelaMapa), findsOneWidget);
    });

    testWidgets('sem discador, orienta a discar manualmente', (tester) async {
      await abrir(tester, Rotas.sos);

      final numeros = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (chamada) async {
          final args = chamada.arguments as Map<Object?, Object?>;
          numeros.add(args['url']! as String);
          return numeros.last != 'tel:193';
        },
      );
      for (final n in ['190', '192', '193']) {
        await tocar(tester, find.byKey(ValueKey('ligar-$n')));
        await tester.pumpAndSettle();
      }
      expect(numeros, ['tel:190', 'tel:192', 'tel:193']);
      expect(find.textContaining('Disque 193 (Bombeiros)'), findsOneWidget);
    });
  });

  group('Alerta enviado', () {
    testWidgets('mostra o que foi enviado e a posição para ditar', (
      tester,
    ) async {
      await abrir(tester, Rotas.alertaEnviado);

      expect(find.text('Alerta enviado'), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'^\d\d:\d\d · por SMS')),
        findsOneWidget,
      );
      expect(find.text('SMS com sua posição para Marcos'), findsOneWidget);
      expect(find.text('LEIA PARA O ATENDENTE'), findsOneWidget);
      expect(find.text('-23.3861, -45.6625'), findsOneWidget);
      await mostrar(tester, find.text('Primeiros socorros'));
      expect(find.text('Primeiros socorros'), findsOneWidget);
      expect(find.text('Cancelar alerta: estou bem'), findsOneWidget);
    });

    testWidgets('o voltar do celular não fecha o alerta', (tester) async {
      await abrirSosPelaBarra(tester);
      await segurar(tester, const Duration(milliseconds: 3100));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TelaAlertaEnviado), findsOneWidget);
    });

    testWidgets('cancelar o alerta volta para a aba de onde veio', (
      tester,
    ) async {
      await abrirSosPelaBarra(tester);
      await segurar(tester, const Duration(milliseconds: 3100));

      await tocar(tester, find.text('Cancelar alerta: estou bem'));
      expect(find.byType(TelaMapa), findsOneWidget);
      expect(find.byType(BarraDeAbas), findsOneWidget);
    });

    testWidgets('abre os primeiros socorros e volta', (tester) async {
      await abrir(tester, Rotas.mapa);
      await tester.tap(find.byType(BotaoSos));
      await tester.pumpAndSettle();
      await segurar(tester, const Duration(milliseconds: 3100));

      await tocar(tester, find.text('Primeiros socorros'));
      expect(find.byType(TelaPrimeirosSocorros), findsOneWidget);

      await tester.tap(find.byType(BotaoVoltar));
      await tester.pumpAndSettle();
      expect(find.byType(TelaAlertaEnviado), findsOneWidget);
    });
  });

  group('Primeiros socorros', () {
    bool aberta(WidgetTester tester, int i) => tester
        .widget<SecaoRecolhivel>(find.byKey(ValueKey('assunto-$i')))
        .aberta;

    testWidgets('abre na insolação, com o botão de ligar 192', (tester) async {
      await abrir(tester, Rotas.primeirosSocorros);

      expect(find.text('Funciona sem internet'), findsOneWidget);
      expect(aberta(tester, 0), isTrue);
      expect(
        find.text('Leve para a sombra e afrouxe a roupa.'),
        findsOneWidget,
      );
      expect(
        find.text('Confusão, vômito ou desmaio: ligue 192.'),
        findsOneWidget,
      );
      expect(find.text('Ligar 192 · SAMU'), findsOneWidget);
      for (final titulo in [
        'Bolhas nos pés',
        'Torção ou entorse',
        'Picada de cobra ou escorpião',
      ]) {
        await mostrar(tester, find.text(titulo));
        expect(find.text(titulo), findsOneWidget, reason: titulo);
      }
    });

    testWidgets('abre um assunto por vez', (tester) async {
      await abrir(tester, Rotas.primeirosSocorros);

      await tocar(tester, find.text('Torção ou entorse'));
      expect(aberta(tester, 2), isTrue);
      expect(
        find.text('Leve para a sombra e afrouxe a roupa.'),
        findsNothing,
        reason: 'a insolação fechou',
      );
      expect(find.text('Pare e não force o pé.'), findsOneWidget);
      expect(find.text('Ligar 193 · Bombeiros'), findsOneWidget);

      // Tocar de novo fecha.
      await tocar(tester, find.text('Torção ou entorse'));
      expect(aberta(tester, 2), isFalse);
      expect(find.text('Pare e não force o pé.'), findsNothing);
    });

    testWidgets('bolhas não têm botão de ligar', (tester) async {
      await abrir(tester, Rotas.primeirosSocorros);

      await tocar(tester, find.text('Bolhas nos pés'));
      expect(find.textContaining('procure um posto de saúde'), findsOneWidget);
      expect(find.textContaining('Ligar '), findsNothing);
    });
  });

  group('Tudo bem?', () {
    testWidgets('mostra a pergunta e a contagem correndo', (tester) async {
      await abrir(tester, Rotas.tudoBem);

      expect(find.text('Tudo bem,\nAna?'), findsOneWidget);
      expect(find.textContaining('há 2 horas'), findsOneWidget);
      expect(find.text('15:00'), findsOneWidget);

      await tester.pump(const Duration(seconds: 28));
      expect(find.text('14:32'), findsOneWidget);
      expect(find.textContaining('avisamos o Marcos'), findsOneWidget);
    });

    testWidgets('a contagem para em zero', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: TelaTudoBem(prazo: Duration(seconds: 2))),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('00:00'), findsOneWidget);
    });

    testWidgets('Estou bem fecha e confirma', (tester) async {
      await abrir(tester, Rotas.mapa);
      unawaited(tester.element(find.byType(TelaMapa)).push(Rotas.tudoBem));
      await tester.pumpAndSettle();
      expect(find.byType(TelaTudoBem), findsOneWidget);

      await tocar(tester, find.text('Estou bem'));
      expect(find.byType(TelaTudoBem), findsNothing);
      expect(find.byType(TelaMapa), findsOneWidget);
      expect(find.textContaining('Que bom!'), findsOneWidget);
    });

    testWidgets('Preciso de ajuda leva ao SOS', (tester) async {
      await abrir(tester, Rotas.tudoBem);

      await tocar(tester, find.text('Preciso de ajuda'));
      expect(find.byType(TelaSos), findsOneWidget);
      expect(find.byType(TelaTudoBem), findsNothing);
    });
  });

  testWidgets('a paleta Noite monta as quatro telas sem erro', (tester) async {
    for (final rota in [
      Rotas.sos,
      Rotas.alertaEnviado,
      Rotas.primeirosSocorros,
      Rotas.tudoBem,
    ]) {
      await abrir(tester, rota, modo: ThemeMode.dark);
      expect(tester.takeException(), isNull, reason: rota);
    }
  });
}
