import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/componentes/aviso_de_alerta.dart';
import 'package:rota_da_luz/componentes/opcao_em_cartao.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/telas/entrada/tela_cadastro.dart';
import 'package:rota_da_luz/telas/entrada/tela_codigo.dart';
import 'package:rota_da_luz/telas/entrada/tela_entrar.dart';
import 'package:rota_da_luz/telas/entrada/tela_permissoes.dart';

http.Response _jsonResposta(int status, Map<String, Object?> corpo) =>
    http.Response(
      jsonEncode(corpo),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, Object?> _verificacaoOk({
  String canal = 'sms',
  String mascarado = '(12) 9****-4567',
  Duration espera = const Duration(seconds: 60),
}) {
  final agora = DateTime.now().toUtc();
  return {
    'id': '0b8e7c1e-4d3a-4f6b-9a2c-1d2e3f4a5b6c',
    'channel': canal,
    'masked_destination': mascarado,
    'expires_at': agora.add(const Duration(minutes: 10)).toIso8601String(),
    'resend_at': agora.add(espera).toIso8601String(),
  };
}

void main() {
  ClienteApi criarApi(MockClientHandler responder) {
    final cliente = ClienteApi(
      endereco: Uri.parse('http://teste.local'),
      clienteHttp: MockClient(responder),
    );
    addTearDown(cliente.fechar);
    return cliente;
  }

  Future<void> abrir(
    WidgetTester tester,
    String rota, {
    ClienteApi? api,
    ThemeMode modoTema = ThemeMode.light,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RotaDaLuzApp(localInicial: rota, api: api, modoTema: modoTema),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder alvo) async {
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  group('Entrar', () {
    testWidgets('mostra o celular, o aviso de internet e os termos', (
      tester,
    ) async {
      await abrir(tester, Rotas.entrar);

      expect(find.text('Entre com seu celular'), findsOneWidget);
      expect(find.text('+55'), findsOneWidget);
      expect(find.text('Receber código por SMS'), findsOneWidget);
      expect(
        find.textContaining('Só este passo precisa de internet'),
        findsOneWidget,
      );
      expect(find.textContaining('Termos de uso'), findsOneWidget);
    });

    testWidgets('valida número e DDD antes de chamar a API', (tester) async {
      var chamouApi = false;
      final api = criarApi((_) async {
        chamouApi = true;
        return _jsonResposta(201, _verificacaoOk());
      });
      await abrir(tester, Rotas.entrar, api: api);

      await tocar(tester, find.text('Receber código por SMS'));
      expect(
        find.text('Digite o número do seu celular com o DDD.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '129',
      );
      await tocar(tester, find.text('Receber código por SMS'));
      expect(
        find.text('Confira o número: o DDD e mais 9 números, começando com 9.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '20991234567',
      );
      await tocar(tester, find.text('Receber código por SMS'));
      expect(
        find.text('Este DDD não existe. Confira os 2 primeiros números.'),
        findsOneWidget,
      );
      expect(chamouApi, isFalse);
    });

    testWidgets('formata o número, chama a API e segue para o código', (
      tester,
    ) async {
      Map<String, Object?>? enviado;
      final api = criarApi((pedido) async {
        expect(pedido.method, 'POST');
        expect(pedido.url.path, '/v1/verifications');
        enviado = jsonDecode(pedido.body) as Map<String, Object?>;
        return _jsonResposta(
          201,
          _verificacaoOk(espera: const Duration(seconds: 42)),
        );
      });
      await abrir(tester, Rotas.entrar, api: api);

      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '12991234567',
      );
      await tester.pump();
      expect(find.text('(12) 99123-4567'), findsOneWidget);

      await tocar(tester, find.text('Receber código por SMS'));
      expect(enviado, {
        'channel': 'sms',
        'destination': '(12) 99123-4567',
        'purpose': 'app_login',
      });
      expect(find.byType(TelaCodigo), findsOneWidget);
      expect(
        find.text('Enviamos 6 números por SMS para (12)\u{00A0}9****-4567.'),
        findsOneWidget,
      );
      expect(find.textContaining('0:42'), findsOneWidget);
    });

    testWidgets('troca para e-mail e volta para celular', (tester) async {
      await abrir(tester, Rotas.entrar);

      await tocar(tester, find.text('Prefiro usar e-mail'));
      expect(find.text('Entre com seu e-mail'), findsOneWidget);
      expect(find.text('Receber código por e-mail'), findsOneWidget);
      expect(find.byKey(const ValueKey('campo-celular')), findsNothing);

      await tester.enterText(find.byKey(const ValueKey('campo-email')), 'ana@');
      await tocar(tester, find.text('Receber código por e-mail'));
      expect(
        find.text('Confira o e-mail, ex.: nome@email.com'),
        findsOneWidget,
      );

      await tocar(tester, find.text('Prefiro usar celular'));
      expect(find.text('Entre com seu celular'), findsOneWidget);
    });

    testWidgets('mostra estado de envio e evita pedido duplicado', (
      tester,
    ) async {
      final resposta = Completer<http.Response>();
      var chamadas = 0;
      final api = criarApi((_) {
        chamadas++;
        return resposta.future;
      });
      await abrir(tester, Rotas.entrar, api: api);

      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '12991234567',
      );
      await tester.tap(find.text('Receber código por SMS'));
      await tester.pump();

      expect(find.text('Enviando código...'), findsOneWidget);
      final botao = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(botao.onPressed, isNull);
      final trocar = tester.widget<TextButton>(find.byType(TextButton));
      expect(trocar.onPressed, isNull);
      // O campo fica só para leitura, sem perder o foco.
      final campo = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const ValueKey('campo-celular')),
          matching: find.byType(TextField),
        ),
      );
      expect(campo.readOnly, isTrue);
      expect(campo.enabled, isNot(false));

      await tester.tap(find.text('Enviando código...'), warnIfMissed: false);
      await tester.pump();
      expect(chamadas, 1);

      resposta.complete(_jsonResposta(201, _verificacaoOk()));
      await tester.pumpAndSettle();
      expect(find.byType(TelaCodigo), findsOneWidget);
    });

    testWidgets(
      'pedir de novo o mesmo número antes de 60 s volta para o código',
      (tester) async {
        var chamadas = 0;
        final api = criarApi((_) async {
          chamadas++;
          if (chamadas == 1) return _jsonResposta(201, _verificacaoOk());
          return _jsonResposta(429, {
            'error': 'resend_too_soon',
            'message': 'Espere 0:42 para pedir outro código.',
            'resend_at': DateTime.now()
                .toUtc()
                .add(const Duration(seconds: 42))
                .toIso8601String(),
          });
        });
        await abrir(tester, Rotas.entrar, api: api);

        await tester.enterText(
          find.byKey(const ValueKey('campo-celular')),
          '12991234567',
        );
        await tocar(tester, find.text('Receber código por SMS'));
        expect(find.byType(TelaCodigo), findsOneWidget);
        await tocar(tester, find.text('Trocar número'));
        expect(find.byType(TelaEntrar), findsOneWidget);

        await tocar(tester, find.text('Receber código por SMS'));
        expect(chamadas, 2);
        expect(find.byType(TelaCodigo), findsOneWidget);
        expect(
          find.text('Enviamos 6 números por SMS para (12)\u{00A0}9****-4567.'),
          findsOneWidget,
        );
        expect(find.textContaining('0:42'), findsOneWidget);
      },
    );

    testWidgets('com outro número, o 429 aparece no alerta', (tester) async {
      var chamadas = 0;
      final api = criarApi((_) async {
        chamadas++;
        if (chamadas == 1) return _jsonResposta(201, _verificacaoOk());
        return _jsonResposta(429, {
          'error': 'resend_too_soon',
          'message': 'Espere 0:42 para pedir outro código.',
        });
      });
      await abrir(tester, Rotas.entrar, api: api);

      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '12991234567',
      );
      await tocar(tester, find.text('Receber código por SMS'));
      await tocar(tester, find.text('Trocar número'));
      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '12991230000',
      );
      await tocar(tester, find.text('Receber código por SMS'));

      expect(find.byType(TelaEntrar), findsOneWidget);
      expect(find.text('Espere 0:42 para pedir outro código.'), findsOneWidget);
    });

    testWidgets('erro de validação da API aparece no campo e some ao editar', (
      tester,
    ) async {
      final api = criarApi((_) async {
        return _jsonResposta(422, {
          'error': 'invalid_email',
          'message': 'Confira o e-mail, ex.: nome@email.com',
        });
      });
      await abrir(tester, Rotas.entrar, api: api);

      await tocar(tester, find.text('Prefiro usar e-mail'));
      await tester.enterText(
        find.byKey(const ValueKey('campo-email')),
        'ana@dominio.1',
      );
      await tocar(tester, find.text('Receber código por e-mail'));

      expect(find.byType(TelaEntrar), findsOneWidget);
      expect(
        find.text('Confira o e-mail, ex.: nome@email.com'),
        findsOneWidget,
      );
      expect(find.byType(AvisoDeAlerta), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('campo-email')),
        'ana@dominio.com',
      );
      await tester.pump();
      expect(find.text('Confira o e-mail, ex.: nome@email.com'), findsNothing);
    });

    testWidgets('erros 429 e 503 da API aparecem no alerta', (tester) async {
      var responder = () => _jsonResposta(503, {
        'error': 'send_failed',
        'message':
            'Não conseguimos enviar o código agora. '
            'Tente de novo ou use o e-mail.',
      });
      final api = criarApi((_) async => responder());
      await abrir(tester, Rotas.entrar, api: api);

      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '12991234567',
      );
      await tocar(tester, find.text('Receber código por SMS'));

      expect(find.byType(AvisoDeAlerta), findsOneWidget);
      expect(
        find.text(
          'Não conseguimos enviar o código agora. '
          'Tente de novo ou use o e-mail.',
        ),
        findsOneWidget,
      );

      responder = () => _jsonResposta(429, {
        'error': 'resend_too_soon',
        'message': 'Espere 0:42 para pedir outro código.',
        'resend_at': DateTime.now()
            .toUtc()
            .add(const Duration(seconds: 42))
            .toIso8601String(),
      });
      await tocar(tester, find.text('Receber código por SMS'));
      expect(find.text('Espere 0:42 para pedir outro código.'), findsOneWidget);

      // Trocar para e-mail limpa o alerta do SMS.
      await tocar(tester, find.text('Prefiro usar e-mail'));
      expect(find.byType(AvisoDeAlerta), findsNothing);
    });

    testWidgets('falha de conexão mostra mensagem sem internet no alerta', (
      tester,
    ) async {
      final api = criarApi((_) async {
        throw http.ClientException('sem rede');
      });
      await abrir(tester, Rotas.entrar, api: api, modoTema: ThemeMode.dark);

      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '12991234567',
      );
      await tocar(tester, find.text('Receber código por SMS'));

      expect(find.byType(AvisoDeAlerta), findsOneWidget);
      expect(
        find.text('Sem internet agora. Tente de novo quando tiver sinal.'),
        findsOneWidget,
      );
    });
  });

  group('Cadastro', () {
    testWidgets('mostra o passo 1 de 3 e os campos do design', (tester) async {
      await abrir(tester, Rotas.cadastro);

      expect(find.text('PASSO 1 DE 3'), findsOneWidget);
      expect(find.text('Seus dados'), findsOneWidget);
      for (final rotulo in [
        'Nome completo',
        'CPF ou passaporte',
        'Contato de emergência',
        'Como você vai fazer a rota?',
      ]) {
        expect(find.text(rotulo), findsOneWidget, reason: rotulo);
      }
    });

    testWidgets('aponta o que falta preencher', (tester) async {
      await abrir(tester, Rotas.cadastro);

      await tocar(tester, find.text('Continuar'));
      await tester.dragUntilVisible(
        find.text('Escreva o nome completo, como vai sair no certificado.'),
        find.byType(SingleChildScrollView),
        const Offset(0, 200),
      );
      expect(
        find.text('Escreva o nome completo, como vai sair no certificado.'),
        findsOneWidget,
      );
      expect(
        find.text('Digite o seu CPF ou o número do passaporte.'),
        findsOneWidget,
      );
      expect(find.byType(TelaCadastro), findsOneWidget);
    });

    testWidgets('escolhe de bike no lugar de a pé', (tester) async {
      await abrir(tester, Rotas.cadastro);

      OpcaoEmCartao opcao(String chave) =>
          tester.widget<OpcaoEmCartao>(find.byKey(ValueKey(chave)));
      expect(opcao('opcao-a-pe').selecionada, isTrue);
      expect(opcao('opcao-de-bike').selecionada, isFalse);

      await tocar(tester, find.byKey(const ValueKey('opcao-de-bike')));
      expect(opcao('opcao-a-pe').selecionada, isFalse);
      expect(opcao('opcao-de-bike').selecionada, isTrue);
    });

    testWidgets('com tudo preenchido segue para as permissões', (tester) async {
      await abrir(tester, Rotas.cadastro);

      final campos = {
        'campo-nome': 'Ana Paula Ribeiro',
        'campo-documento': '12345678909',
        'campo-contato-nome': 'Marcos Ribeiro (irmão)',
        'campo-contato-telefone': '12998765432',
      };
      for (final MapEntry(key: chave, value: texto) in campos.entries) {
        final campo = find.byKey(ValueKey(chave));
        await tester.ensureVisible(campo);
        await tester.enterText(campo, texto);
      }
      await tester.pump();
      expect(find.text('123.456.789-09'), findsOneWidget);

      await tocar(tester, find.text('Continuar'));
      expect(find.byType(TelaPermissoes), findsOneWidget);
    });
  });
}
