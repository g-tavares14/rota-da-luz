import '../../modelos/aviso.dart';

/// Momento de referência dos avisos de exemplo. Quando os avisos vierem do
/// banco do celular, a tela passa a usar `DateTime.now()`.
final momentoDosExemplos = DateTime(2027, 7, 14, 13, 0);

/// Avisos de exemplo do design, até existir o banco local.
final avisosDeExemplo = [
  Aviso(
    tipo: TipoDeAviso.calor,
    nivel: NivelDeAviso.atencao,
    titulo: 'Calor forte: até 34 °C',
    texto: 'Beba água a cada 20 min. Evite caminhar das 12h às 15h.',
    origem: OrigemDoAviso.associacao,
    momento: DateTime(2027, 7, 14, 7, 10),
  ),
  Aviso(
    tipo: TipoDeAviso.anoitecer,
    nivel: NivelDeAviso.informativo,
    titulo: 'Anoitece às 18:12',
    texto: 'Saindo até as 15h, você chega ao pouso com luz.',
    origem: OrigemDoAviso.automatico,
    momento: DateTime(2027, 7, 14, 11, 30),
  ),
  Aviso(
    tipo: TipoDeAviso.rodovia,
    nivel: NivelDeAviso.urgente,
    titulo: 'Rodovia em 2,3 km',
    texto: 'Use o acostamento, de frente para os carros.',
    origem: OrigemDoAviso.automatico,
    momento: momentoDosExemplos,
  ),
  Aviso(
    tipo: TipoDeAviso.desvio,
    nivel: NivelDeAviso.informativo,
    titulo: 'Desvio na etapa 6',
    texto: 'Ponte em obras perto de Pinda. Siga a sinalização provisória.',
    origem: OrigemDoAviso.associacao,
    momento: DateTime(2027, 7, 13, 16, 45),
  ),
];
