import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/aviso_de_alerta.dart';
import '../../componentes/cartao_de_apoio.dart';
import '../../componentes/cartao_proximo_ponto.dart';
import '../../componentes/pilula.dart';
import '../../componentes/texto_de_trecho.dart';
import '../../modelos/previa_da_caminhada.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Aba Caminho: a etapa do dia, o próximo ponto e o que tem pela frente.
///
/// Só visual, com os dados de exemplo do design. Na paleta Noite a tela
/// mostra o momento "já escureceu" do design (lanterna, pouso e abrigo).
class TelaCaminho extends StatelessWidget {
  const TelaCaminho({super.key, required this.previa});
  final PreviaDaCaminhada previa;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final noite = tema.brightness == Brightness.dark;
    // Provisório: quando o GPS e o relógio entrarem, o momento vem deles.
    final momento = noite ? previa.noite : previa.dia;
    final etapa = momento.etapa;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            MedidasRota.espacoG - 4,
            MedidasRota.espacoG,
            MedidasRota.espacoG - 4,
            MedidasRota.espacoG,
          ),
          children: [
            // Wrap: se não couber numa linha (letra grande), a pílula desce.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: MedidasRota.espacoP,
              runSpacing: MedidasRota.espacoP,
              children: [
                _LinkDaEtapa(
                  texto: 'Etapa ${etapa.numero} de ${momento.totalDeEtapas}',
                  aoTocar: () => context.go(Rotas.etapas),
                ),
                const Pilula(
                  icone: Icons.signal_cellular_off,
                  texto: 'Sem sinal · salvo',
                  rotuloSemantico:
                      'Sem sinal. O mapa e os pontos estão salvos no celular.',
                ),
              ],
            ),
            const SizedBox(height: MedidasRota.espacoM),
            TextoDeTrecho(
              origem: etapa.origem,
              destino: etapa.destino,
              estilo: tema.textTheme.headlineSmall?.copyWith(fontSize: 21),
            ),
            const SizedBox(height: MedidasRota.espacoM),
            Wrap(
              spacing: MedidasRota.espacoP + 2,
              runSpacing: MedidasRota.espacoP,
              children: noite
                  ? [
                      Pilula(
                        icone: Icons.dark_mode_outlined,
                        texto: 'Noite · ${previa.hora}',
                      ),
                      Pilula(
                        icone: Icons.flashlight_on_outlined,
                        texto: 'Lanterna',
                        rotuloSemantico: 'Ligar a lanterna',
                        estilo: EstiloDePilula.destaque,
                        aoTocar: () => _avisarEmBreve(
                          context,
                          'A lanterna liga por aqui numa próxima entrega.',
                        ),
                      ),
                    ]
                  : [
                      Pilula(
                        icone: Icons.thermostat,
                        texto: '${previa.temperatura} °C',
                        rotuloSemantico:
                            'Calor: ${previa.temperatura} graus agora',
                        estilo: EstiloDePilula.alerta,
                      ),
                      Pilula(
                        icone: Icons.wb_twilight,
                        texto: 'Anoitece ${previa.anoitece}',
                      ),
                    ],
            ),
            const SizedBox(height: MedidasRota.espacoM),
            CartaoProximoPonto(
              lugar: momento.proximoPonto,
              faltaKm: momento.faltaKm,
              tempoEstimado: momento.tempoEstimado,
              chegada: momento.chegada,
              feitoKm: momento.feitoKm,
              totalKm: etapa.km.toDouble(),
              aoVerNoMapa: () => context.go(Rotas.mapa),
            ),
            for (final ponto in momento.pontos) ...[
              const SizedBox(height: MedidasRota.espacoP + 4),
              CartaoDeApoio(ponto: ponto),
            ],
            const SizedBox(height: MedidasRota.espacoP + 4),
            AvisoDeAlerta(
              titulo: momento.alerta.titulo,
              texto: momento.alerta.texto,
            ),
          ],
        ),
      ),
    );
  }

  static void _avisarEmBreve(BuildContext context, String texto) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }
}

/// "Etapa 4 de 7 ›": abre a lista de etapas.
class _LinkDaEtapa extends StatelessWidget {
  const _LinkDaEtapa({required this.texto, required this.aoTocar});

  final String texto;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$texto. Ver todas as etapas',
      excludeSemantics: true,
      child: InkWell(
        onTap: aoTocar,
        borderRadius: BorderRadius.circular(MedidasRota.raioCampo),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: MedidasRota.alvoMinimo),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(texto, style: Theme.of(context).textTheme.titleMedium),
              const Icon(Icons.chevron_right, size: 30),
            ],
          ),
        ),
      ),
    );
  }
}
