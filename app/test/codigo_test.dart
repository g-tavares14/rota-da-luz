import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/api/falha_da_api.dart';
import 'package:rota_da_luz/api/verificacao_api.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/componentes/campo_de_codigo.dart';
import 'package:rota_da_luz/componentes/reenvio_de_codigo.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/credenciais.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/telas/abas/tela_caminho.dart';
import 'package:rota_da_luz/telas/entrada/tela_cadastro.dart';
import 'package:rota_da_luz/telas/entrada/tela_codigo.dart';
import 'package:rota_da_luz/telas/entrada/tela_entrar.dart';
import 'package:rota_da_luz/tema/tema.dart';

void main() {
  void usarTelaDeReferencia(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> abrir(
    WidgetTester tester,
    String rota, {
    ClienteApi? api,
  }) async {
    usarTelaDeReferencia(tester);
    await tester.pumpWidget(RotaDaLuzApp(localInicial: rota, api: api));
    await tester.pumpAndSettle();
  }

  /// Monta só a tela, para controlar a espera do reenvio.
  Future<void> abrirTela(WidgetTester tester, TelaCodigo tela) async {
    usarTelaDeReferencia(tester);
    await tester.pumpWidget(MaterialApp(theme: TemaRota.sol, home: tela));
    await tester.pump();
  }

  Future<void> tocar(WidgetTester tester, Finder alvo) async {
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  final campo = find.byKey(const ValueKey('campo-codigo'));

  CaixaDeDigito caixa(WidgetTester tester, int i) =>
      tester.widget<CaixaDeDigito>(find.byKey(ValueKey('caixa-codigo-$i')));

  group('Digite o código', () {
    testWidgets('mostra para onde o código foi e as 6 caixas', (tester) async {
      await abrir(tester, Rotas.codigoPara('(12) 99123-4567'));

      expect(find.text('Digite o código'), findsOneWidget);
      expect(
        find.text('Enviamos 6 números por SMS para (12)\u{00A0}99123-4567.'),
        findsOneWidget,
      );
      expect(find.text('Trocar número'), findsOneWidget);
      expect(find.text('Código de 6 números'), findsOneWidget);
      expect(find.byType(CaixaDeDigito), findsNWidgets(6));
      expect(find.textContaining('Reenviar em'), findsOneWidget);
      expect(find.text('Confirmar'), findsOneWidget);
    });

    testWidgets('por e-mail troca os textos', (tester) async {
      await abrir(tester, Rotas.codigoPara('ana@email.com', porEmail: true));

      expect(
        find.text('Enviamos 6 números por e-mail para ana@email.com.'),
        findsOneWidget,
      );
      expect(find.text('Trocar e-mail'), findsOneWidget);
      expect(find.textContaining('caixa de spam'), findsOneWidget);
    });

    testWidgets('cada número vai para uma caixa e a da vez fica amarela', (
      tester,
    ) async {
      await abrir(tester, Rotas.codigoPara('(12) 99123-4567'));

      // Abre com o teclado pronto na primeira caixa.
      expect(caixa(tester, 0).atual, isTrue);

      await tester.enterText(campo, '4819');
      await tester.pump();
      for (final (i, d) in [(0, '4'), (1, '8'), (2, '1'), (3, '9')]) {
        expect(caixa(tester, i).digito, d);
        expect(caixa(tester, i).atual, isFalse);
      }
      expect(caixa(tester, 4).digito, isNull);
      expect(caixa(tester, 4).atual, isTrue);
    });

    testWidgets('aceita só números e no máximo 6 (colar o código inteiro)', (
      tester,
    ) async {
      await abrir(tester, Rotas.codigoPara('(12) 99123-4567'));

      await tester.enterText(campo, '48-19 52 77');
      await tester.pump();
      expect(
        [for (var i = 0; i < 6; i++) caixa(tester, i).digito],
        ['4', '8', '1', '9', '5', '2'],
      );
    });

    testWidgets('sem código ou incompleto mostra o erro em laranja', (
      tester,
    ) async {
      await abrir(tester, Rotas.codigoPara('(12) 99123-4567'));

      await tocar(tester, find.text('Confirmar'));
      expect(find.text('Digite o código que chegou por SMS.'), findsOneWidget);
      expect(caixa(tester, 0).comErro, isTrue);
      expect(find.byType(TelaCodigo), findsOneWidget);

      await tester.enterText(campo, '481');
      await tester.pump();
      // Mexer no código tira o erro.
      expect(find.byType(MensagemDeErro), findsNothing);
      expect(caixa(tester, 0).comErro, isFalse);

      await tocar(tester, find.text('Confirmar'));
      expect(find.text('Faltam números: o código tem 6.'), findsOneWidget);
    });

    testWidgets('na tela de exemplo, o código completo não sai da tela', (
      tester,
    ) async {
      await abrir(tester, Rotas.codigoPara('(12) 99123-4567'));

      await tester.enterText(campo, '481952');
      await tocar(tester, find.text('Confirmar'));
      expect(find.byType(TelaCodigo), findsOneWidget);
      expect(find.byType(MensagemDeErro), findsNothing);
    });

    testWidgets('o reenvio libera quando a contagem acaba', (tester) async {
      await abrirTela(
        tester,
        const TelaCodigo(
          destino: '(12) 99123-4567',
          esperaParaReenviar: Duration(seconds: 3),
        ),
      );

      expect(find.textContaining('0:03'), findsOneWidget);
      expect(find.text('Reenviar código'), findsNothing);

      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('0:02'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('Reenviar em'), findsNothing);
      expect(find.text('Reenviar código'), findsOneWidget);

      await tester.tap(find.text('Reenviar código'));
      await tester.pump();
      expect(
        find.text('Enviamos um novo código para (12) 99123-4567.'),
        findsOneWidget,
      );
      // Começa a contar de novo.
      expect(find.textContaining('0:03'), findsOneWidget);
      expect(find.text('Reenviar código'), findsNothing);
    });

    group('Reenviar código na API', () {
      VerificacaoEnviada enviadaCom(Duration espera) => VerificacaoEnviada(
        id: 'nova',
        canal: CanalDeVerificacao.sms,
        destinoMascarado: '(12) 9****-4567',
        expiraEm: DateTime.now().add(const Duration(minutes: 10)),
        reenviarEm: DateTime.now().add(espera),
      );

      Future<void> abrirComReenvio(
        WidgetTester tester,
        Future<VerificacaoEnviada> Function() reenviar,
      ) => abrirTela(
        tester,
        TelaCodigo(
          destino: '(12) 9****-4567',
          esperaParaReenviar: Duration.zero,
          reenviar: reenviar,
        ),
      );

      testWidgets('pede outro código e conta a espera da resposta', (
        tester,
      ) async {
        var pedidos = 0;
        await abrirComReenvio(tester, () async {
          pedidos++;
          return enviadaCom(const Duration(seconds: 30));
        });

        await tocar(tester, find.text('Reenviar código'));
        expect(pedidos, 1);
        expect(
          find.text('Enviamos um novo código para (12) 9****-4567.'),
          findsOneWidget,
        );
        expect(find.textContaining('0:30'), findsOneWidget);
        expect(find.text('Reenviar código'), findsNothing);
      });

      testWidgets('falha no envio avisa e deixa tentar de novo na hora', (
        tester,
      ) async {
        await abrirComReenvio(
          tester,
          () async => throw const ErroDaApi(
            status: 503,
            codigo: 'send_failed',
            mensagem:
                'Não conseguimos enviar o código agora. '
                'Tente de novo ou use o e-mail.',
          ),
        );

        await tocar(tester, find.text('Reenviar código'));
        expect(
          find.text(
            'Não conseguimos enviar o código agora. '
            'Tente de novo ou use o e-mail.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Enviamos um novo código'), findsNothing);
        expect(find.text('Reenviar código'), findsOneWidget);
      });

      testWidgets('resend_too_soon conta a espera que a API mandou', (
        tester,
      ) async {
        await abrirComReenvio(
          tester,
          () async => throw ErroDaApi(
            status: 429,
            codigo: 'resend_too_soon',
            mensagem: 'Espere 0:20 para pedir outro código.',
            reenviarEm: DateTime.now().add(const Duration(seconds: 20)),
          ),
        );

        await tocar(tester, find.text('Reenviar código'));
        expect(
          find.text('Espere 0:20 para pedir outro código.'),
          findsOneWidget,
        );
        expect(find.textContaining('Reenviar em 0:20'), findsOneWidget);
      });
    });

    group('Confirmar na API', () {
      Future<void> abrirComConfirmar(
        WidgetTester tester,
        ConfirmarCodigo confirmar, {
        Future<VerificacaoEnviada> Function()? reenviar,
      }) => abrirTela(
        tester,
        TelaCodigo(
          destino: '(12) 9****-4567',
          verificacaoId: 'primeira',
          confirmar: confirmar,
          reenviar: reenviar,
        ),
      );

      testWidgets('manda a verificação e o código e espera a resposta', (
        tester,
      ) async {
        final resposta = Completer<void>();
        final recebidos = <(String, String)>[];
        await abrirComConfirmar(tester, (id, codigo) {
          recebidos.add((id, codigo));
          return resposta.future;
        });

        await tester.enterText(campo, '481952');
        await tester.tap(find.text('Confirmar'));
        await tester.pump();
        expect(recebidos, [('primeira', '481952')]);
        expect(find.text('Confirmando...'), findsOneWidget);

        // Outro toque enquanto espera não manda de novo.
        await tester.tap(find.text('Confirmando...'));
        await tester.pump();
        expect(recebidos, hasLength(1));

        resposta.complete();
        await tester.pumpAndSettle();
        expect(find.text('Confirmar'), findsOneWidget);
      });

      testWidgets('código errado mostra a mensagem da API no campo', (
        tester,
      ) async {
        await abrirComConfirmar(
          tester,
          (_, _) async => throw const ErroDaApi(
            status: 422,
            codigo: 'wrong_code',
            mensagem: 'Código errado. Você ainda tem 3 tentativas.',
            tentativasRestantes: 3,
          ),
        );

        await tester.enterText(campo, '481952');
        await tocar(tester, find.text('Confirmar'));
        expect(
          find.text('Código errado. Você ainda tem 3 tentativas.'),
          findsOneWidget,
        );
        expect(caixa(tester, 0).comErro, isTrue);
        // O código fica para a pessoa corrigir só o número errado.
        expect(caixa(tester, 5).digito, '2');
        // O reenvio continua esperando a contagem.
        expect(find.text('Reenviar código'), findsNothing);
      });

      for (final (codigo, mensagem) in [
        ('code_expired', 'Este código venceu. Peça um novo.'),
        ('code_blocked', 'Você errou 5 vezes. Peça um novo código.'),
        ('code_used', 'Este código já foi usado. Peça um novo.'),
        ('verification_not_found', 'Peça um novo código.'),
      ]) {
        testWidgets('$codigo limpa as caixas e libera o reenvio na hora', (
          tester,
        ) async {
          await abrirComConfirmar(
            tester,
            (_, _) async => throw ErroDaApi(
              status: codigo == 'verification_not_found' ? 404 : 410,
              codigo: codigo,
              mensagem: mensagem,
            ),
          );

          await tester.enterText(campo, '481952');
          await tocar(tester, find.text('Confirmar'));
          expect(find.text(mensagem), findsOneWidget);
          expect(caixa(tester, 0).digito, isNull);
          expect(find.text('Reenviar código'), findsOneWidget);
        });
      }

      testWidgets('sem internet avisa e deixa tentar de novo', (tester) async {
        var tentativas = 0;
        await abrirComConfirmar(tester, (_, _) async {
          tentativas++;
          throw const SemResposta(MotivoSemResposta.semConexao);
        });

        await tester.enterText(campo, '481952');
        await tocar(tester, find.text('Confirmar'));
        expect(
          find.text('Sem internet agora. Tente de novo quando tiver sinal.'),
          findsOneWidget,
        );
        expect(caixa(tester, 0).digito, '4');

        await tocar(tester, find.text('Confirmar'));
        expect(tentativas, 2);
      });

      testWidgets('depois do reenvio confere a verificação nova', (
        tester,
      ) async {
        final ids = <String>[];
        await abrirTela(
          tester,
          TelaCodigo(
            destino: '(12) 9****-4567',
            esperaParaReenviar: Duration.zero,
            verificacaoId: 'primeira',
            confirmar: (id, _) async => ids.add(id),
            reenviar: () async => VerificacaoEnviada(
              id: 'segunda',
              canal: CanalDeVerificacao.sms,
              destinoMascarado: '(12) 9****-4567',
              expiraEm: DateTime.now().add(const Duration(minutes: 10)),
              reenviarEm: DateTime.now().add(const Duration(seconds: 60)),
            ),
          ),
        );

        await tocar(tester, find.text('Reenviar código'));
        // Espera o aviso "Enviamos um novo código" sair da frente do botão.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.enterText(campo, '481952');
        await tocar(tester, find.text('Confirmar'));
        expect(ids, ['segunda']);
      });
    });

    testWidgets('a paleta Noite também monta a tela', (tester) async {
      usarTelaDeReferencia(tester);
      await tester.pumpWidget(
        RotaDaLuzApp(
          modoTema: ThemeMode.dark,
          localInicial: Rotas.codigoPara('(12) 99123-4567'),
        ),
      );
      await tester.pumpAndSettle();
      await tocar(tester, find.text('Confirmar'));
      expect(tester.takeException(), isNull);
    });
  });

  group('Entrar → código', () {
    ClienteApi apiQueResponde({
      required String canal,
      required String mascarado,
    }) {
      final cliente = ClienteApi(
        endereco: Uri.parse('http://teste.local'),
        clienteHttp: MockClient((_) async {
          final agora = DateTime.now().toUtc();
          return http.Response(
            jsonEncode({
              'id': '0b8e7c1e-4d3a-4f6b-9a2c-1d2e3f4a5b6c',
              'channel': canal,
              'masked_destination': mascarado,
              'expires_at': agora
                  .add(const Duration(minutes: 10))
                  .toIso8601String(),
              'resend_at': agora
                  .add(const Duration(seconds: 60))
                  .toIso8601String(),
            }),
            201,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(cliente.fechar);
      return cliente;
    }

    testWidgets('Receber código abre a tela do código com o número mascarado', (
      tester,
    ) async {
      await abrir(
        tester,
        Rotas.entrar,
        api: apiQueResponde(canal: 'sms', mascarado: '(12) 9****-4567'),
      );

      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '12991234567',
      );
      await tocar(tester, find.text('Receber código por SMS'));
      expect(find.byType(TelaCodigo), findsOneWidget);
      expect(
        find.text('Enviamos 6 números por SMS para (12)\u{00A0}9****-4567.'),
        findsOneWidget,
      );

      // "Trocar número" volta para Entrar com o número ainda lá.
      await tocar(tester, find.text('Trocar número'));
      expect(find.byType(TelaEntrar), findsOneWidget);
      expect(find.text('(12) 99123-4567'), findsOneWidget);
    });

    testWidgets('por e-mail leva o e-mail mascarado para a tela do código', (
      tester,
    ) async {
      await abrir(
        tester,
        Rotas.entrar,
        api: apiQueResponde(canal: 'email', mascarado: 'a***@email.com'),
      );

      await tocar(tester, find.text('Prefiro usar e-mail'));
      await tester.enterText(
        find.byKey(const ValueKey('campo-email')),
        ' ana@email.com ',
      );
      await tocar(tester, find.text('Receber código por e-mail'));
      expect(
        find.text('Enviamos 6 números por e-mail para a***@email.com.'),
        findsOneWidget,
      );
    });
  });

  group('Entrar → código → dentro do app', () {
    const verificacaoId = '0b8e7c1e-4d3a-4f6b-9a2c-1d2e3f4a5b6c';

    /// API que envia o código e aceita "481952" para uma conta nova ou
    /// antiga.
    ClienteApi apiDaEntrada({required bool cadastroCompleto}) {
      final cliente = ClienteApi(
        endereco: Uri.parse('http://teste.local'),
        clienteHttp: MockClient((pedido) async {
          final agora = DateTime.now().toUtc();
          final Map<String, Object?> corpo;
          final int status;
          if (pedido.url.path == '/v1/verifications') {
            status = 201;
            corpo = {
              'id': verificacaoId,
              'channel': 'sms',
              'masked_destination': '(12) 9****-4567',
              'expires_at': agora
                  .add(const Duration(minutes: 10))
                  .toIso8601String(),
              'resend_at': agora
                  .add(const Duration(seconds: 60))
                  .toIso8601String(),
            };
          } else if (pedido.url.path ==
                  '/v1/verifications/$verificacaoId/confirmation' &&
              (jsonDecode(pedido.body) as Map<String, Object?>)['code'] ==
                  '481952') {
            status = 200;
            corpo = {
              'access_token': 'rdl_at_acesso',
              'access_expires_at': agora
                  .add(const Duration(hours: 1))
                  .toIso8601String(),
              'refresh_token': 'rdl_rt_renovacao',
              'refresh_expires_at': agora
                  .add(const Duration(days: 90))
                  .toIso8601String(),
              'account': {'id': '5f1c', 'profile_complete': cadastroCompleto},
            };
          } else {
            status = 422;
            corpo = {
              'error': 'wrong_code',
              'message': 'Código errado. Você ainda tem 4 tentativas.',
              'attempts_remaining': 4,
            };
          }
          return http.Response(
            jsonEncode(corpo),
            status,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(cliente.fechar);
      return cliente;
    }

    Future<void> entrar(
      WidgetTester tester,
      Sessao sessao, {
      required bool cadastroCompleto,
    }) async {
      usarTelaDeReferencia(tester);
      await tester.pumpWidget(
        RotaDaLuzApp(
          localInicial: Rotas.entrar,
          api: apiDaEntrada(cadastroCompleto: cadastroCompleto),
          sessao: sessao,
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '12991234567',
      );
      await tocar(tester, find.text('Receber código por SMS'));
      await tester.enterText(campo, '481952');
      await tocar(tester, find.text('Confirmar'));
    }

    /// Fecha o app e abre de novo, lendo a sessão do mesmo cofre.
    Future<void> reabrir(WidgetTester tester, Cofre cofre) async {
      await tester.pumpWidget(const SizedBox());
      final sessao = await Sessao.carregar(cofre);
      addTearDown(sessao.dispose);
      await tester.pumpWidget(RotaDaLuzApp(sessao: sessao));
      await tester.pumpAndSettle();
    }

    testWidgets('conta nova vai para o cadastro e os tokens ficam no cofre', (
      tester,
    ) async {
      final cofre = CofreNaMemoria();
      final sessao = Sessao(cofre: cofre);
      addTearDown(sessao.dispose);

      await entrar(tester, sessao, cadastroCompleto: false);

      expect(find.byType(TelaCadastro), findsOneWidget);
      expect(find.byType(TelaCodigo), findsNothing);
      final guardadas = Credenciais.lerGuardadas(
        cofre.valores[Sessao.chaveNoCofre]!,
      );
      expect(guardadas?.tokenDeAcesso, 'rdl_at_acesso');
      expect(guardadas?.tokenDeRenovacao, 'rdl_rt_renovacao');
      expect(guardadas?.contaId, '5f1c');

      // Voltar do cadastro não cai de novo no código nem em Entrar.
      expect(
        GoRouter.of(tester.element(find.byType(TelaCadastro))).canPop(),
        isFalse,
      );
    });

    testWidgets('conta antiga vai direto ao Caminho', (tester) async {
      final sessao = Sessao(cofre: CofreNaMemoria());
      addTearDown(sessao.dispose);

      await entrar(tester, sessao, cadastroCompleto: true);

      expect(find.byType(TelaCaminho), findsOneWidget);
    });

    testWidgets('código errado fica na tela e não abre a sessão', (
      tester,
    ) async {
      final sessao = Sessao(cofre: CofreNaMemoria());
      addTearDown(sessao.dispose);
      usarTelaDeReferencia(tester);
      await tester.pumpWidget(
        RotaDaLuzApp(
          localInicial: Rotas.entrar,
          api: apiDaEntrada(cadastroCompleto: true),
          sessao: sessao,
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('campo-celular')),
        '12991234567',
      );
      await tocar(tester, find.text('Receber código por SMS'));
      await tester.enterText(campo, '000000');
      await tocar(tester, find.text('Confirmar'));

      expect(find.byType(TelaCodigo), findsOneWidget);
      expect(
        find.text('Código errado. Você ainda tem 4 tentativas.'),
        findsOneWidget,
      );
      expect(sessao.aberta, isFalse);
    });

    testWidgets('fecha o app e reabre logado no Caminho', (tester) async {
      final cofre = CofreNaMemoria();
      final sessao = Sessao(cofre: cofre);
      addTearDown(sessao.dispose);
      await entrar(tester, sessao, cadastroCompleto: true);

      await reabrir(tester, cofre);

      expect(find.byType(TelaCaminho), findsOneWidget);
    });

    testWidgets('quem fechou antes do cadastro reabre no cadastro', (
      tester,
    ) async {
      final cofre = CofreNaMemoria();
      final sessao = Sessao(cofre: cofre);
      addTearDown(sessao.dispose);
      await entrar(tester, sessao, cadastroCompleto: false);

      await reabrir(tester, cofre);

      expect(find.byType(TelaCadastro), findsOneWidget);
    });

    testWidgets('com a sessão aberta, Entrar leva para dentro', (tester) async {
      final sessao = Sessao(cofre: CofreNaMemoria());
      addTearDown(sessao.dispose);
      await sessao.abrir(
        Credenciais(
          tokenDeAcesso: 'rdl_at_acesso',
          acessoVenceEm: DateTime.now().add(const Duration(hours: 1)),
          tokenDeRenovacao: 'rdl_rt_renovacao',
          renovacaoVenceEm: DateTime.now().add(const Duration(days: 90)),
          contaId: '5f1c',
          cadastroCompleto: true,
        ),
      );
      usarTelaDeReferencia(tester);
      await tester.pumpWidget(
        RotaDaLuzApp(localInicial: Rotas.entrar, sessao: sessao),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TelaEntrar), findsNothing);
      expect(find.byType(TelaCaminho), findsOneWidget);
    });
  });

  test('formata a contagem do reenvio', () {
    expect(ReenvioDeCodigo.formatar(60), '1:00');
    expect(ReenvioDeCodigo.formatar(42), '0:42');
    expect(ReenvioDeCodigo.formatar(5), '0:05');
  });
}
