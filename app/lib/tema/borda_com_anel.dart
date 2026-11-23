import 'package:material_ui/material_ui.dart';

/// Borda de campo com um anel colorido por fora, como no design: o campo
/// focado ganha um anel amarelo e o campo com erro um anel laranja, sem
/// perder a borda escura de 3 dp (que garante o contraste).
class BordaComAnel extends OutlineInputBorder {
  const BordaComAnel({
    super.borderSide,
    super.borderRadius,
    super.gapPadding,
    required this.corAnel,
    this.larguraAnel = 4,
  });

  final Color corAnel;
  final double larguraAnel;

  @override
  BordaComAnel copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
    Color? corAnel,
    double? larguraAnel,
  }) {
    return BordaComAnel(
      borderSide: borderSide ?? this.borderSide,
      borderRadius: borderRadius ?? this.borderRadius,
      gapPadding: gapPadding ?? this.gapPadding,
      corAnel: corAnel ?? this.corAnel,
      larguraAnel: larguraAnel ?? this.larguraAnel,
    );
  }

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    final anel = borderRadius.toRRect(rect).inflate(larguraAnel / 2);
    canvas.drawRRect(
      anel,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = larguraAnel
        ..color = corAnel,
    );
    super.paint(
      canvas,
      rect,
      gapStart: gapStart,
      gapExtent: gapExtent,
      gapPercentage: gapPercentage,
      textDirection: textDirection,
    );
  }

  @override
  bool operator ==(Object other) =>
      super == other &&
      other is BordaComAnel &&
      other.corAnel == corAnel &&
      other.larguraAnel == larguraAnel;

  @override
  int get hashCode => Object.hash(super.hashCode, corAnel, larguraAnel);
}
