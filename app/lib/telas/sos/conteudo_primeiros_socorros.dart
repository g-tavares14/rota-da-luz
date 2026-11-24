import 'package:material_ui/material_ui.dart';

import '../../componentes/numeros_de_emergencia.dart';

/// Um assunto dos primeiros socorros: passos curtos e, no fim, quando
/// procurar ajuda.
class AssuntoDeSocorro {
  const AssuntoDeSocorro({
    required this.titulo,
    required this.icone,
    required this.passos,
    required this.quandoPedirAjuda,
    this.ligarPara,
  });

  final String titulo;
  final IconData icone;
  final List<String> passos;

  /// Último passo, em negrito. Se tem [ligarPara], aparece em vermelho com o
  /// botão de ligar embaixo.
  final String quandoPedirAjuda;
  final ServicoDeEmergencia? ligarPara;
}

/// Orientações gerais, escritas para ler rápido e sem internet.
///
/// Revisar com um profissional de saúde (ou com a associação) antes do
/// lançamento.
const assuntosDeSocorro = [
  AssuntoDeSocorro(
    titulo: 'Insolação e desidratação',
    icone: Icons.wb_sunny_outlined,
    passos: [
      'Leve para a sombra e afrouxe a roupa.',
      'Molhe a pele e abane. Pano úmido na nuca e nas axilas.',
      'Está consciente? Dê água aos poucos.',
    ],
    quandoPedirAjuda: 'Confusão, vômito ou desmaio: ligue 192.',
    ligarPara: ServicoDeEmergencia.samu,
  ),
  AssuntoDeSocorro(
    titulo: 'Bolhas nos pés',
    icone: Icons.healing_outlined,
    passos: [
      'Bolha fechada: não estoure. Proteja com curativo ou gaze.',
      'Bolha aberta: lave com água e sabão e cubra com curativo limpo.',
      'Troque a meia molhada e deixe o pé secar nas paradas.',
    ],
    quandoPedirAjuda:
        'Pus, vermelhidão que se espalha ou febre: procure um posto de saúde.',
  ),
  AssuntoDeSocorro(
    titulo: 'Torção ou entorse',
    icone: Icons.directions_walk,
    passos: [
      'Pare e não force o pé.',
      'Compressa fria por 20 minutos, com um pano entre o gelo e a pele.',
      'Deixe a perna para cima e enfaixe sem apertar.',
    ],
    quandoPedirAjuda:
        'Não consegue pisar, o osso parece fora do lugar ou a dor é muito '
        'forte: ligue 193 para o resgate.',
    ligarPara: ServicoDeEmergencia.bombeiros,
  ),
  AssuntoDeSocorro(
    titulo: 'Picada de cobra ou escorpião',
    icone: Icons.pest_control_outlined,
    passos: [
      'Afaste-se do bicho. Não tente pegar nem matar.',
      'Lave com água e sabão. Não corte, não chupe e não amarre.',
      'Deite a pessoa, mantenha calma e parada. Tire anel e calçado '
          'apertado.',
    ],
    quandoPedirAjuda: 'Ligue 192: o soro só existe no hospital.',
    ligarPara: ServicoDeEmergencia.samu,
  ),
];
