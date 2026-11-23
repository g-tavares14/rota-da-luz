import 'package:material_ui/material_ui.dart';

/// Fontes do app. Os arquivos ficam em `assets/fontes/` para funcionar offline.
///
/// Atkinson Hyperlegible Next foi feita para leitura fácil (baixa visão,
/// sol forte, tela tremendo na caminhada). A versão Mono é para códigos e
/// documentos: código de verificação, CPF, telefone.
abstract final class TipografiaRota {
  static const familia = 'AtkinsonHyperlegibleNext';
  static const familiaMono = 'AtkinsonHyperlegibleMono';

  static const regular = FontWeight.w400;
  static const semiNegrito = FontWeight.w600;
  static const negrito = FontWeight.w700;
  static const extraNegrito = FontWeight.w800;

  /// Escala de texto do app. Os tamanhos são maiores que o padrão do
  /// Material porque o app é lido andando e no sol.
  static TextTheme textTheme(Color texto, Color textoSecundario) {
    TextStyle estilo(
      double tamanho,
      FontWeight peso, {
      double altura = 1.25,
      double espacamento = 0,
      Color? cor,
    }) => TextStyle(
      fontFamily: familia,
      fontSize: tamanho,
      fontWeight: peso,
      height: altura,
      letterSpacing: espacamento,
      color: cor ?? texto,
    );

    return TextTheme(
      // "Rota da Luz" na abertura.
      displayLarge: estilo(48, extraNegrito, altura: 1.05),
      // Números grandes, ex.: "12,4 km".
      displayMedium: estilo(40, extraNegrito, altura: 1.1),
      displaySmall: estilo(34, extraNegrito, altura: 1.1),
      // Título de tela, ex.: "Seus dados".
      headlineLarge: estilo(30, extraNegrito, altura: 1.15),
      // Nome de lugar no cartão principal.
      headlineMedium: estilo(26, extraNegrito, altura: 1.15),
      headlineSmall: estilo(22, extraNegrito),
      // Trecho do dia, ex.: "Paraibuna → Redenção da Serra".
      titleLarge: estilo(20, extraNegrito),
      // Título de cartão e rótulo de campo.
      titleMedium: estilo(18, extraNegrito),
      titleSmall: estilo(16, negrito),
      bodyLarge: estilo(18, regular, altura: 1.4),
      bodyMedium: estilo(16, regular, altura: 1.4, cor: textoSecundario),
      bodySmall: estilo(14, regular, altura: 1.4, cor: textoSecundario),
      // Texto de botão.
      labelLarge: estilo(20, extraNegrito),
      // Sobretítulo em caixa alta, ex.: "PRÓXIMO PONTO", "PASSO 1 DE 3".
      labelMedium: estilo(14, extraNegrito, espacamento: 1.5),
      // Rótulo das abas.
      labelSmall: estilo(15, negrito),
    );
  }

  /// Texto monoespaçado para códigos e documentos.
  static const mono = TextStyle(
    fontFamily: familiaMono,
    fontSize: 20,
    fontWeight: negrito,
    letterSpacing: 1,
  );
}
