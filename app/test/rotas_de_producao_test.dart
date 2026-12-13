import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/api/verificacao_api.dart';
import 'package:rota_da_luz/navegacao/casca_com_abas.dart';
import 'package:rota_da_luz/navegacao/rotas.dart';
import 'package:rota_da_luz/offline/caminhada.dart';
import 'package:rota_da_luz/offline/pacote.dart';
import 'package:rota_da_luz/passaporte/telas.dart';
import 'package:rota_da_luz/rota/geometria_da_rota.dart';
import 'package:rota_da_luz/sessao/cliente_da_sessao.dart';
import 'package:rota_da_luz/sessao/cofre.dart';
import 'package:rota_da_luz/sessao/sessao.dart';
import 'package:rota_da_luz/tema/tema.dart';

import 'pacote_exemplo.dart' as exemplo;

/// O mesmo estado ouvido pela tela real, sem inicializar plugins do aparelho.
class _CaminhadaLocal extends Caminhada {
  _CaminhadaLocal(super.sessao, super.cliente);

  void carregar(String etag) {
    progresso = Progresso(Pacote.ler(exemplo.pacote(), etag));
    notifyListeners();
  }

  void mover(double longitude) {
    progresso!.atualizar(PontoGeo(0, longitude), 5);
    notifyListeners();
  }
}

void main() {
  late GoRouter router;
  late _CaminhadaLocal app;

  Future<void> montar(WidgetTester tester, String inicio) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sessao = Sessao(cofre: CofreNaMemoria());
    final api = ClienteApi(
      clienteHttp: MockClient((_) async => fail('Não deveria usar a rede.')),
    );
    final cliente = ClienteDaSessao(api: api, sessao: sessao);
    app = _CaminhadaLocal(sessao, cliente)..carregar('v1');
    router = criarRoteador(
      caminhada: app,
      previa: null,
      localInicial: inicio,
      verificacao: VerificacaoApi(api),
      sessao: sessao,
      clienteDaSessao: cliente,
    );
    addTearDown(() {
      router.dispose();
      app.dispose();
      api.fechar();
      sessao.dispose();
    });
    await tester.pumpWidget(
      MaterialApp.router(theme: TemaRota.sol, routerConfig: router),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('aba mantém a etapa do pacote e os atalhos usam telas reais', (
    tester,
  ) async {
    await montar(tester, Rotas.etapa(1));
    expect(find.text('Etapa 1'), findsOneWidget);
    expect(find.text('Água'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('aba-Mapa')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sem mapa de fundo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('aba-Caminho')));
    await tester.pumpAndSettle();
    expect(find.text('Etapa 1'), findsOneWidget);

    await tester.tap(find.byType(BotaoSos));
    await tester.pumpAndSettle();
    expect(find.byType(BarraDeAbas), findsNothing);
    expect(find.text('193'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Etapa 1'), findsOneWidget);

    for (final rota in [Rotas.chegada, Rotas.certificado, Rotas.carimbos]) {
      router.go(rota);
      await tester.pumpAndSettle();
      expect(find.byType(Passaporte), findsOneWidget, reason: rota);
    }
    for (final rota in [Rotas.largada, Rotas.pacote]) {
      router.go(rota);
      await tester.pumpAndSettle();
      expect(find.text('Pacote offline'), findsOneWidget, reason: rota);
    }
  });

  testWidgets('o mapa reaproveita as camadas fixas, não a posição do GPS', (
    tester,
  ) async {
    await montar(tester, Rotas.mapa);
    List<MarkerLayer> camadas() =>
        tester.widgetList<MarkerLayer>(find.byType(MarkerLayer)).toList();
    final pontos = camadas().single;
    expect(pontos.markers, hasLength(2));
    for (final lon in [0.0001, 0.0005, 0.0008]) {
      app.mover(lon);
      await tester.pumpAndSettle();
      expect(camadas().first, same(pontos));
      expect(camadas().last.markers.single.point.longitude, closeTo(lon, 1e-9));
    }

    await tester.pumpWidget(
      MaterialApp.router(theme: TemaRota.noite, routerConfig: router),
    );
    await tester.pumpAndSettle();
    final noite = camadas().first;
    expect(noite, isNot(same(pontos)));
    app.carregar('v2');
    await tester.pumpAndSettle();
    expect(camadas().single, isNot(same(noite)));
    expect(find.byTooltip('Minha posição'), findsOneWidget);
  });
}
