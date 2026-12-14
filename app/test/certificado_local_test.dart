import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/api/falha_da_api.dart';
import 'package:rota_da_luz/api/verificacao_api.dart';
import 'package:rota_da_luz/certificado/certificado.dart';
import 'package:rota_da_luz/fila/banco_da_fila.dart';
import 'package:rota_da_luz/fila/fila_de_saida.dart';
import 'package:rota_da_luz/navegacao/casca_com_abas.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/offline/caminhada.dart';
import 'package:rota_da_luz/offline/pacote.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/tema/tema.dart';
import 'package:sqlite3/sqlite3.dart';

import 'cliente_da_sessao_test.dart'
    show agora, json, naoAutorizado, par, renovou;
import 'pacote_exemplo.dart' as exemplo;

const _tipo = {'content-type': 'application/pdf'};
final _pdf = Uint8List.fromList(
  ascii.encode('%PDF-1.4\nentrada simulada\n%%EOF\n'),
);

Pacote _pacote({bool teste = false}) {
  final dados = jsonDecode(exemplo.pacote()) as Json;
  (dados['route'] as Json)['provisional'] = teste;
  final chegada = (dados['stamp_points'] as List<Object?>).single as Json;
  chegada['slug'] = 'aparecida';
  chegada['provisional'] = teste;
  return Pacote.ler(jsonEncode(dados), 'v1');
}

void main() {
  late BancoDaFila banco;
  late Sessao sessao;
  late ClienteApi api;
  late ClienteDaSessao cliente;
  late CertificadoDaConta servico;
  late FilaDeSaida fila;
  late Directory pasta;
  late String arquivo;
  late String estado;
  late String recebido;
  late String? outroId;
  late Pacote pacote;
  late bool semSinal;
  late DateTime data;
  late List<Json> itens;
  late List<String> caminhos;
  late Future<http.Response> Function() baixar;
  Completer<void>? aguardar;

  void abrir() {
    banco = BancoDaFila.abrir(arquivo);
    fila = FilaDeSaida(
      banco: banco,
      cliente: cliente,
      sessao: sessao,
      certificados: true,
      agora: () => data,
    );
    servico = CertificadoDaConta(banco, fila, cliente, sessao, () => pacote);
  }

  void fechar() {
    servico.dispose();
    banco.fechar();
  }

  setUp(() {
    pasta = Directory.systemTemp.createTempSync('certificado-');
    arquivo = '${pasta.path}/fila.sqlite';
    sessao = Sessao(cofre: CofreNaMemoria(), credenciais: par(1));
    estado = 'in_review';
    recebido = 'accepted';
    outroId = null;
    semSinal = false;
    data = DateTime.now();
    itens = [];
    caminhos = [];
    pacote = _pacote();
    aguardar = null;
    baixar = () async => http.Response.bytes(_pdf, 200, headers: _tipo);
    api = ClienteApi(
      clienteHttp: MockClient((pedido) async {
        caminhos.add(pedido.url.path);
        expect(pedido.followRedirects, isFalse);
        expect(
          pedido.headers['authorization'],
          'Bearer ${sessao.credenciais!.tokenDeAcesso}',
        );
        if (semSinal) throw const SocketException('offline');
        if (pedido.url.path == '/v1/outbox') {
          final lista =
              ((jsonDecode(pedido.body) as Json)['items'] as List<Object?>)
                  .cast<Json>();
          itens.addAll(lista);
          return json(200, {
            'results': [
              for (final i in lista) {'id': i['id'], 'status': recebido},
            ],
          });
        }
        if (pedido.url.path.endsWith('/pdf')) {
          expect(pedido.headers['accept'], 'application/pdf');
          return baixar();
        }
        await aguardar?.future;
        return json(200, {
          'id': outroId ?? pedido.url.pathSegments.last,
          'status': estado,
        });
      }),
    );
    cliente = ClienteDaSessao(api: api, sessao: sessao, agora: () => agora);
    abrir();
  });
  tearDown(() {
    fechar();
    sessao.dispose();
    api.fechar();
    pasta.deleteSync(recursive: true);
  });

  test('a gravação do pedido volta atrás se não conseguir enfileirar', () {
    final db = sqlite3.open(arquivo);
    db.execute(
      "CREATE TRIGGER recusa BEFORE INSERT ON outbox BEGIN SELECT RAISE(ABORT,'sem espaço'); END",
    );
    db.close();
    expect(
      () => banco.pedirCertificado('a', 1, data),
      throwsA(isA<SqliteException>()),
    );
    expect(banco.pedido('a'), isNull);
    expect(banco.contar(), 0);
  });

  test('duplo toque, modo avião e reinício preservam id e prioridade sem vazar entre contas', () async {
    banco.carimbar('5f1c', {'point': 'aparecida', 'method': 'gps'}, data);
    semSinal = true;
    await Future.wait([servico.pedir(), servico.pedir()]);
    final inicial = servico.pedido!;
    expect(inicial.estado, 'pending');
    expect(banco.contar(), 2);
    await sessao.sair();
    expect(servico.pedido, isNull);
    await sessao.abrir(par(2, conta: 'outra'));
    expect(servico.pedido, isNull);
    await fila.enviar();
    expect(caminhos, ['/v1/outbox']);
    fechar();
    data = data.add(const Duration(minutes: 5));
    await sessao.abrir(par(3));
    abrir();
    semSinal = false;
    recebido = 'duplicate';
    await FilaDeSaida(
      banco: banco,
      cliente: cliente,
      sessao: sessao,
      agora: () => data,
    ).enviar();
    expect(itens.single['type'], 'stamp');
    expect(banco.contar(), 1);
    await servico.consultar();
    expect(itens.last['type'], 'certificate_request');
    expect(itens.last['id'], inicial.id);
    expect(itens.last['data'], {'route': 'rota-da-luz', 'version': 1});
    expect(
      itens.last.keys,
      unorderedEquals(['id', 'type', 'recorded_at', 'data']),
    );
    expect(banco.contar(), 0);
    expect(servico.pedido!.estado, 'in_review');
    expect(caminhos.last, '/v1/certificates/${inicial.id}');
    await servico.pedir();
    expect(itens, hasLength(2));
    semSinal = true;
    await servico.consultar();
    expect(servico.pedido!.estado, 'in_review');
    expect(sessao.aberta, isTrue);
    expect(servico.erro, isNotNull);
  });

  test(
    'erro de envio admite repetir; recusa humana não reabre o pedido',
    () async {
      recebido = 'rejected';
      await servico.pedir();
      final antigo = servico.pedido!;
      expect(antigo.estado, 'failed');
      recebido = 'accepted';
      estado = 'rejected';
      await servico.pedir();
      expect(servico.pedido!.estado, 'rejected');
      expect(servico.pedido!.id, isNot(antigo.id));
      await servico.pedir();
      expect(itens, hasLength(2));
    },
  );

  test('expirar não equivale a receber o pedido', () {
    banco.pedirCertificado('5f1c', 1, data);
    expect(banco.apagarAntigos(data.add(const Duration(days: 31))), 1);
    expect(servico.pedido, isNull);
  });

  test('rota provisória não habilita o pedido; uma resposta estranha não libera o PDF', () async {
    pacote = _pacote(teste: true);
    await servico.pedir();
    expect(caminhos, isEmpty);
    pacote = _pacote();
    estado = 'desconhecido';
    await servico.pedir();
    expect(servico.pedido!.estado, 'received');
    expect(servico.erro, isNotNull);
    estado = 'issued';
    outroId = 'estranho';
    await servico.consultar();
    await servico.abrir(baixar: true);
    expect(servico.pedido!.estado, 'received');
    expect(caminhos.where((p) => p.endsWith('/pdf')), isEmpty);
    outroId = null;
    estado = 'approved';
    await servico.consultar();
    expect(servico.pedido!.estado, 'approved');
    await servico.abrir(baixar: true);
    expect(caminhos.where((p) => p.endsWith('/pdf')), isEmpty);
  });

  test('troca antes da confirmação ignora resposta tardia até para nova sessão da mesma conta', () async {
    await servico.pedir();
    estado = 'issued';
    aguardar = Completer<void>();
    final resposta = servico.consultar();
    await Future<void>.delayed(Duration.zero);
    await sessao.abrir(par(2));
    aguardar!.complete();
    await resposta;
    expect(servico.pedido!.estado, 'in_review');
    expect(servico.ocupado, isFalse);
  });

  test(
    'atualização incompleta, HTML e limite de 4 MiB preservam o PDF anterior',
    () async {
      estado = 'issued';
      await servico.pedir();
      final id = servico.pedido!.id;
      banco.guardarPdf('5f1c', id, _pdf);
      for (final resposta in [
        http.Response.bytes(_pdf, 206, headers: _tipo),
        http.Response.bytes(_pdf, 200, headers: {'content-type': 'text/html'}),
        http.Response.bytes(
          Uint8List(ClienteApi.limitePdf + 1),
          200,
          headers: _tipo,
        ),
        http.Response('%PDF-1.3\nsem fim ainda', 200, headers: _tipo),
        http.Response('conteúdo inválido\n%%EOF', 200, headers: _tipo),
      ]) {
        baixar = () async => resposta;
        await servico.abrir(baixar: true);
        expect(servico.erro, isNotNull);
        expect(banco.pdf('5f1c', id), _pdf);
        expect(banco.pdf('outra', id), isNull);
      }
      fechar();
      abrir();
      expect(servico.pedido!.baixado, isTrue);
      final pendente = Completer<http.Response>();
      baixar = () => pendente.future;
      final anterior = servico.abrir(baixar: true);
      await Future<void>.delayed(Duration.zero);
      await sessao.terminarPelaApi();
      pendente.complete(http.Response.bytes(_pdf, 200, headers: _tipo));
      await anterior;
      expect(banco.pdf('5f1c', id), isNull);
      expect(servico.pedido, isNull);
      expect(servico.erro, isNull);
    },
  );

  test(
    '401 no PDF renova a sessão uma vez sem entregar token ao redirecionamento',
    () async {
      final urls = <Uri>[];
      final api = ClienteApi(
        clienteHttp: MockClient((p) async {
          urls.add(p.url);
          if (p.url.path.endsWith('refresh')) return renovou(2);
          if (urls.length == 1) return naoAutorizado();
          expect(p.headers['authorization'], 'Bearer rdl_at_2');
          return http.Response(
            '',
            302,
            headers: {'location': 'https://exemplo.invalid'},
          );
        }),
      );
      addTearDown(api.fechar);
      final c = ClienteDaSessao(api: api, sessao: sessao, agora: () => agora);
      await expectLater(
        c.pdf('/v1/certificates/abc/pdf'),
        throwsA(isA<SemResposta>()),
      );
      expect(urls, hasLength(3));
      expect(urls.map((u) => u.host).toSet(), hasLength(1));
    },
  );

  testWidgets(
    'Passaporte: pedido, estado, PDF local e compartilhamento só no toque, com SOS',
    (tester) async {
      final copia = BancoDaFila.abrir(arquivo);
      final app = Caminhada.semRede(sessao, cliente, copia, ensaio: true)
        ..progresso = Progresso(pacote);
      final router = criarRoteador(
        caminhada: app,
        previa: null,
        localInicial: Rotas.carimbos,
        verificacao: VerificacaoApi(api),
        sessao: sessao,
        clienteDaSessao: cliente,
      );
      addTearDown(() {
        router.dispose();
        app.dispose();
      });
      const canal = MethodChannel('net.nfet.printing');
      final mensageiro = tester.binding.defaultBinaryMessenger;
      final acoes = <String>[];
      mensageiro.setMockMethodCallHandler(canal, (chamada) async {
        if (chamada.method == 'printingInfo') {
          return {'canRaster': true, 'canShare': true};
        }
        acoes.add(chamada.method);
        final dados = chamada.arguments! as Map<Object?, Object?>;
        expect(dados['doc'], _pdf);
        if (chamada.method == 'sharePdf') {
          expect(dados['emails'], isNull);
          expect(dados['name'], startsWith('rota-amostra-'));
          return 1;
        }
        expect(chamada.method, 'rasterPdf');
        Future<void> devolver(String nome, Json parametros) async {
          await mensageiro.handlePlatformMessage(
            canal.name,
            canal.codec.encodeMethodCall(
              MethodCall(nome, {'job': dados['job'], ...parametros}),
            ),
            (_) {},
          );
        }

        await devolver('onPageRasterized', {
          'width': 2,
          'height': 1,
          'image': Uint8List(8),
        });
        await devolver('onPageRasterEnd', {});
        return null;
      });
      Future<void> tocar(String texto) async {
        final alvo = find.text(texto);
        await tester.ensureVisible(alvo);
        await tester.pumpAndSettle();
        await tester.tap(alvo);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(
        MaterialApp.router(theme: TemaRota.sol, routerConfig: router),
      );
      await tester.pumpAndSettle();
      await tocar('Certificado de teste');
      expect(find.byType(BotaoSos), findsOneWidget);
      expect(find.text('AMOSTRA SEM VALIDADE'), findsOneWidget);
      await tocar('Pedir certificado de teste');
      expect(find.text('Pedido em revisão'), findsOneWidget);
      estado = 'issued';
      await tocar('Atualizar andamento');
      expect(find.text('Certificado de teste disponível'), findsOneWidget);
      expect(acoes, isEmpty);
      await tester.runAsync(() => app.certificado!.abrir(baixar: true));
      await tester.pumpAndSettle();
      expect(acoes, ['rasterPdf']);
      expect(app.certificado!.erro, isNull);
      expect(app.certificado!.imagem, isNotNull);
      await tester.scrollUntilVisible(
        find.text('Compartilhar PDF'),
        160,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Compartilhar PDF'), findsOneWidget);
      await tocar('Compartilhar PDF');
      expect(acoes, ['rasterPdf', 'sharePdf']);
      expect(caminhos, hasLength(4));
      // Outro leitor do mesmo banco, como ao reabrir sem rede.
      semSinal = true;
      await tester.runAsync(() => servico.abrir());
      expect(servico.imagem, isNotNull);
      expect(acoes, ['rasterPdf', 'sharePdf', 'rasterPdf']);
      expect(caminhos, hasLength(4));
      await tester.runAsync(sessao.sair);
      await tester.pumpAndSettle();
      expect(find.text('Compartilhar PDF'), findsNothing);
      expect(banco.pedido('5f1c')!.baixado, isFalse);
      expect(find.byType(BotaoSos), findsOneWidget);
    },
  );
}
