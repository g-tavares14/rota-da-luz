/// Situação de uma etapa para o peregrino.
enum SituacaoDaEtapa { feita, hoje, futura }

class Etapa {
  const Etapa({
    required this.numero,
    required this.origem,
    required this.destino,
    required this.km,
    required this.situacao,
    this.detalhe,
  });

  final int numero;
  final String origem;
  final String destino;
  final int km;
  final SituacaoDaEtapa situacao;

  /// Complemento da linha de baixo, ex.: "feita em 16/11", "etapa longa".
  final String? detalhe;
}

/// Tipo de ponto pelo caminho. Define o ícone.
enum TipoDePonto { agua, comida, pouso, apoio, perigo, carimbo }

/// Um ponto de apoio perto do peregrino, como no cartão "Água · 1,2 km".
class PontoDeApoio {
  const PontoDeApoio({
    required this.tipo,
    required this.titulo,
    required this.descricao,
    required this.distanciaKm,
  });

  final TipoDePonto tipo;
  final String titulo;
  final String descricao;
  final double distanciaKm;
}

/// Um alerta do trecho, ex.: "Trecho de rodovia em 2,3 km".
class AlertaDoTrecho {
  const AlertaDoTrecho({required this.titulo, required this.texto});

  final String titulo;
  final String texto;
}

/// Tudo o que a aba Caminho mostra num momento da caminhada.
class MomentoDaCaminhada {
  const MomentoDaCaminhada({
    required this.etapa,
    required this.totalDeEtapas,
    required this.proximoPonto,
    required this.faltaKm,
    required this.tempoEstimado,
    required this.chegada,
    required this.feitoKm,
    required this.pontos,
    required this.alerta,
  });

  final Etapa etapa;
  final int totalDeEtapas;
  final String proximoPonto;
  final double faltaKm;

  /// Ex.: "≈ 3 h a pé".
  final String tempoEstimado;

  /// Ex.: "~15:40".
  final String chegada;
  final double feitoKm;
  final List<PontoDeApoio> pontos;
  final AlertaDoTrecho alerta;

  double get progresso => (feitoKm / etapa.km).clamp(0, 1);
}

/// Um ponto à frente na tela da etapa, ex.: "km 15,8 · Água · bica pública".
class PontoAFrente {
  const PontoAFrente({
    required this.km,
    required this.tipo,
    required this.texto,
  });

  final double km;
  final TipoDePonto tipo;
  final String texto;
}

/// Detalhe de uma etapa (tela "Etapa" do design).
class DetalheDaEtapa {
  const DetalheDaEtapa({
    required this.etapa,
    required this.horasAPe,
    required this.subidaM,
    required this.altitudeMinM,
    required this.altitudeMaxM,
    required this.perfil,
    required this.voceKm,
    required this.aFrente,
    required this.aviso,
  });

  final Etapa etapa;
  final int horasAPe;
  final int subidaM;
  final int altitudeMinM;
  final int altitudeMaxM;

  /// Altitudes (m) em pontos igualmente espaçados do km 0 ao fim.
  final List<double> perfil;

  /// Onde o peregrino está, ou null se não está nesta etapa.
  final double? voceKm;
  final List<PontoAFrente> aFrente;
  final String? aviso;
}

/// Dados injetados pelas prévias de interface, sem acessar os plugins do celular.
abstract interface class PreviaDaCaminhada {
  List<Etapa> get etapas;
  MomentoDaCaminhada get dia;
  MomentoDaCaminhada get noite;
  String get hora;
  String get anoitece;
  int get temperatura;
  DetalheDaEtapa detalhe(Etapa etapa);
}
