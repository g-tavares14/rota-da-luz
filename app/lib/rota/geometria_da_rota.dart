import 'dart:math' as math;
import 'dart:typed_data';

/// Um ponto em graus (WGS 84), como vem do GPX e do GPS.
class PontoGeo {
  const PontoGeo(this.lat, this.lon);

  final double lat;
  final double lon;

  @override
  String toString() => 'PontoGeo($lat, $lon)';
}

/// Onde uma posição do GPS cai na rota.
class PosicaoNaRota {
  const PosicaoNaRota({
    required this.trecho,
    required this.metrosFeitos,
    required this.distanciaDaRota,
  });

  /// Índice do trecho do GPX mais perto: entre o ponto [trecho] e o
  /// seguinte.
  final int trecho;

  /// Metros desde o começo da rota até o ponto da rota mais perto.
  final double metrosFeitos;

  /// Metros entre a posição e a rota.
  final double distanciaDaRota;

  /// Se a posição está mais longe da rota do que [limite].
  bool foraDaRota({double limite = GeometriaDaRota.limiteForaDaRota}) =>
      distanciaDaRota > limite;
}

/// A linha da rota (o GPX da associação) pronta para perguntas rápidas: em
/// que ponto da rota a pessoa está, quanto já andou e se saiu dela.
///
/// Os pontos são convertidos uma vez para metros num plano local
/// (projeção equirretangular na latitude média). Na Rota da Luz, que fica
/// toda perto de 23° S, o erro dessa conta fica abaixo de 1%, bem menor que
/// o do GPS. As distâncias acumuladas ficam num vetor, então "quanto já
/// andou" sai direto do trecho encontrado.
class GeometriaDaRota {
  GeometriaDaRota._(this._fatorLon, this._x, this._y, this._acumulado);

  /// A rota com os [pontos] na ordem do GPX. Precisa de pelo menos dois.
  factory GeometriaDaRota(List<PontoGeo> pontos) {
    if (pontos.length < 2) {
      throw ArgumentError.value(
        pontos.length,
        'pontos',
        'A rota precisa de pelo menos dois pontos.',
      );
    }
    final latMedia =
        pontos.fold(0.0, (soma, p) => soma + p.lat) / pontos.length;
    final fatorLon = _metrosPorGrau * math.cos(latMedia * math.pi / 180);
    final x = Float64List(pontos.length);
    final y = Float64List(pontos.length);
    final acumulado = Float64List(pontos.length);
    for (var i = 0; i < pontos.length; i++) {
      x[i] = pontos[i].lon * fatorLon;
      y[i] = pontos[i].lat * _metrosPorGrau;
      if (i > 0) {
        final dx = x[i] - x[i - 1];
        final dy = y[i] - y[i - 1];
        acumulado[i] = acumulado[i - 1] + math.sqrt(dx * dx + dy * dy);
      }
    }
    return GeometriaDaRota._(fatorLon, x, y, acumulado);
  }

  /// Distância da rota a partir da qual a pessoa está fora dela, em metros.
  /// Provisório até a especificação do mapa definir o valor com a
  /// associação.
  static const limiteForaDaRota = 80.0;

  /// Metros por grau de latitude (e de longitude no Equador).
  static const _metrosPorGrau = 111320.0;

  final double _fatorLon;
  final Float64List _x;
  final Float64List _y;
  final Float64List _acumulado;

  /// Quantos trechos a rota tem (pontos menos um).
  int get trechos => _x.length - 1;

  /// Comprimento total da rota, em metros.
  double get comprimento => _acumulado.last;

  /// Procura em todos os trechos. Serve para a primeira posição e para
  /// quando a pessoa reaparece longe; no resto do tempo, use um
  /// [CursorNaRota], que olha só os trechos perto do último.
  PosicaoNaRota localizar(PontoGeo ponto) => procurar(ponto, 0, trechos - 1);

  /// Procura só entre os trechos [primeiro] e [ultimo], inclusive.
  PosicaoNaRota procurar(PontoGeo ponto, int primeiro, int ultimo) {
    final px = ponto.lon * _fatorLon;
    final py = ponto.lat * _metrosPorGrau;
    var menor = double.infinity;
    var melhorTrecho = primeiro;
    var melhorFracao = 0.0;
    for (var i = primeiro; i <= ultimo; i++) {
      final ax = _x[i];
      final ay = _y[i];
      final dx = _x[i + 1] - ax;
      final dy = _y[i + 1] - ay;
      final tamanho2 = dx * dx + dy * dy;
      final fracao = tamanho2 == 0
          ? 0.0
          : (((px - ax) * dx + (py - ay) * dy) / tamanho2).clamp(0.0, 1.0);
      final qx = ax + fracao * dx - px;
      final qy = ay + fracao * dy - py;
      final distancia2 = qx * qx + qy * qy;
      if (distancia2 < menor) {
        menor = distancia2;
        melhorTrecho = i;
        melhorFracao = fracao;
      }
    }
    final tamanho = _acumulado[melhorTrecho + 1] - _acumulado[melhorTrecho];
    return PosicaoNaRota(
      trecho: melhorTrecho,
      metrosFeitos: _acumulado[melhorTrecho] + melhorFracao * tamanho,
      distanciaDaRota: math.sqrt(menor),
    );
  }
}

/// Acompanha a pessoa na rota a cada posição do GPS.
///
/// Quem caminha avança pouco entre duas posições, então o trecho novo está
/// perto do anterior: o cursor olha só [janela] trechos para cada lado em
/// vez da rota inteira. Num GPX de 20 mil pontos são ~100 contas por
/// posição em vez de 20 mil. Se a posição cai longe da rota pela janela (a
/// pessoa voltou de carro, o GPS ficou desligado), procura na rota toda.
class CursorNaRota {
  CursorNaRota(this.rota, {this.janela = 50, this.longeDaJanela = 300});

  final GeometriaDaRota rota;

  /// Quantos trechos olhar para cada lado do último.
  final int janela;

  /// Metros da rota a partir dos quais a janela não basta e a procura vai
  /// para a rota toda.
  final double longeDaJanela;

  PosicaoNaRota? _ultima;

  /// A última posição encontrada, ou `null` antes da primeira.
  PosicaoNaRota? get ultima => _ultima;

  /// Encontra [ponto] na rota a partir da posição anterior.
  PosicaoNaRota atualizar(PontoGeo ponto) {
    final anterior = _ultima;
    var achada = anterior == null
        ? rota.localizar(ponto)
        : rota.procurar(
            ponto,
            math.max(0, anterior.trecho - janela),
            math.min(rota.trechos - 1, anterior.trecho + janela),
          );
    if (anterior != null && achada.distanciaDaRota > longeDaJanela) {
      achada = rota.localizar(ponto);
    }
    return _ultima = achada;
  }
}

/// Algo que fica num ponto da rota, como um ponto de água ou de carimbo.
abstract interface class NaRota {
  /// Metros desde o começo da rota.
  double get metro;
}

/// Pontos ao longo da rota, ordenados pelo metro, para achar o próximo com
/// uma busca binária em vez de comparar todos a cada posição.
class PontosNaRota<T extends NaRota> {
  PontosNaRota(Iterable<T> pontos)
    : _pontos = List<T>.unmodifiable(
        List<T>.of(pontos)..sort((a, b) => a.metro.compareTo(b.metro)),
      );

  final List<T> _pontos;

  /// Todos, do começo para o fim da rota.
  List<T> get todos => _pontos;

  /// O primeiro ponto em [metro] ou depois dele, ou `null` se não há mais
  /// nenhum até o fim da rota. Com [onde], o primeiro que também atende.
  T? proximo(double metro, {bool Function(T ponto)? onde}) {
    for (var i = _primeiroEmOuDepois(metro); i < _pontos.length; i++) {
      final ponto = _pontos[i];
      if (onde == null || onde(ponto)) return ponto;
    }
    return null;
  }

  /// Os pontos entre [de] e [ate] metros, inclusive.
  Iterable<T> entre(double de, double ate) sync* {
    for (var i = _primeiroEmOuDepois(de); i < _pontos.length; i++) {
      final ponto = _pontos[i];
      if (ponto.metro > ate) return;
      yield ponto;
    }
  }

  int _primeiroEmOuDepois(double metro) {
    var baixo = 0;
    var alto = _pontos.length;
    while (baixo < alto) {
      final meio = (baixo + alto) >> 1;
      if (_pontos[meio].metro < metro) {
        baixo = meio + 1;
      } else {
        alto = meio;
      }
    }
    return baixo;
  }
}
