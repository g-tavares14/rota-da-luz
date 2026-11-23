import 'package:material_ui/material_ui.dart';

import 'borda_com_anel.dart';
import 'cores.dart';
import 'medidas.dart';
import 'tipografia.dart';

export 'borda_com_anel.dart';
export 'cores.dart';
export 'medidas.dart';
export 'tipografia.dart';

/// Temas do app: [sol] (padrão) e [noite].
abstract final class TemaRota {
  static ThemeData get sol => _criar(PaletaRota.sol, Brightness.light);
  static ThemeData get noite => _criar(PaletaRota.noite, Brightness.dark);

  static ThemeData _criar(PaletaRota p, Brightness brilho) {
    final esquema = ColorScheme(
      brightness: brilho,
      primary: p.texto,
      onPrimary: p.fundo,
      secondary: p.destaque,
      onSecondary: p.textoSobreDestaque,
      tertiary: p.link,
      onTertiary: p.fundo,
      error: p.sos,
      onError: p.textoSobreSos,
      surface: p.superficie,
      onSurface: p.texto,
      onSurfaceVariant: p.textoSecundario,
      outline: p.borda,
      outlineVariant: p.borda,
    );
    final texto = TipografiaRota.textTheme(p.texto, p.textoSecundario);

    final bordaCampo = OutlineInputBorder(
      borderRadius: BorderRadius.circular(MedidasRota.raioCampo),
      borderSide: BorderSide(color: p.borda, width: MedidasRota.borda),
    );
    final formaBotao = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(MedidasRota.raioBotao),
    );
    const tamanhoBotao = Size(double.infinity, MedidasRota.alturaBotao);

    return ThemeData(
      useMaterial3: true,
      brightness: brilho,
      colorScheme: esquema,
      scaffoldBackgroundColor: p.fundo,
      fontFamily: TipografiaRota.familia,
      textTheme: texto,
      extensions: [p],
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: p.fundo,
        foregroundColor: p.texto,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: texto.titleLarge,
      ),
      // Botão principal: preto com texto branco no Sol, amarelo na Noite.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: brilho == Brightness.light ? p.texto : p.destaque,
          foregroundColor: brilho == Brightness.light
              ? p.fundo
              : p.textoSobreDestaque,
          minimumSize: tamanhoBotao,
          shape: formaBotao,
          textStyle: texto.labelLarge,
        ),
      ),
      // Botão secundário: contorno de 3dp.
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.texto,
          backgroundColor: p.superficie,
          minimumSize: tamanhoBotao,
          shape: formaBotao,
          side: BorderSide(color: p.borda, width: MedidasRota.borda),
          textStyle: texto.labelLarge,
        ),
      ),
      // Link de texto sublinhado, ex.: "Já tenho conta".
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.texto,
          minimumSize: const Size(
            MedidasRota.alvoMinimo,
            MedidasRota.alvoMinimo,
          ),
          textStyle: texto.titleLarge?.copyWith(
            decoration: TextDecoration.underline,
            decorationThickness: 2,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.superficie,
        constraints: const BoxConstraints(minHeight: MedidasRota.alvoMinimo),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: bordaCampo,
        enabledBorder: bordaCampo,
        // Foco: anel amarelo. Erro: anel laranja (vermelho é só do SOS).
        focusedBorder: BordaComAnel(
          borderSide: bordaCampo.borderSide,
          borderRadius: bordaCampo.borderRadius,
          corAnel: p.destaque,
        ),
        errorBorder: BordaComAnel(
          borderSide: bordaCampo.borderSide,
          borderRadius: bordaCampo.borderRadius,
          corAnel: p.alerta,
        ),
        focusedErrorBorder: BordaComAnel(
          borderSide: bordaCampo.borderSide,
          borderRadius: bordaCampo.borderRadius,
          corAnel: p.alerta,
        ),
        labelStyle: texto.titleMedium,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        hintStyle: texto.bodyLarge?.copyWith(color: p.textoSecundario),
        errorStyle: texto.bodyMedium?.copyWith(
          color: p.texto,
          fontWeight: TipografiaRota.negrito,
        ),
      ),
      cardTheme: CardThemeData(
        color: p.superficie,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
          side: BorderSide(color: p.borda, width: MedidasRota.borda),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.borda,
        thickness: MedidasRota.borda,
        space: MedidasRota.borda,
      ),
      iconTheme: IconThemeData(color: p.texto, size: 28),
    );
  }
}
