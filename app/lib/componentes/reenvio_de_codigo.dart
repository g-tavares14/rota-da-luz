import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';
import 'link_de_texto.dart';

/// "Reenviar em 0:42" com relógio; quando a contagem acaba vira o link
/// "Reenviar código", que chama [aoReenviar] e começa a contar de novo.
class ReenvioDeCodigo extends StatefulWidget {
  const ReenvioDeCodigo({
    super.key,
    required this.aoReenviar,
    this.espera = const Duration(seconds: 60),
  });

  final VoidCallback aoReenviar;

  /// Quanto tempo esperar antes de deixar pedir outro código.
  final Duration espera;

  /// "0:42", "1:00".
  static String formatar(int segundos) {
    final m = segundos ~/ 60;
    final s = (segundos % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  State<ReenvioDeCodigo> createState() => _ReenvioDeCodigoState();
}

class _ReenvioDeCodigoState extends State<ReenvioDeCodigo> {
  Timer? _relogio;
  late int _restante;

  @override
  void initState() {
    super.initState();
    _contar();
  }

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  void _contar() {
    _relogio?.cancel();
    _restante = widget.espera.inSeconds;
    if (_restante <= 0) return;
    _relogio = Timer.periodic(const Duration(seconds: 1), (relogio) {
      setState(() => _restante--);
      if (_restante <= 0) relogio.cancel();
    });
  }

  void _reenviar() {
    widget.aoReenviar();
    setState(_contar);
  }

  @override
  Widget build(BuildContext context) {
    if (_restante <= 0) {
      return LinkDeTexto(
        key: const ValueKey('reenviar-codigo'),
        texto: 'Reenviar código',
        icone: Icons.refresh,
        aoTocar: _reenviar,
      );
    }

    final estilo = Theme.of(context).textTheme.titleMedium;
    final tempo = ReenvioDeCodigo.formatar(_restante);
    // O leitor de tela não precisa ouvir cada segundo: fala o tempo uma vez
    // quando a pessoa chega aqui.
    return Semantics(
      label: 'Dá para pedir outro código em $tempo',
      excludeSemantics: true,
      child: SizedBox(
        height: MedidasRota.alvoMinimo,
        child: Row(
          children: [
            const Icon(Icons.schedule, size: 28),
            const SizedBox(width: MedidasRota.espacoP + 4),
            Text.rich(
              TextSpan(
                style: estilo,
                children: [
                  const TextSpan(text: 'Reenviar em '),
                  TextSpan(
                    text: tempo,
                    style: TipografiaRota.mono.copyWith(
                      fontSize: estilo?.fontSize,
                      color: estilo?.color,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
