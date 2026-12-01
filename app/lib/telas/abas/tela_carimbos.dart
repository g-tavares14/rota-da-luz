import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/caixa_de_aviso.dart';
import '../../componentes/cartao_de_link.dart';
import '../../componentes/selo_de_carimbo.dart';
import '../../dados/passaporte_exemplo.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Aba Carimbos: o passaporte digital, com um carimbo por cidade.
///
/// Por enquanto mostra o passaporte de exemplo ([PassaporteExemplo]).
class TelaCarimbos extends StatelessWidget {
  const TelaCarimbos({super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final carimbos = PassaporteExemplo.carimbos;
    final recebidos = contarRecebidos(carimbos);
    final guardados = PassaporteExemplo.guardadosNoCelular;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            MedidasRota.margemTela - 4,
            MedidasRota.espacoG,
            MedidasRota.margemTela - 4,
            MedidasRota.espacoG,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Carimbos',
                        style: tema.textTheme.displaySmall,
                      ),
                    ),
                  ),
                  Semantics(
                    label: '$recebidos de ${carimbos.length} carimbos',
                    excludeSemantics: true,
                    child: Text(
                      '$recebidos de ${carimbos.length}',
                      style: tema.textTheme.headlineLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Passaporte digital da Rota da Luz',
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: TipografiaRota.negrito,
                ),
              ),
              if (guardados > 0) ...[
                const SizedBox(height: MedidasRota.espacoM),
                CaixaDeAviso(
                  icone: Icons.schedule,
                  texto:
                      '$guardados ${guardados == 1 ? 'carimbo guardado' : 'carimbos guardados'} '
                      'no celular. ${guardados == 1 ? 'Envia' : 'Enviam'} '
                      'sozinho${guardados == 1 ? '' : 's'} quando houver sinal.',
                  textoEmNegrito: true,
                ),
              ],
              const SizedBox(height: MedidasRota.espacoG),
              _GradeDeCarimbos(carimbos: carimbos),
              const SizedBox(height: MedidasRota.espacoG),
              OutlinedButton.icon(
                onPressed: () => context.push(Rotas.lerQr),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: const Icon(Icons.qr_code_2, size: 28),
                label: const FittedBox(
                  child: Text('Carimbo não chegou? Ler QR'),
                ),
              ),
              const SizedBox(height: MedidasRota.espacoM),
              CartaoDeLink(
                icone: Icons.verified_user_outlined,
                titulo: 'Certificado',
                descricao: 'Liberado ao chegar em Aparecida',
                aoTocar: () => context.push(Rotas.certificado),
                destaque: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Os 9 carimbos em 3 colunas, na ordem da rota.
class _GradeDeCarimbos extends StatelessWidget {
  const _GradeDeCarimbos({required this.carimbos});

  final List<Carimbo> carimbos;

  @override
  Widget build(BuildContext context) {
    const colunas = 3;
    const espaco = MedidasRota.espacoM;
    final linhas = <Widget>[];

    for (var i = 0; i < carimbos.length; i += colunas) {
      final fim = (i + colunas).clamp(0, carimbos.length);
      final daLinha = carimbos.sublist(i, fim);
      if (linhas.isNotEmpty) linhas.add(const SizedBox(height: espaco));
      linhas.add(
        Row(
          children: [
            for (var j = 0; j < colunas; j++) ...[
              if (j > 0) const SizedBox(width: espaco),
              Expanded(
                child: j < daLinha.length
                    ? SeloDeCarimbo(
                        key: ValueKey('selo-${daLinha[j].id}'),
                        carimbo: daLinha[j],
                        aoTocar: daLinha[j].recebido
                            ? () => context.push(Rotas.carimboDe(daLinha[j].id))
                            : null,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(children: linhas);
  }
}
