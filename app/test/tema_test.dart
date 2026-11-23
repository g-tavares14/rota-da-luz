import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rota_da_luz/tema/tema.dart';

/// Contraste WCAG entre duas cores (1 a 21).
double contraste(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  // O design pede texto AAA (7:1). O texto do SOS é grande e em negrito,
  // então vale o AAA de texto grande (4,5:1). Bordas pedem 3:1.
  const aaa = 7.0;
  const aaaTextoGrande = 4.5;
  const bordas = 3.0;

  for (final (nome, p) in [
    ('Sol', PaletaRota.sol),
    ('Noite', PaletaRota.noite),
  ]) {
    group('Paleta $nome tem contraste suficiente', () {
      final pares = <String, (Color, Color, double)>{
        'texto no fundo': (p.texto, p.fundo, aaa),
        'texto na superfície': (p.texto, p.superficie, aaa),
        'texto secundário no fundo': (p.textoSecundario, p.fundo, aaa),
        'texto secundário na superfície': (
          p.textoSecundario,
          p.superficie,
          aaa,
        ),
        'link no fundo': (p.link, p.fundo, aaa),
        'link na superfície': (p.link, p.superficie, aaa),
        'texto no destaque': (p.textoSobreDestaque, p.destaque, aaa),
        'texto no cartão destaque': (
          p.textoSobreCartaoDestaque,
          p.cartaoDestaque,
          aaa,
        ),
        'texto no alerta': (p.textoSobreAlerta, p.fundoAlerta, aaa),
        'texto no SOS': (p.textoSobreSos, p.sos, aaaTextoGrande),
        'borda no fundo': (p.borda, p.fundo, bordas),
      };
      pares.forEach((descricao, par) {
        final (frente, fundo, minimo) = par;
        test(descricao, () {
          expect(contraste(frente, fundo), greaterThanOrEqualTo(minimo));
        });
      });
    });
  }

  test('os temas carregam a paleta certa', () {
    expect(TemaRota.sol.extension<PaletaRota>(), PaletaRota.sol);
    expect(TemaRota.noite.extension<PaletaRota>(), PaletaRota.noite);
    expect(TemaRota.sol.brightness, Brightness.light);
    expect(TemaRota.noite.brightness, Brightness.dark);
  });

  test('o tema usa a fonte Atkinson Hyperlegible Next', () {
    expect(
      TemaRota.sol.textTheme.bodyLarge?.fontFamily,
      TipografiaRota.familia,
    );
  });
}
