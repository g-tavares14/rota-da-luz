import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/linha_com_icone.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Fim do cadastro: "Tudo pronto". Mostra o ponto de largada e o que
/// acontece ao tocar em "Iniciar peregrinação".
///
/// Nesta entrega o nome e a distância são de exemplo; o nome vem do perfil
/// salvo e a distância do GPS em entregas seguintes.
class TelaLargada extends StatelessWidget {
  const TelaLargada({
    super.key,
    this.primeiroNome = 'Ana',
    this.distancia = '120 m',
  });

  final String primeiroNome;

  /// Distância até o ponto de largada, ex.: "120 m".
  final String distancia;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TopoTudoPronto(primeiroNome: primeiroNome),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                MedidasRota.margemTela,
                MedidasRota.espacoG,
                MedidasRota.margemTela,
                MedidasRota.espacoG,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _CartaoPontoDeLargada(
                    lugar: 'Estação Estudantes',
                    cidade: 'Mogi das Cruzes',
                    distancia: distancia,
                  ),
                  const SizedBox(height: MedidasRota.espacoG),
                  Semantics(
                    header: true,
                    child: Text(
                      'Ao tocar em Iniciar',
                      style: tema.textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: MedidasRota.espacoM - 4),
                  LinhaComIcone(
                    icone: Icons.approval,
                    cor: PaletaRota.of(context).link,
                    texto: const TextSpan(
                      children: [
                        TextSpan(text: 'Você ganha o '),
                        TextSpan(
                          text: '1º carimbo',
                          style: TextStyle(
                            fontWeight: TipografiaRota.extraNegrito,
                          ),
                        ),
                        TextSpan(text: ': Mogi das Cruzes'),
                      ],
                    ),
                  ),
                  const SizedBox(height: MedidasRota.espacoM - 4),
                  const LinhaComIcone(
                    icone: Icons.timeline,
                    texto: TextSpan(text: 'A trilha GPS começa a ser gravada'),
                  ),
                  const SizedBox(height: MedidasRota.espacoM - 4),
                  const LinhaComIcone(
                    icone: Icons.battery_5_bar,
                    quartosDeVolta: 1,
                    texto: TextSpan(
                      text: 'GPS a cada poucos minutos, para poupar bateria',
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                MedidasRota.margemTela,
                MedidasRota.espacoP,
                MedidasRota.margemTela,
                MedidasRota.espacoM,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton.icon(
                    // Provisório: o carimbo e a gravação da trilha vêm com
                    // o backend. Por enquanto só abre o app.
                    onPressed: () => context.go(Rotas.caminho),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward, size: 28),
                    label: const Text('Iniciar peregrinação'),
                  ),
                  const SizedBox(height: MedidasRota.espacoM - 4),
                  OutlinedButton(
                    onPressed: () => _avisarEtapasEmBreve(context),
                    child: const Text('Ver as etapas antes'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // A lista de etapas é feita em outra entrega.
  void _avisarEtapasEmBreve(BuildContext context) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('A lista de etapas chega em breve.')),
      );
  }
}

/// Faixa amarela com o ✓ e "Tudo pronto, Ana!".
class _TopoTudoPronto extends StatelessWidget {
  const _TopoTudoPronto({required this.primeiroNome});

  final String primeiroNome;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = PaletaRota.of(context);
    // O topo amarelo usa sempre texto escuro, também na Noite.
    const corSobreAmarelo = CoresRota.tinta;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.destaque,
        border: const Border(
          bottom: BorderSide(color: CoresRota.tinta, width: MedidasRota.borda),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MedidasRota.margemTela,
            MedidasRota.espacoM,
            MedidasRota.margemTela,
            MedidasRota.espacoG,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(
                child: CircleAvatar(
                  radius: 36,
                  backgroundColor: corSobreAmarelo,
                  child: Icon(
                    Icons.check,
                    color: CoresRota.amareloLuz,
                    size: 40,
                  ),
                ),
              ),
              const SizedBox(height: MedidasRota.espacoM),
              Semantics(
                header: true,
                child: Text(
                  'Tudo pronto, $primeiroNome!',
                  style: tema.textTheme.displayLarge?.copyWith(
                    color: corSobreAmarelo,
                    fontSize: 38,
                  ),
                ),
              ),
              const SizedBox(height: MedidasRota.espacoM),
              Text(
                'Mapa, pontos de apoio e contatos estão no celular. Pode '
                'ficar sem sinal.',
                style: tema.textTheme.titleMedium?.copyWith(
                  color: corSobreAmarelo,
                  fontSize: 19,
                  fontWeight: TipografiaRota.negrito,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cartão "PONTO DE LARGADA" com o pino num círculo escuro.
class _CartaoPontoDeLargada extends StatelessWidget {
  const _CartaoPontoDeLargada({
    required this.lugar,
    required this.cidade,
    required this.distancia,
  });

  final String lugar;
  final String cidade;
  final String distancia;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = PaletaRota.of(context);

    return Semantics(
      label: 'Ponto de largada: $lugar, $cidade. Você está a $distancia.',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(MedidasRota.espacoM),
        decoration: BoxDecoration(
          color: p.superficie,
          borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
          border: Border.all(color: p.borda, width: MedidasRota.borda),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: p.texto,
              child: Icon(Icons.location_on_outlined, color: p.fundo, size: 26),
            ),
            const SizedBox(width: MedidasRota.espacoM + 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PONTO DE LARGADA', style: tema.textTheme.labelMedium),
                  const SizedBox(height: 2),
                  Text(lugar, style: tema.textTheme.headlineSmall),
                  const SizedBox(height: 2),
                  Text(
                    '$cidade · você está a $distancia',
                    style: tema.textTheme.bodyLarge?.copyWith(fontSize: 17),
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
