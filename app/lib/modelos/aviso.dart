/// Um aviso para o peregrino: alerta automático do app (rodovia, calor,
/// anoitecer) ou recado da associação (desvio, obra).
///
/// Os avisos chegam quando há sinal e ficam salvos no celular.
class Aviso {
  const Aviso({
    required this.tipo,
    required this.nivel,
    required this.titulo,
    required this.texto,
    required this.origem,
    required this.momento,
  });

  final TipoDeAviso tipo;
  final NivelDeAviso nivel;
  final String titulo;
  final String texto;
  final OrigemDoAviso origem;
  final DateTime momento;

  /// "Automático · agora", "Associação · 07:10", "Associação · ontem".
  String rodape(DateTime agora) =>
      '${origem.rotulo} · ${quandoAconteceu(momento, agora)}';
}

/// O que o aviso trata. Cada tipo tem o seu ícone.
enum TipoDeAviso { rodovia, calor, anoitecer, desvio, geral }

/// Quanto o aviso pede atenção. Define a ordem na lista e o destaque.
enum NivelDeAviso {
  /// Perigo à frente agora (ex.: rodovia). Cartão inteiro em laranja.
  urgente,

  /// Cuidado no dia (ex.: calor forte). Ícone em laranja.
  atencao,

  /// Informação útil (ex.: horário do anoitecer, desvio).
  informativo,
}

enum OrigemDoAviso {
  automatico('Automático'),
  associacao('Associação');

  const OrigemDoAviso(this.rotulo);
  final String rotulo;
}

/// Os mais importantes primeiro; dentro do mesmo nível, os mais novos.
List<Aviso> ordenarAvisos(Iterable<Aviso> avisos) {
  return [...avisos]..sort((a, b) {
    final nivel = a.nivel.index.compareTo(b.nivel.index);
    return nivel != 0 ? nivel : b.momento.compareTo(a.momento);
  });
}

/// "agora" (menos de 1 min), a hora se foi hoje, "ontem", ou o dia (14/07).
String quandoAconteceu(DateTime momento, DateTime agora) {
  if (agora.difference(momento).inMinutes < 1) return 'agora';
  String doisDigitos(int n) => n.toString().padLeft(2, '0');
  final dia = DateTime(momento.year, momento.month, momento.day);
  final hoje = DateTime(agora.year, agora.month, agora.day);
  final dias = hoje.difference(dia).inDays;
  if (dias == 0) {
    return '${doisDigitos(momento.hour)}:${doisDigitos(momento.minute)}';
  }
  if (dias == 1) return 'ontem';
  return '${doisDigitos(momento.day)}/${doisDigitos(momento.month)}';
}
