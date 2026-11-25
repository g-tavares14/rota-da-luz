/// Distância em km no jeito brasileiro: "12,4 km", "27 km", "0,6 km".
String formatarKm(double km, {bool comUnidade = true}) {
  final inteiro = km == km.roundToDouble();
  final numero = inteiro
      ? km.round().toString()
      : km.toStringAsFixed(1).replaceAll('.', ',');
  return comUnidade ? '$numero km' : numero;
}
