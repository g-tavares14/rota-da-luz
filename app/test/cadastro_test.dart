import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/componentes/opcao_em_cartao.dart';
import 'package:rota_da_luz/componentes/tela_protegida.dart';
import 'package:rota_da_luz/modelos/perfil.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/credenciais.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/telas/entrada/tela_cadastro.dart';
import 'package:rota_da_luz/telas/entrada/tela_entrar.dart';
import 'package:rota_da_luz/telas/entrada/tela_permissoes.dart';

http.Response _json(int status, Map<String, Object?> corpo) => http.Response(
  jsonEncode(corpo),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// Resposta 200 de `PUT /v1/me/profile` para o que foi enviado.
http.Response _perfilSalvo(Map<String, Object?> enviado) {
  final contato = enviado['emergency_contact']! as Map<String, Object?>;
  return _json(200, {
    'account': {
      'id': '5f1c',
      'phone': '+5512991234567',
      'email': null,
      'profile_complete': true,
    },
    'profile': {
      'full_name': enviado['full_name'],
      'cpf_masked': '•••.982.247-••',
      'emergency_contact': {'name': contato['name'], 'phone': '+5512998765432'},
      'travel_mode': enviado['travel_mode'],
      'updated_at': '2027-03-10T09:05:00Z',
    },
  });
}

Credenciais _contaNova() => Credenciais(
  tokenDeAcesso: 'rdl_at_1',
  acessoVenceEm: DateTime.now().add(const Duration(hours: 1)),
  tokenDeRenovacao: 'rdl_rt_1',
  renovacaoVenceEm: DateTime.now().add(const Duration(days: 90)),
  contaId: '5f1c',
  cadastroCompleto: false,
);

void main() {
  late CofreNaMemoria cofre;
  late Sessao sessao;
  late List<http.Request> pedidos;

  Future<void> abrir(
    WidgetTester tester,
    Future<http.Response> Function(http.Request pedido) responder, {
    bool comSessao = true,
  }) async {
    cofre = CofreNaMemoria();
    sessao = Sessao(cofre: cofre);
    addTearDown(sessao.dispose);
    if (comSessao) await sessao.abrir(_contaNova());
    pedidos = [];
    final api = ClienteApi(
      endereco: Uri.parse('http://teste.local'),
      clienteHttp: MockClient((pedido) {
        pedidos.add(pedido);
        return responder(pedido);
      }),
    );
    addTearDown(api.fechar);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RotaDaLuzApp(localInicial: Rotas.cadastro, api: api, sessao: sessao),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder alvo) async {
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    await tester.tap(alvo);
    await tester.pumpAndSettle();
  }

  Future<void> preencher(
    WidgetTester tester, {
    String nome = 'Ana Paula Ribeiro',
    String cpf = '52998224725',
    String contato = 'Marcos (irmão)',
    String celular = '12998765432',
  }) async {
    for (final MapEntry(key: chave, value: texto) in {
      'campo-nome': nome,
      'campo-cpf': cpf,
      'campo-contato-nome': contato,
      'campo-contato-celular': celular,
    }.entries) {
      final campo = find.byKey(ValueKey(chave));
      await tester.ensureVisible(campo);
      await tester.enterText(campo, texto);
    }
    await tester.pump();
  }

  Future<http.Response> salvaTudo(http.Request pedido) async =>
      _perfilSalvo(jsonDecode(pedido.body) as Map<String, Object?>);

  testWidgets('mostra o passo 1 de 3, o CPF e o aviso do contato', (
    tester,
  ) async {
    await abrir(tester, salvaTudo);

    expect(find.text('PASSO 1 DE 3'), findsOneWidget);
    expect(find.text('Seus dados'), findsOneWidget);
    for (final rotulo in [
      'Nome completo',
      'CPF',
      'Contato de emergência',
      'Como você vai fazer a rota?',
    ]) {
      expect(find.text(rotulo), findsOneWidget, reason: rotulo);
    }
    expect(find.textContaining('Só usamos este número'), findsOneWidget);
    // A tela mostra o CPF: sem captura de tela no Android.
    expect(find.byType(TelaProtegida), findsOneWidget);
  });

  testWidgets('aponta o que falta preencher e não chama a API', (tester) async {
    await abrir(tester, salvaTudo);

    await tocar(tester, find.text('Continuar'));
    for (final mensagem in [
      'Escreva o nome completo, como vai sair no certificado.',
      'Digite o seu CPF.',
      'Diga quem avisar numa emergência.',
      'Digite o celular do contato com o DDD.',
    ]) {
      await tester.dragUntilVisible(
        find.text(mensagem),
        find.byType(SingleChildScrollView),
        const Offset(0, -100),
      );
      expect(find.text(mensagem), findsOneWidget, reason: mensagem);
    }
    expect(pedidos, isEmpty);
  });

  testWidgets('CPF com dígito errado avisa antes da API', (tester) async {
    await abrir(tester, salvaTudo);

    await preencher(tester, cpf: '52998224724');
    expect(find.text('529.982.247-24'), findsOneWidget);
    await tocar(tester, find.text('Continuar'));
    await tester.ensureVisible(find.byKey(const ValueKey('campo-cpf')));
    expect(
      find.text('Esse CPF não existe. Confira os números.'),
      findsOneWidget,
    );
    expect(pedidos, isEmpty);
  });

  testWidgets('conta nova salva o perfil e segue para as permissões', (
    tester,
  ) async {
    await abrir(tester, salvaTudo);

    await preencher(tester, nome: '  Ana   Paula Ribeiro ');
    await tocar(tester, find.byKey(const ValueKey('opcao-de-bike')));
    await tocar(tester, find.text('Continuar'));

    expect(find.byType(TelaPermissoes), findsOneWidget);
    expect(pedidos, hasLength(1));
    final pedido = pedidos.single;
    expect(pedido.method, 'PUT');
    expect(pedido.url.path, '/v1/me/profile');
    expect(pedido.headers['authorization'], 'Bearer rdl_at_1');
    expect(jsonDecode(pedido.body), {
      'full_name': 'Ana Paula Ribeiro',
      'cpf': '529.982.247-25',
      'emergency_contact': {
        'name': 'Marcos (irmão)',
        'phone': '(12) 99876-5432',
      },
      'travel_mode': 'bike',
    });

    // A conta ficou completa e o perfil ficou no celular.
    expect(sessao.cadastroCompleto, isTrue);
    expect(
      Credenciais.lerGuardadas(cofre.valores[Sessao.chaveNoCofre]!)
          ?.cadastroCompleto,
      isTrue,
    );
    final guardado = Perfil.lerGuardado(cofre.valores[Sessao.chaveDoPerfil]!);
    expect(guardado?.nomeCompleto, 'Ana Paula Ribeiro');
    expect(guardado?.cpfMascarado, '•••.982.247-••');
    expect(cofre.valores[Sessao.chaveDoPerfil], isNot(contains('52998')));
    expect(guardado?.modo, ModoDeViagem.deBike);
    expect(guardado?.contatoCelular, '+5512998765432');
  });

  testWidgets('a pé é o modo que já vem marcado', (tester) async {
    await abrir(tester, salvaTudo);

    OpcaoEmCartao opcao(String chave) =>
        tester.widget<OpcaoEmCartao>(find.byKey(ValueKey(chave)));
    expect(opcao('opcao-a-pe').selecionada, isTrue);

    await preencher(tester);
    await tocar(tester, find.text('Continuar'));
    expect(
      (jsonDecode(pedidos.single.body) as Map<String, Object?>)['travel_mode'],
      'walk',
    );
  });

  testWidgets('campos que a API recusou ficam marcados com a mensagem dela', (
    tester,
  ) async {
    await abrir(
      tester,
      (_) async => _json(422, {
        'error': 'invalid_profile',
        'message': 'Confira os campos marcados.',
        'fields': {
          'emergency_contact.phone':
              'Use o celular de outra pessoa, não o seu.',
        },
      }),
    );

    await preencher(tester, celular: '12991234567');
    await tocar(tester, find.text('Continuar'));

    expect(find.byType(TelaCadastro), findsOneWidget);
    final mensagem = find.text('Use o celular de outra pessoa, não o seu.');
    await tester.ensureVisible(mensagem);
    expect(mensagem, findsOneWidget);
    expect(sessao.cadastroCompleto, isFalse);

    // Corrigir o número tira a mensagem.
    await tester.enterText(
      find.byKey(const ValueKey('campo-contato-celular')),
      '12998765432',
    );
    await tester.pump();
    expect(mensagem, findsNothing);
  });

  testWidgets('sem internet fica na tela com tudo o que foi digitado', (
    tester,
  ) async {
    var tentativas = 0;
    await abrir(tester, (pedido) async {
      tentativas++;
      if (tentativas == 1) throw http.ClientException('sem rede');
      return salvaTudo(pedido);
    });

    await preencher(tester);
    await tocar(tester, find.text('Continuar'));

    expect(find.byType(TelaCadastro), findsOneWidget);
    expect(find.text(avisoDeCadastroSemInternet), findsOneWidget);
    expect(find.text('Ana Paula Ribeiro'), findsOneWidget);
    expect(find.text('529.982.247-25'), findsOneWidget);
    expect(sessao.aberta, isTrue);

    // Com o sinal de volta, Continuar salva.
    await tocar(tester, find.text('Continuar'));
    expect(find.byType(TelaPermissoes), findsOneWidget);
  });

  testWidgets('401 no cadastro renova a sessão e salva', (tester) async {
    await abrir(tester, (pedido) async {
      if (pedido.url.path == '/v1/sessions/refresh') {
        final agora = DateTime.now().toUtc();
        return _json(200, {
          'access_token': 'rdl_at_2',
          'access_expires_at': agora
              .add(const Duration(hours: 1))
              .toIso8601String(),
          'refresh_token': 'rdl_rt_2',
          'refresh_expires_at': agora
              .add(const Duration(days: 90))
              .toIso8601String(),
          'account': {'id': '5f1c', 'profile_complete': false},
        });
      }
      if (pedido.headers['authorization'] == 'Bearer rdl_at_1') {
        return _json(401, {
          'error': 'unauthorized',
          'message': 'Entre de novo para continuar.',
        });
      }
      return salvaTudo(pedido);
    });

    await preencher(tester);
    await tocar(tester, find.text('Continuar'));

    expect(find.byType(TelaPermissoes), findsOneWidget);
    expect(pedidos.map((p) => '${p.method} ${p.url.path}'), [
      'PUT /v1/me/profile',
      'POST /v1/sessions/refresh',
      'PUT /v1/me/profile',
    ]);
  });

  testWidgets('sem sessão, o cadastro leva a Entrar', (tester) async {
    await abrir(tester, salvaTudo, comSessao: false);

    expect(find.byType(TelaCadastro), findsNothing);
    expect(find.byType(TelaEntrar), findsOneWidget);
  });

  testWidgets('também monta na paleta Noite', (tester) async {
    cofre = CofreNaMemoria();
    sessao = Sessao(cofre: cofre);
    addTearDown(sessao.dispose);
    await sessao.abrir(_contaNova());
    await tester.pumpWidget(
      RotaDaLuzApp(
        localInicial: Rotas.cadastro,
        sessao: sessao,
        modoTema: ThemeMode.dark,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TelaCadastro), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
