import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/api/verificacao_api.dart';
import 'package:rota_da_luz/fila/banco_da_fila.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/offline/caminhada.dart';
import 'package:rota_da_luz/offline/pacote.dart';
import 'package:rota_da_luz/passaporte/ponto.dart';
import 'package:rota_da_luz/passaporte/regioes.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/credenciais.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/tema/tema.dart';

import 'pacote_exemplo.dart';
import 'ponto_test.dart' show leitura;

void main() {
  final rota = Pacote.ler(pacote(), 'v1');
  test('regiões mudam de id com a conta e com a versão do pacote', () {
    final ponto = rota.carimbos.single;
    final id = idDaRegiao('a', rota, ponto);
    expect(idDaRegiao('b', rota, ponto), isNot(id));
    expect(idDaRegiao('a', Pacote.ler(pacote(), 'v2'), ponto), isNot(id));
  });
  test('reabrir o arquivo sem rede preserva o pedido e seu id', () {
    final pasta = Directory.systemTemp.createTempSync();
    addTearDown(() => pasta.deleteSync(recursive: true));
    BancoDaFila abrir() => BancoDaFila.abrir('${pasta.path}/fila.sqlite');
    final banco = abrir();
    final agora = DateTime.now();
    final dados = rota.carimbos.single.manual('000012')!;
    banco.carimbar('a', dados, agora);
    String id(BancoDaFila db) =>
        db.prontos(contaId: 'a', agora: agora, limite: 1).single.id;
    final primeiro = id(banco);
    banco.fechar();
    final novo = abrir();
    addTearDown(novo.fechar);
    expect(id(novo), primeiro);
    expect(novo.passaporte('a').values.single.metodo, 'manual');
    expect(novo.carimbar('a', dados, agora), isFalse);
  });
  Future<Caminhada> montar(WidgetTester tester) async {
    final fim = DateTime.now().add(const Duration(days: 1));
    final sessao = Sessao(
      cofre: CofreNaMemoria(),
      credenciais: Credenciais(
        tokenDeAcesso: 'a',
        tokenDeRenovacao: 'b',
        acessoVenceEm: fim,
        renovacaoVenceEm: fim,
        contaId: 'a',
        cadastroCompleto: true,
      ),
    );
    final api = ClienteApi();
    final cliente = ClienteDaSessao(api: api, sessao: sessao);
    final app = Caminhada.semRede(sessao, cliente, BancoDaFila.naMemoria())
      ..progresso = Progresso(rota);
    final router = criarRoteador(
      caminhada: app,
      previa: null,
      localInicial: Rotas.carimbos,
      verificacao: VerificacaoApi(api),
      sessao: sessao,
      clienteDaSessao: cliente,
    );
    app.aoCarimbar = (slug) => router.push<void>(Rotas.carimboDe(slug));
    addTearDown(() {
      router.dispose();
      app.dispose();
      sessao.dispose();
      api.fechar();
    });
    await tester.pumpWidget(
      MaterialApp.router(theme: TemaRota.sol, routerConfig: router),
    );
    await tester.pumpAndSettle();
    return app;
  }

  testWidgets('entrada simulada exibe uma confirmação e identifica o teste', (
    tester,
  ) async {
    final app = await montar(tester);
    expect(find.text('0 de 1 carimbos'), findsOneWidget);
    app.verificarPontos(leitura(DateTime.now(), longitude: 0));
    expect(app.selos, isEmpty);
    app.verificarPontos(leitura(DateTime.now()));
    await tester.pumpAndSettle();
    expect(find.text('Você ganhou o carimbo de Destino'), findsOneWidget);
    expect(find.text('Teste • Sem validade oficial'), findsOneWidget);
    await tester.tap(find.text('Ver passaporte'));
    await tester.pumpAndSettle();
    app.verificarPontos(leitura(DateTime.now()));
    await tester.pumpAndSettle();
    expect(find.text('1 de 1 carimbos'), findsOneWidget);
    expect(find.text('Teste • Guardado no celular'), findsOneWidget);
  });
  testWidgets('digitação inválida não grava e pedido não confirma selo', (
    tester,
  ) async {
    final app = await montar(tester);
    Future<void> tocar(String texto) async {
      await tester.tap(find.text(texto).last);
      await tester.pumpAndSettle();
    }

    await tocar('Ler QR ou digitar código');
    await tocar('Ponto de carimbo');
    await tocar('Destino');
    await tocar('Guardar pedido');
    expect(app.selos, isEmpty);
    expect(find.text('Digite de 6 a 12 números.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tocar('Guardar pedido');
    expect(find.text('Pedido de Destino'), findsOneWidget);
    await tocar('Ver passaporte');
    expect(find.text('0 de 1 carimbos'), findsOneWidget);
    expect(find.text('Teste • Pedido guardado para revisão'), findsOneWidget);
  });
}
