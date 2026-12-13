import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/modelos/perfil.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/sos/alerta.dart';
import 'package:rota_da_luz/sos/pedido.dart';
import 'package:rota_da_luz/sos/sms.dart';
import 'package:rota_da_luz/sos/tela_pedir_ajuda.dart';
import 'package:rota_da_luz/tema/tema.dart';

import 'cliente_da_sessao_test.dart' show agora, par, json, naoAutorizado;
import 'ponto_test.dart' show leitura;

void main() {
  const numero = '+5512991234567';
  const perfil = Perfil(
    contaId: '5f1c',
    nomeCompleto: 'Ana Paula Ribeiro',
    cpfMascarado: '•••.982.247-••',
    contatoNome: 'Marcos',
    contatoCelular: '+5512998765432',
    modo: ModoDeViagem.aPe,
  );
  late CofreNaMemoria cofre;
  late DateTime hora;
  late List<http.Request> pedidos;
  late Future<http.Response> Function(http.Request) responder;
  setUp(() {
    cofre = CofreNaMemoria();
    hora = agora;
    pedidos = [];
    responder = (_) async => throw http.ClientException('offline');
  });

  AlertaSos criar({bool login = true, String telefone = numero}) {
    final sessao = Sessao(
      cofre: cofre,
      credenciais: login ? par(1) : null,
      perfil: login ? perfil : null,
    );
    final api = ClienteApi(
      endereco: Uri.parse('https://teste.local'),
      clienteHttp: MockClient((r) {
        pedidos.add(r);
        return responder(r);
      }),
    );
    final cliente = ClienteDaSessao(
      api: api,
      sessao: sessao,
      agora: () => hora,
    );
    final sos = AlertaSos(
      sessao,
      cliente,
      cofre: cofre,
      telefone: telefone,
      agora: () => hora,
    );
    addTearDown(() {
      sos.dispose();
      api.fechar();
      sessao.dispose();
    });
    return sos;
  }

  test('sem sessão não acessa API nem inventa telefone ou GPS', () async {
    final sos = criar(login: false, telefone: '193');
    sos.receber(leitura(agora.subtract(const Duration(minutes: 6))));
    sos.receber(leitura(agora, longitude: 200));
    sos.receber(leitura(agora.add(const Duration(minutes: 1))));
    await sos.pedir();
    expect(sos.associacao, isNull);
    expect(sos.contato, isNull);
    expect(sos.mensagem, contains('Posição indisponível'));
    expect(sos.mensagem, isNot(contains('https')));
    expect(pedidos, isEmpty);
    expect(cofre.valores, isEmpty);
  });

  test('401 não espera renovação e a saída elimina dados da conta', () async {
    responder = (_) async => naoAutorizado();
    final sos = criar()..receber(leitura(agora));
    await sos.pedir();
    expect(pedidos.single.url.path, '/v1/sos');
    expect(sos.registrado, isFalse);
    expect(sos.contato, perfil.contatoCelular);
    await sos.sessao.terminarPelaApi();
    await Future<void>.delayed(Duration.zero);
    expect(sos.pedido, isNull);
    expect(sos.contato, isNull);
    expect(sos.posicao, isNull);
    expect(cofre.valores, isEmpty);
  });

  test(
    'retoma uma pendência da conta com o mesmo corpo e atualiza até encerrar',
    () async {
      final sos = criar()
        ..bateria = 40
        ..receber(leitura(agora));
      await sos.pedir();
      final id = sos.pedido!.id;
      expect(sos.pendente, isTrue);
      final novo = criar();
      var estado = 'open';
      responder = (r) async => r.method == 'PUT'
          ? http.Response('', 204)
          : json(200, {
              'id': id,
              'received_at': agora.toIso8601String(),
              'status': estado,
              'contact_status': 'simulated',
            });
      await novo.restaurar();
      expect(pedidos.last.body, pedidos.first.body);
      expect(novo.registrado, isTrue);
      expect(novo.avisoContato, 'simulated');
      hora = agora.add(const Duration(seconds: 45));
      expect(novo.local, contains('Última posição conhecida'));
      novo.receber(leitura(hora, longitude: -45));
      estado = 'acknowledged';
      await novo.atualizar();
      expect(novo.estado, estado);
      expect(pedidos.last.url.path, '/v1/sos/$id/position');
      final enviado = jsonDecode(pedidos.last.body) as Json;
      expect((enviado['position'] as Json)['lon'], -45);
      estado = 'closed';
      await novo.atualizar();
      await novo.atualizar();
      expect(pedidos.map((r) => r.method), [
        'POST',
        'POST',
        'GET',
        'PUT',
        'GET',
      ]);
      expect(cofre.valores, isEmpty);
    },
  );

  test(
    'ignora confirmação de outro id e não reenvia pedido expirado',
    () async {
      responder = (_) async => json(201, {
        'id': 'outro',
        'received_at': agora.toIso8601String(),
        'status': 'open',
        'contact_status': 'failed',
      });
      final sos = criar();
      await sos.pedir();
      expect(sos.registrado, isFalse);
      final salvo = cofre.valores.values.single;
      expect(PedidoSos.restaurar(salvo, 'outra', hora), isNull);
      hora = agora.add(validadeSos);
      await sos.tentar();
      expect(sos.expirou, isTrue);
      expect(PedidoSos.restaurar(salvo, '5f1c', hora), isNull);
      expect(pedidos, hasLength(1));
    },
  );

  testWidgets('tempo limite de 5 s libera o SMS sem duplicar a ocorrência', (
    tester,
  ) async {
    final espera = Completer<http.Response>();
    responder = (_) => espera.future;
    final sos = criar();
    unawaited(sos.pedir());
    await sos.pedir();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(sos.enviando, isFalse);
    expect(sos.pendente, isTrue);
    expect(pedidos, hasLength(1));
    espera.complete(naoAutorizado());
    await tester.pump();
    sos.limpar();
    await tester.pump();
  });

  testWidgets('offline exige 3 segundos e prepara SMS separados com o mapa', (
    tester,
  ) async {
    final sos = criar()..receber(leitura(agora, longitude: -45.123456));
    final mensagens = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: TemaRota.sol,
        home: TelaPedirAjuda(
          sos,
          abrirSms: (n, t) async {
            mensagens.add(enderecoSms(n, t));
            return true;
          },
        ),
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    final alvo = find.text('SOS');
    await tester.ensureVisible(alvo);
    await tester.pumpAndSettle();
    final interrompido = await tester.startGesture(tester.getCenter(alvo));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 2));
    await interrompido.up();
    await tester.pumpAndSettle();
    expect(pedidos, isEmpty);
    for (final ms in [2900, 3000]) {
      final gesto = await tester.startGesture(tester.getCenter(alvo));
      await tester.pump();
      await tester.pump(Duration(milliseconds: ms));
      await gesto.up();
      await tester.pumpAndSettle();
      if (ms < 3000) expect(pedidos, isEmpty);
    }
    expect(mensagens.single.path, numero);
    final texto = mensagens.single.queryParameters['body']!;
    expect(texto, contains('https://maps.google.com/?q=0.000000,-45.123456'));
    expect(texto, contains(sos.pedido!.id));
    expect(texto, isNot(contains(perfil.contatoCelular)));
    final contato = find.textContaining('SMS ao contato');
    await tester.ensureVisible(contato);
    await tester.tap(contato);
    await tester.pumpAndSettle();
    expect(mensagens.last.path, perfil.contatoCelular);
    expect(mensagens.last.queryParameters['body'], texto);
    expect(pedidos, hasLength(1));
    sos.limpar();
    await tester.pumpWidget(const SizedBox());
  });
}
