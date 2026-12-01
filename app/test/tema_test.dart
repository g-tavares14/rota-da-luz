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

  group('PaletaRota', () {
    // As cores na ordem do construtor, para comparar paletas inteiras.
    List<Color> cores(PaletaRota p) => [
      p.fundo,
      p.superficie,
      p.texto,
      p.textoSecundario,
      p.borda,
      p.destaque,
      p.textoSobreDestaque,
      p.cartaoDestaque,
      p.textoSobreCartaoDestaque,
      p.link,
      p.alerta,
      p.textoSobreAlerta,
      p.fundoAlerta,
      p.sos,
      p.textoSobreSos,
    ];

    test('copyWith sem nada devolve as mesmas cores', () {
      expect(cores(PaletaRota.sol.copyWith()), cores(PaletaRota.sol));
    });

    test('copyWith troca só a cor pedida', () {
      final p = PaletaRota.sol.copyWith(sos: CoresRota.laranja);
      expect(p.sos, CoresRota.laranja);
      final antes = cores(PaletaRota.sol)..removeAt(13);
      final depois = cores(p)..removeAt(13);
      expect(depois, antes);
    });

    test('copyWith troca todas as cores', () {
      const noite = PaletaRota.noite;
      final p = PaletaRota.sol.copyWith(
        fundo: noite.fundo,
        superficie: noite.superficie,
        texto: noite.texto,
        textoSecundario: noite.textoSecundario,
        borda: noite.borda,
        destaque: noite.destaque,
        textoSobreDestaque: noite.textoSobreDestaque,
        cartaoDestaque: noite.cartaoDestaque,
        textoSobreCartaoDestaque: noite.textoSobreCartaoDestaque,
        link: noite.link,
        alerta: noite.alerta,
        textoSobreAlerta: noite.textoSobreAlerta,
        fundoAlerta: noite.fundoAlerta,
        sos: noite.sos,
        textoSobreSos: noite.textoSobreSos,
      );
      expect(cores(p), cores(noite));
    });

    test('lerp vai do Sol à Noite na troca de tema', () {
      const sol = PaletaRota.sol;
      const noite = PaletaRota.noite;
      expect(cores(sol.lerp(noite, 0)), cores(sol));
      expect(cores(sol.lerp(noite, 1)), cores(noite));
      expect(sol.lerp(null, 0.5), same(sol));
    });

    testWidgets('of usa a paleta do tema e cai no Sol sem ela', (tester) async {
      late PaletaRota comTema;
      late PaletaRota semTema;
      await tester.pumpWidget(
        Column(
          children: [
            Theme(
              data: TemaRota.noite,
              child: Builder(
                builder: (context) {
                  comTema = PaletaRota.of(context);
                  return const SizedBox();
                },
              ),
            ),
            Theme(
              data: ThemeData(),
              child: Builder(
                builder: (context) {
                  semTema = PaletaRota.of(context);
                  return const SizedBox();
                },
              ),
            ),
          ],
        ),
      );
      expect(comTema, same(PaletaRota.noite));
      expect(semTema, same(PaletaRota.sol));
    });
  });

  group('BordaComAnel', () {
    const borda = BordaComAnel(
      borderSide: BorderSide(width: 3),
      borderRadius: BorderRadius.all(Radius.circular(14)),
      corAnel: CoresRota.amareloLuz,
    );

    test('copyWith sem nada devolve uma borda igual', () {
      final copia = borda.copyWith();
      expect(copia, borda);
      expect(copia.hashCode, borda.hashCode);
    });

    test('copyWith troca o anel e mantém o resto', () {
      final erro = borda.copyWith(corAnel: CoresRota.laranja, larguraAnel: 6);
      expect(erro.corAnel, CoresRota.laranja);
      expect(erro.larguraAnel, 6);
      expect(erro.borderSide, borda.borderSide);
      expect(erro.borderRadius, borda.borderRadius);
      expect(erro, isNot(borda));
    });

    test('copyWith troca a borda de baixo', () {
      final outra = borda.copyWith(
        borderSide: const BorderSide(width: 1),
        borderRadius: BorderRadius.zero,
        gapPadding: 2,
      );
      expect(outra.borderSide.width, 1);
      expect(outra.borderRadius, BorderRadius.zero);
      expect(outra.gapPadding, 2);
      expect(outra.corAnel, borda.corAnel);
    });

    test('bordas com anel de cor diferente não são iguais', () {
      const laranja = BordaComAnel(
        borderSide: BorderSide(width: 3),
        borderRadius: BorderRadius.all(Radius.circular(14)),
        corAnel: CoresRota.laranja,
      );
      expect(laranja, isNot(borda));
      expect(borda == const OutlineInputBorder(), isFalse);
    });
  });
}
