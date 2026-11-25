import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// Cartão laranja de alerta do trecho, ex.: "Trecho de rodovia em 2,3 km".
///
/// No Sol é laranja com texto preto; na Noite é escuro com borda e ícone
/// laranja. Laranja é o alerta do app: o vermelho fica só para o SOS.
class AvisoDeAlerta extends StatelessWidget {
  const AvisoDeAlerta({
    super.key,
    required this.texto,
    this.titulo,
    this.icone = Icons.warning_amber_rounded,
  });

  final String? titulo;
  final String texto;
  final IconData icone;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final tema = Theme.of(context);
    final noite = tema.brightness == Brightness.dark;
    final corTitulo = noite ? p.texto : CoresRota.tinta;
    final corTexto = noite ? p.textoSecundario : CoresRota.tinta;
    final titulo = this.titulo;

    return Semantics(
      container: true,
      label: 'Alerta',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.fundoAlerta,
          borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
          border: Border.all(
            color: noite ? p.alerta : CoresRota.tinta,
            width: MedidasRota.borda,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MedidasRota.espacoM,
            MedidasRota.espacoM,
            MedidasRota.espacoG,
            MedidasRota.espacoM,
          ),
          child: Row(
            children: [
              Icon(icone, size: 34, color: noite ? p.alerta : CoresRota.tinta),
              const SizedBox(width: MedidasRota.espacoM),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (titulo != null)
                      Text(
                        titulo,
                        style: tema.textTheme.titleLarge?.copyWith(
                          color: corTitulo,
                        ),
                      ),
                    Text(
                      texto,
                      style:
                          (titulo != null
                                  ? tema.textTheme.titleSmall
                                  : tema.textTheme.titleMedium)
                              ?.copyWith(color: corTexto, height: 1.35),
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
