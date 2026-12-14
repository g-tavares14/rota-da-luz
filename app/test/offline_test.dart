import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/app.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/offline/caminhada.dart';
import 'package:rota_da_luz/offline/mapa.dart';
import 'package:rota_da_luz/offline/pacote.dart';
import 'package:rota_da_luz/offline/telas.dart';
import 'package:rota_da_luz/rota/geometria_da_rota.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/tema/tema.dart';

import 'pacote_exemplo.dart';

void main() {
  testWidgets('SOS disponível sem login e sem banco no aparelho', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const RotaDaLuzApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('SOS · Pedir ajuda'));
    await tester.pumpAndSettle();
    expect(find.text('193'), findsOneWidget);
    expect(find.text('SOS · Pedir ajuda'), findsNothing);

    // Exercita a rota de produção sem abrir o telefone do aparelho.
    final destinos = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (chamada) async {
        final dados = chamada.arguments as Map<Object?, Object?>;
        destinos.add(dados['url']! as String);
        return true;
      },
    );
    const servicos = {'193': 'Bombeiros', '192': 'SAMU', '190': 'Polícia'};
    for (final MapEntry(key: numero, value: nome) in servicos.entries) {
      await tester.tap(find.text(numero));
      await tester.pumpAndSettle();
      tester.semantics.tap(find.semantics.byLabel('Ligar $numero, $nome'));
      await tester.pumpAndSettle();
    }
    expect(destinos, [
      for (final n in servicos.keys) ...['tel:$n', 'tel:$n'],
    ]);
    await tester.tap(find.text('Primeiros socorros'));
    await tester.pumpAndSettle();
    expect(find.text('Funciona sem internet'), findsOneWidget);
  });
  test('estilos vetoriais locais dos dois temas', () {
    expect(estiloLocal(false), isNotNull);
    expect(estiloLocal(true), isNotNull);
  });
  testWidgets('telas locais com e sem pacote', (tester) async {
    final sessao = Sessao(cofre: CofreNaMemoria());
    final api = ClienteApi();
    final app = Caminhada(sessao, ClienteDaSessao(api: api, sessao: sessao));
    addTearDown(() {
      app.dispose();
      api.fechar();
      sessao.dispose();
    });
    Future<void> abrir(String rota, {int? numero}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaRota.sol,
          home: TelaOffline(app, rota, numero: numero),
        ),
      );
      await tester.pumpAndSettle();
    }

    await abrir(Rotas.caminho);
    expect(find.text('Baixar pacote'), findsOneWidget);
    await abrir(Rotas.sos);
    expect(find.text('193'), findsOneWidget);
    await abrir(Rotas.permissoes);
    expect(find.text('Continuar'), findsOneWidget);
    app.progresso = Progresso(Pacote.ler(pacote(), '1'))
      ..atualizar(const PontoGeo(0, 0), 5);
    await abrir(Rotas.pacote);
    expect(find.textContaining('Versão 1'), findsOneWidget);
    // Metadados sozinhos não bastam para prometer um fundo salvo.
    app.progresso = Progresso(Pacote.ler(pacote(mapa: true), '2'))
      ..atualizar(const PontoGeo(0, 0), 5);
    await abrir(Rotas.pacote);
    expect(find.textContaining('Mapa salvo'), findsNothing);
    expect(find.textContaining('O traçado está salvo.'), findsOneWidget);
    await abrir(Rotas.caminho);
    expect(find.text('Origem → Destino'), findsOneWidget);
    await abrir(Rotas.etapas);
    expect(find.text('1. Origem → Destino'), findsOneWidget);
    await abrir(Rotas.etapas, numero: 1);
    expect(find.text('Água'), findsOneWidget);
    await abrir(Rotas.mapa);
    expect(find.textContaining('Sem mapa de fundo'), findsOneWidget);
    await abrir(Rotas.primeirosSocorros);
    expect(find.text('Cuidados'), findsOneWidget);
  });
}
