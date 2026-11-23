import 'package:material_ui/material_ui.dart';

/// Cores base do design do Rota da Luz.
///
/// A paleta "Sol" é a padrão, pensada para leitura sob sol forte.
/// A paleta "Noite" é para caminhar depois que escurece.
/// Regra do design: cor nunca aparece sozinha, sempre com ícone ou texto,
/// e o vermelho é só para SOS e emergência.
abstract final class CoresRota {
  // Paleta Sol
  static const tinta = Color(0xFF111111);
  static const branco = Color(0xFFFFFFFF);
  static const grafite = Color(0xFF3D3D3D);
  static const papel = Color(0xFFF4F2EC);

  /// Marca e "agora" (aba ativa, próximo ponto, opção escolhida).
  static const amareloLuz = Color(0xFFFFD000);

  /// Rota, links e carimbos.
  static const azulRota = Color(0xFF0047BB);

  /// Alertas. Sempre com texto preto por cima.
  static const laranja = Color(0xFFFF7A00);

  /// Só SOS e emergência.
  static const vermelhoSos = Color(0xFFC8102E);

  // Paleta Noite
  static const preto = Color(0xFF000000);
  static const superficieNoite = Color(0xFF1A1A1A);
  static const bordaNoite = Color(0xFF5C5C5C);
  static const textoSecundarioNoite = Color(0xFFBDBDBD);
  static const azulNoite = Color(0xFF8AB4FF);
  static const laranjaNoite = Color(0xFFFF9A3C);
}

/// Cores com significado no app, uma versão para cada paleta.
///
/// Use `PaletaRota.of(context)` nas telas em vez das cores base, assim a
/// mesma tela funciona no Sol e na Noite.
@immutable
class PaletaRota extends ThemeExtension<PaletaRota> {
  const PaletaRota({
    required this.fundo,
    required this.superficie,
    required this.texto,
    required this.textoSecundario,
    required this.borda,
    required this.destaque,
    required this.textoSobreDestaque,
    required this.cartaoDestaque,
    required this.textoSobreCartaoDestaque,
    required this.link,
    required this.alerta,
    required this.textoSobreAlerta,
    required this.fundoAlerta,
    required this.sos,
    required this.textoSobreSos,
  });

  /// Fundo das telas.
  final Color fundo;

  /// Cartões, campos e barra de abas.
  final Color superficie;
  final Color texto;
  final Color textoSecundario;
  final Color borda;

  /// Amarelo Luz: marca, aba ativa, opção escolhida.
  final Color destaque;
  final Color textoSobreDestaque;

  /// Cartão principal (ex.: "Próximo ponto"). Amarelo no Sol, escuro com
  /// borda amarela na Noite.
  final Color cartaoDestaque;
  final Color textoSobreCartaoDestaque;

  final Color link;

  /// Laranja dos alertas (borda e ícone na Noite, fundo no Sol).
  final Color alerta;
  final Color textoSobreAlerta;
  final Color fundoAlerta;

  final Color sos;
  final Color textoSobreSos;

  static const sol = PaletaRota(
    fundo: CoresRota.branco,
    superficie: CoresRota.branco,
    texto: CoresRota.tinta,
    textoSecundario: CoresRota.grafite,
    borda: CoresRota.tinta,
    destaque: CoresRota.amareloLuz,
    textoSobreDestaque: CoresRota.tinta,
    cartaoDestaque: CoresRota.amareloLuz,
    textoSobreCartaoDestaque: CoresRota.tinta,
    link: CoresRota.azulRota,
    alerta: CoresRota.laranja,
    textoSobreAlerta: CoresRota.tinta,
    fundoAlerta: CoresRota.laranja,
    sos: CoresRota.vermelhoSos,
    textoSobreSos: CoresRota.branco,
  );

  static const noite = PaletaRota(
    fundo: CoresRota.preto,
    superficie: CoresRota.superficieNoite,
    texto: CoresRota.branco,
    textoSecundario: CoresRota.textoSecundarioNoite,
    borda: CoresRota.bordaNoite,
    destaque: CoresRota.amareloLuz,
    textoSobreDestaque: CoresRota.tinta,
    cartaoDestaque: CoresRota.superficieNoite,
    textoSobreCartaoDestaque: CoresRota.branco,
    link: CoresRota.azulNoite,
    alerta: CoresRota.laranjaNoite,
    textoSobreAlerta: CoresRota.branco,
    fundoAlerta: CoresRota.superficieNoite,
    sos: CoresRota.vermelhoSos,
    textoSobreSos: CoresRota.branco,
  );

  static PaletaRota of(BuildContext context) =>
      Theme.of(context).extension<PaletaRota>() ?? sol;

  @override
  PaletaRota copyWith({
    Color? fundo,
    Color? superficie,
    Color? texto,
    Color? textoSecundario,
    Color? borda,
    Color? destaque,
    Color? textoSobreDestaque,
    Color? cartaoDestaque,
    Color? textoSobreCartaoDestaque,
    Color? link,
    Color? alerta,
    Color? textoSobreAlerta,
    Color? fundoAlerta,
    Color? sos,
    Color? textoSobreSos,
  }) {
    return PaletaRota(
      fundo: fundo ?? this.fundo,
      superficie: superficie ?? this.superficie,
      texto: texto ?? this.texto,
      textoSecundario: textoSecundario ?? this.textoSecundario,
      borda: borda ?? this.borda,
      destaque: destaque ?? this.destaque,
      textoSobreDestaque: textoSobreDestaque ?? this.textoSobreDestaque,
      cartaoDestaque: cartaoDestaque ?? this.cartaoDestaque,
      textoSobreCartaoDestaque:
          textoSobreCartaoDestaque ?? this.textoSobreCartaoDestaque,
      link: link ?? this.link,
      alerta: alerta ?? this.alerta,
      textoSobreAlerta: textoSobreAlerta ?? this.textoSobreAlerta,
      fundoAlerta: fundoAlerta ?? this.fundoAlerta,
      sos: sos ?? this.sos,
      textoSobreSos: textoSobreSos ?? this.textoSobreSos,
    );
  }

  @override
  PaletaRota lerp(PaletaRota? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return PaletaRota(
      fundo: l(fundo, other.fundo),
      superficie: l(superficie, other.superficie),
      texto: l(texto, other.texto),
      textoSecundario: l(textoSecundario, other.textoSecundario),
      borda: l(borda, other.borda),
      destaque: l(destaque, other.destaque),
      textoSobreDestaque: l(textoSobreDestaque, other.textoSobreDestaque),
      cartaoDestaque: l(cartaoDestaque, other.cartaoDestaque),
      textoSobreCartaoDestaque: l(
        textoSobreCartaoDestaque,
        other.textoSobreCartaoDestaque,
      ),
      link: l(link, other.link),
      alerta: l(alerta, other.alerta),
      textoSobreAlerta: l(textoSobreAlerta, other.textoSobreAlerta),
      fundoAlerta: l(fundoAlerta, other.fundoAlerta),
      sos: l(sos, other.sos),
      textoSobreSos: l(textoSobreSos, other.textoSobreSos),
    );
  }
}
