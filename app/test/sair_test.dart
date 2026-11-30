import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/modelos/perfil.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/credenciais.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/telas/abas/tela_perfil.dart';
import 'package:rota_da_luz/telas/entrada/tela_boas_vindas.dart';

const _perfil = Perfil(
  contaId: '5f1c',
  nomeCompleto: 'Carla Mendes',
  cpf: '52998224725',
  cpfMascarado: '•••.982.247-••',
  contatoNome: 'Rui (pai)',
  contatoCelular: '+5512998765432',
  modo: ModoDeViagem.deBike,
);

Credenciais _credenciais({Duration acessoVale = const Duration(hours: 1)}) =>
    Credenciais(
      tokenDeAcesso: 'rdl_at_1',
      acessoVenceEm: DateTime.now().add(acessoVale),
      tokenDeRenovacao: 'rdl_rt_1',
      renovacaoVenceEm: DateTime.now().add(const Duration(days: 90)),
      contaId: '5f1c',
      cadastroCompleto: true,
    );

void main() {
  late CofreNaMemoria cofre;
  late Sessao sessao;
  late List<String> pedidos;

  Future<void> abrirPerfil(
    WidgetTester tester, {
    Future<http.Response> Function(http.Request pedido)? responder,
    Credenciais? credenciais,
  }) async {
    cofre = CofreNaMemoria();
    sessao = Sessao(cofre: cofre);
    addTearDown(sessao.dispose);
    await sessao.abrir(credenciais ?? _credenciais());
    await sessao.guardarPerfil(_perfil);
    pedidos = [];
    final api = ClienteApi(
      endereco: Uri.parse('http://teste.local'),
      clienteHttp: MockClient((pedido) {
        pedidos.add(
          '${pedido.method} ${pedido.url.path} '
          '${pedido.headers['authorization']}',
        );
        return (responder ?? (_) async => http.Response('', 204))(pedido);
      }),
    );
    addTearDown(api.fechar);
    // Tela alta: o botão de sair fica no fim do Perfil.
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RotaDaLuzApp(localInicial: Rotas.perfil, api: api, sessao: sessao),
    );
    await tester.pumpAndSettle();
  }

  final botaoSair = find.byKey(const ValueKey('sair-deste-celular'));

  Future<void> sairConfirmando(WidgetTester tester) async {
    await tester.tap(botaoSair);
    await tester.pumpAndSettle();
    expect(find.text('Sair deste celular?'), findsOneWidget);
    expect(find.textContaining('pacote offline continua'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirmar-sair')));
    await tester.pumpAndSettle();
  }

  testWidgets('o Perfil mostra a cópia do perfil guardada', (tester) async {
    await abrirPerfil(tester);

    expect(find.text('Carla Mendes'), findsOneWidget);
    expect(find.text('CM'), findsOneWidget);
    expect(find.textContaining('De bike · etapa'), findsOneWidget);
    expect(find.text('Rui (pai) · (12) 99876-5432'), findsOneWidget);
  });

  testWidgets('Sair revoga na API, apaga tudo e volta ao início', (
    tester,
  ) async {
    await abrirPerfil(tester);

    await sairConfirmando(tester);

    expect(pedidos, ['DELETE /v1/sessions/current Bearer rdl_at_1']);
    expect(find.byType(TelaBoasVindas), findsOneWidget);
    expect(sessao.aberta, isFalse);
    expect(sessao.perfil, isNull);
    expect(sessao.terminouPelaApi, isFalse);
    expect(cofre.valores, isEmpty);
  });

  testWidgets('sem internet, sai do mesmo jeito', (tester) async {
    await abrirPerfil(
      tester,
      responder: (_) async => throw http.ClientException('sem rede'),
    );

    await sairConfirmando(tester);

    expect(pedidos, hasLength(1));
    expect(find.byType(TelaBoasVindas), findsOneWidget);
    expect(cofre.valores, isEmpty);
  });

  testWidgets('com o token de acesso vencido, só apaga', (tester) async {
    await abrirPerfil(
      tester,
      credenciais: _credenciais(acessoVale: const Duration(minutes: -1)),
    );

    await sairConfirmando(tester);

    expect(pedidos, isEmpty);
    expect(cofre.valores, isEmpty);
  });

  testWidgets('Cancelar fica no Perfil e na conta', (tester) async {
    await abrirPerfil(tester);

    await tester.tap(botaoSair);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(find.byType(TelaPerfil), findsOneWidget);
    expect(pedidos, isEmpty);
    expect(sessao.aberta, isTrue);
  });

  testWidgets('sem sessão, o Perfil não mostra Sair', (tester) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const RotaDaLuzApp(localInicial: Rotas.perfil));
    await tester.pumpAndSettle();

    expect(find.byType(TelaPerfil), findsOneWidget);
    expect(botaoSair, findsNothing);
  });
}
