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

  // Só a busca global de rotas longas paga pelo índice, uma vez por GPX.
  late final _Caixa _indice = _Caixa(_x, _y, 0, trechos - 1);

  /// Procura em todos os trechos. Serve para a primeira posição e para
  /// quando a pessoa reaparece longe; no resto do tempo, use um
  /// [CursorNaRota], que olha só os trechos perto do último.
  PosicaoNaRota localizar(PontoGeo ponto) {
    if (trechos <= 128) return procurar(ponto, 0, trechos - 1);
    final busca = _Busca(this, ponto, 0);
    busca.visitar(_indice);
    return busca.resultado(_acumulado);
  }

  /// Procura só entre os trechos [primeiro] e [ultimo], inclusive.
  PosicaoNaRota procurar(PontoGeo ponto, int primeiro, int ultimo) {
    final busca = _Busca(this, ponto, primeiro);
    busca.varrer(primeiro, ultimo);
    return busca.resultado(_acumulado);
  }
}

/// Retângulos de trechos contíguos na ordem do GPX. Construção linear:
/// cada folha percorre seu intervalo e os pais apenas unem os limites.
class _Caixa {
  _Caixa(Float64List x, Float64List y, this.inicio, this.fim) {
    if (fim - inicio < 32) {
      for (var i = inicio; i <= fim + 1; i++) {
        minX = math.min(minX, x[i]);
        maxX = math.max(maxX, x[i]);
        minY = math.min(minY, y[i]);
        maxY = math.max(maxY, y[i]);
      }
      // Na projeção em metros de WGS84 (|x|, |y| < 21 milhões), a ponta
      // a + 1 * (b - a) pode diferir de b por alguns nanômetros.
      // A folga de 1 µm só evita podas; a projeção continua exata.
      const folga = 1e-6;
      minX -= folga;
      maxX += folga;
      minY -= folga;
      maxY += folga;
    } else {
      final meio = (inicio + fim) >> 1;
      final a = _Caixa(x, y, inicio, meio);
      final b = _Caixa(x, y, meio + 1, fim);
      esquerda = a;
      direita = b;
      minX = math.min(a.minX, b.minX);
      maxX = math.max(a.maxX, b.maxX);
      minY = math.min(a.minY, b.minY);
      maxY = math.max(a.maxY, b.maxY);
    }
  }

  final int inicio, fim;
  _Caixa? esquerda, direita;
  double minX = double.infinity, minY = double.infinity;
  double maxX = double.negativeInfinity, maxY = double.negativeInfinity;

  double distancia2(double px, double py) {
    final dx = math.max(0.0, math.max(minX - px, px - maxX));
    final dy = math.max(0.0, math.max(minY - py, py - maxY));
    return dx * dx + dy * dy;
  }
}

/// A mesma projeção para a janela linear e para as folhas do índice.
class _Busca {
  _Busca(GeometriaDaRota rota, PontoGeo ponto, this.melhorTrecho)
    : x = rota._x,
      y = rota._y,
      px = ponto.lon * rota._fatorLon,
      py = ponto.lat * GeometriaDaRota._metrosPorGrau;
  final Float64List x, y;
  final double px, py;
  int melhorTrecho;
  double menor = double.infinity, melhorFracao = 0.0;

  void visitar(_Caixa caixa) {
    final a = caixa.esquerda;
    if (a == null) return varrer(caixa.inicio, caixa.fim);
    final b = caixa.direita!;
    final da = a.distancia2(px, py);
    final db = b.distancia2(px, py);
    // Visitar primeiro o lado mais promissor. Só descartar quem não pode
    // nem empatar: em cruzamentos vence o primeiro trecho na ordem do GPX.
    if (da <= db) {
      if (da <= menor) visitar(a);
      if (db <= menor) visitar(b);
    } else {
      if (db <= menor) visitar(b);
      if (da <= menor) visitar(a);
    }
  }

  void varrer(int primeiro, int ultimo) {
    for (var i = primeiro; i <= ultimo; i++) {
      final ax = x[i];
      final ay = y[i];
      final dx = x[i + 1] - ax;
      final dy = y[i + 1] - ay;
      final tamanho2 = dx * dx + dy * dy;
      final fracao = tamanho2 == 0
          ? 0.0
          : (((px - ax) * dx + (py - ay) * dy) / tamanho2).clamp(0.0, 1.0);
      final qx = ax + fracao * dx - px;
      final qy = ay + fracao * dy - py;
      final distancia2 = qx * qx + qy * qy;
      if (distancia2 < menor || (distancia2 == menor && i < melhorTrecho)) {
        menor = distancia2;
        melhorTrecho = i;
        melhorFracao = fracao;
      }
    }
  }

  PosicaoNaRota resultado(Float64List acumulado) {
    final tamanho = acumulado[melhorTrecho + 1] - acumulado[melhorTrecho];
    return PosicaoNaRota(
      trecho: melhorTrecho,
      metrosFeitos: acumulado[melhorTrecho] + melhorFracao * tamanho,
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
