import 'package:material_ui/material_ui.dart';

import '../modelos/aviso.dart';
import '../tema/tema.dart';

/// Cartão de um aviso: ícone, título, texto e de onde veio / quando.
///
/// O urgente fica todo em laranja; o de atenção tem só o ícone em laranja.
/// O laranja sempre vem com ícone e texto (cor nunca sozinha).
class CartaoDeAviso extends StatelessWidget {
  const CartaoDeAviso({super.key, required this.aviso, required this.agora});

  final Aviso aviso;
  final DateTime agora;

  static IconData icone(TipoDeAviso tipo) => switch (tipo) {
    TipoDeAviso.rodovia => Icons.warning_amber_rounded,
    TipoDeAviso.calor => Icons.thermostat,
    TipoDeAviso.anoitecer => Icons.wb_twilight,
    TipoDeAviso.desvio => Icons.campaign_outlined,
    TipoDeAviso.geral => Icons.info_outline,
  };

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final noite = tema.brightness == Brightness.dark;
    final urgente = aviso.nivel == NivelDeAviso.urgente;
    final atencao = aviso.nivel == NivelDeAviso.atencao;

    final fundo = urgente ? p.fundoAlerta : p.superficie;
    // Na Noite o laranja vira contorno, porque o fundo continua escuro.
    final contorno = urgente && noite ? p.alerta : p.borda;
    final corTexto = urgente ? p.textoSobreAlerta : p.texto;
    final rodape = aviso.rodape(agora);

    return Semantics(
      container: true,
      label: [
        if (urgente) 'Urgente.',
        if (atencao) 'Atenção.',
        '${aviso.titulo}.',
        aviso.texto,
        rodape,
      ].join(' '),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fundo,
          borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
          border: Border.all(color: contorno, width: MedidasRota.borda),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (urgente)
                Icon(icone(aviso.tipo), size: 40, color: corTexto)
              else
                _CaixaDoIcone(icone: icone(aviso.tipo), alerta: atencao),
              const SizedBox(width: MedidasRota.espacoM - 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      aviso.titulo,
                      style: tema.textTheme.titleMedium?.copyWith(
                        color: corTexto,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      aviso.texto,
                      style: tema.textTheme.bodyMedium?.copyWith(
                        color: corTexto,
                        fontWeight: urgente ? TipografiaRota.semiNegrito : null,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      rodape,
                      style: tema.textTheme.titleSmall?.copyWith(
                        color: corTexto,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ícone dentro de um quadrado com contorno. Em laranja quando pede atenção.
class _CaixaDoIcone extends StatelessWidget {
  const _CaixaDoIcone({required this.icone, required this.alerta});

  final IconData icone;
  final bool alerta;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final noite = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: alerta ? p.fundoAlerta : p.superficie,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: alerta && noite ? p.alerta : p.borda,
          width: 2,
        ),
      ),
      child: Icon(
        icone,
        size: 22,
        color: alerta ? p.textoSobreAlerta : p.texto,
      ),
    );
  }
}
