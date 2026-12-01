import 'dart:math';

/// Quanto esperar antes de mandar de novo (especificação da fila, seções 3
/// e 5). Todo tempo é sorteado para os celulares que falharam ou voltaram
/// juntos não mandarem tudo no mesmo segundo.
class PoliticaDeRepeticao {
  PoliticaDeRepeticao([Random? aleatorio]) : _sorteio = aleatorio ?? Random();

  final Random _sorteio;

  /// Teto da espera exponencial.
  static const esperaMaxima = Duration(minutes: 15);

  /// Base da espera exponencial: 2 s × 2^tentativa.
  static const base = Duration(seconds: 2);

  /// Até quanto esperar depois que o sinal volta.
  static const esperaMaximaNaVolta = Duration(seconds: 120);

  /// Espera exponencial com jitter total depois da [tentativa] (de 1 em
  /// diante): um tempo sorteado entre 0 e min(15 min, 2 s × 2^tentativa).
  Duration exponencial(int tentativa) {
    final expoente = tentativa.clamp(0, 20);
    final teto = min(
      esperaMaxima.inMilliseconds,
      base.inMilliseconds * (1 << expoente),
    );
    return _ate(teto);
  }

  /// A espera do `Retry-After` mais um sorteio de até 10% dela.
  Duration comRetryAfter(Duration retryAfter) =>
      retryAfter + _ate(retryAfter.inMilliseconds ~/ 10);

  /// Espera antes do primeiro lote depois que o sinal volta: entre 0 e
  /// 120 s.
  Duration naVoltaDoSinal() => _ate(esperaMaximaNaVolta.inMilliseconds);

  Duration _ate(int milissegundos) => milissegundos <= 0
      ? Duration.zero
      : Duration(milliseconds: _sorteio.nextInt(milissegundos + 1));
}
