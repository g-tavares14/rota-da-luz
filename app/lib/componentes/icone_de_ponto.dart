import 'package:material_ui/material_ui.dart';

import '../modelos/previa_da_caminhada.dart';

/// Ícone de cada tipo de ponto do caminho. Usado nos cartões, no mapa e na
/// lista "À frente", para o mesmo ponto ter sempre o mesmo desenho.
IconData iconeDoPonto(TipoDePonto tipo) => switch (tipo) {
  TipoDePonto.agua => Icons.water_drop_outlined,
  TipoDePonto.comida => Icons.restaurant,
  TipoDePonto.pouso => Icons.hotel,
  TipoDePonto.apoio => Icons.home_outlined,
  TipoDePonto.perigo => Icons.priority_high,
  TipoDePonto.carimbo => Icons.approval,
};
