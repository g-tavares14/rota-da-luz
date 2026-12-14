import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:rota_da_luz/api/cliente_api.dart';
import 'package:rota_da_luz/inatividade/detector.dart';
import 'package:rota_da_luz/offline/pacote.dart';

import 'pacote_exemplo.dart';
import 'ponto_test.dart' show leitura;

Pacote _rota({
  String tipo = 'water',
  bool provisorio = false,
  int limite = 80,
  double apoio = 0.01,
}) {
  final dados = jsonDecode(pacote()) as Json;
  (dados['route'] as Json)
    ..['provisional'] = false
    ..['off_route_m'] = limite;
  ((dados['pois'] as List<Object?>).single as Json)
    ..['kind'] = tipo
    ..['provisional'] = provisorio
    ..['lon'] = apoio;
  ((dados['stamp_points'] as List<Object?>).single as Json)['provisional'] =
      false;
  return Pacote.ler(jsonEncode(dados), 'rota');
}

Duration _s(int segundos) => Duration(seconds: segundos);

void main() {
  final origem = DateTime.utc(2026, 1, 1, 10);
  late DetectorDeParada detector;

  void iniciar([Pacote? rota]) {
    detector = DetectorDeParada(rota ?? _rota(), origem.subtract(_s(60)));
  }

  void gps(
    int segundo, {
    int idade = 0,
    int ajuste = 0,
    double precisao = 10,
    double lon = 0,
  }) {
    final agora = origem.add(_s(segundo + ajuste));
    detector.receber(
      leitura(agora.subtract(_s(idade)), longitude: lon, precisao: precisao),
      agora,
      _s(segundo),
    );
  }

  void parada(int inicio, int fim) {
    for (var segundo = inicio; segundo <= fim; segundo += 60) {
      gps(segundo);
    }
  }

  setUp(iniciar);

  test('rota e apoio oficiais obrigatórios; carimbo e risco não são apoio', () {
    expect(DetectorDeParada.disponivel(null), isFalse);
    for (final rota in [
      Pacote.ler(pacote(), 'provisória'),
      _rota(provisorio: true),
      _rota(tipo: 'danger'),
    ]) {
      expect(DetectorDeParada.disponivel(rota), isFalse);
      iniciar(rota);
      parada(0, 7200);
      expect(detector.pergunta, isFalse);
    }
    for (final tipo in ['support', 'lodging', 'food', 'water', 'health']) {
      expect(DetectorDeParada.disponivel(_rota(tipo: tipo)), isTrue);
    }
  });

  test('2 h confirmadas; 15 min só a partir da tela e nova leitura', () {
    parada(0, 7140);
    detector.passarTempo(_s(7200));
    expect(detector.pergunta, isFalse);
    gps(7200);
    expect(detector.pergunta, isTrue);
    parada(7260, 7320);
    expect(detector.restante(_s(7320)), _s(900));
    detector.mostrarPergunta(_s(7320));
    detector.mostrarPergunta(_s(7330));
    parada(7380, 8160);
    expect(detector.restante(_s(8160)), _s(60));
    detector.passarTempo(_s(8220));
    expect(detector.restante(_s(8221)), Duration.zero);
    expect(detector.aviso, isFalse);
    gps(8222, idade: 3);
    expect(detector.aviso, isFalse);
    gps(8225, idade: 5);
    expect(detector.aviso, isTrue);
    gps(8280);
    expect(detector.pergunta && detector.aviso, isTrue);
    detector.reiniciar(origem.add(_s(8280)));
    expect(detector.pergunta || detector.aviso, isFalse);
  });

  test('descanso repete só com mais uma hora da mesma parada', () {
    parada(0, 7200);
    detector.descansar(_s(7200));
    parada(7260, 10740);
    expect(detector.pergunta, isFalse);
    gps(10800);
    expect(detector.pergunta, isTrue);
    detector.descansar(_s(10800));
    gps(10860, lon: .001);
    parada(10920, 14400);
    expect(detector.pergunta, isFalse);
  });

  test('resposta no vencimento vence GPS tardio e exige mais 2 h', () {
    parada(0, 7200);
    detector.mostrarPergunta(_s(7200));
    parada(7260, 8040);
    detector.reiniciar(origem.add(_s(8100)));
    gps(8101, idade: 2);
    gps(8102, idade: 2);
    expect(detector.aguardandoGps, isTrue);
    parada(8160, 15300);
    expect(detector.pergunta || detector.aviso, isFalse);
    gps(15360);
    expect(detector.pergunta && !detector.aviso, isTrue);
  });

  test('descarta repetidas e fora de ordem sem renovar os 90 s', () {
    parada(0, 7200);
    gps(7230, idade: 30);
    gps(7260, idade: 61);
    detector.passarTempo(_s(7290));
    expect(detector.pergunta, isTrue);
    detector.passarTempo(_s(7291));
    expect(detector.aguardandoGps, isTrue);
    expect(detector.pergunta, isFalse);
    gps(7320);
    expect(detector.pergunta, isFalse);
  });

  test('idade 30 s e precisão 20 m no limite; acima interrompe', () {
    iniciar(_rota(limite: 40));
    parada(0, 7140);
    gps(7200, idade: 30, precisao: 20);
    expect(detector.aguardandoGps, isFalse);
    gps(7260, precisao: 20);
    expect(detector.pergunta, isTrue);
    gps(7320, idade: 31);
    expect(detector.pergunta, isFalse);
    expect(detector.aguardandoGps, isTrue);
    gps(7380, idade: -1);
    expect(detector.aguardandoGps, isTrue);
    gps(7381, lon: double.nan);
    gps(7382, lon: -181);
    expect(detector.aguardandoGps, isTrue);
    for (final precisao in [0.0, double.nan, 20.01]) {
      gps(7440);
      gps(7500, precisao: precisao);
      expect(detector.aguardandoGps, isTrue);
      iniciar();
    }
    iniciar(_rota(limite: 30));
    gps(0, precisao: 15.01);
    expect(detector.aguardandoGps, isTrue);
  });

  test('90 s entre medições e recebimentos são limites independentes', () {
    parada(0, 7140);
    gps(7230);
    expect(detector.pergunta, isTrue);
    gps(7321, idade: 1);
    expect(detector.pergunta, isFalse);
    iniciar();
    parada(0, 7140);
    gps(7200, idade: 30);
    gps(7261);
    expect(detector.pergunta, isFalse);
  });

  test('adiantar o relógio não completa o prazo monotônico', () {
    parada(0, 7140);
    gps(7180, ajuste: 30);
    expect(detector.pergunta, isFalse);
    gps(7200, ajuste: 30);
    expect(detector.pergunta, isTrue);
    detector.mostrarPergunta(_s(7200));
    gps(7260, ajuste: 3600);
    expect(detector.pergunta || detector.aviso, isFalse);
  });

  test('paradas sempre usam a referência original, mesmo a passo lento', () {
    for (var i = 0; i <= 120; i++) {
      gps(i * 60, lon: -i * .00001);
    }
    expect(detector.pergunta, isFalse);
  });

  test('distância ao apoio desconta a precisão e exclui 150 m', () {
    const apoio = .0015;
    final precisao = Geolocator.distanceBetween(0, 0, 0, apoio) - 150;
    iniciar(_rota(apoio: apoio));
    parada(0, 7200);
    expect(detector.pergunta, isTrue);
    gps(7260, precisao: precisao - .01);
    expect(detector.pergunta, isTrue);
    gps(7320, precisao: precisao);
    expect(detector.pergunta, isFalse);
    expect(detector.aguardandoGps, isFalse);
  });

  test('50 m inclui as duas precisões; movimento cancela a pergunta', () {
    const lon = .0003;
    final precisao = 50 - (Geolocator.distanceBetween(0, lon, 0, 0) + 10);
    parada(0, 7140);
    gps(7200, lon: lon, precisao: precisao);
    expect(detector.pergunta, isTrue);
    gps(7260, lon: lon, precisao: precisao + .01);
    expect(detector.pergunta, isFalse);
  });
}
