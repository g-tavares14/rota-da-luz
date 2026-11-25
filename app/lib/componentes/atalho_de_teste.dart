import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Botão que só aparece no app de desenvolvimento (debug), para abrir telas
/// que no app de verdade abrem sozinhas (ex.: a chegada, que vai abrir pela
/// geofence ao entrar em Aparecida). Some no app publicado.
class AtalhoDeTeste extends StatelessWidget {
  const AtalhoDeTeste({super.key, required this.rotulo, required this.aoTocar});

  final String rotulo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();
    return OutlinedButton.icon(
      onPressed: aoTocar,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(double.infinity, MedidasRota.alvoMinimo),
        textStyle: Theme.of(context).textTheme.titleSmall,
      ),
      icon: const Icon(Icons.science_outlined, size: 22),
      label: Text('Teste: $rotulo'),
    );
  }
}
