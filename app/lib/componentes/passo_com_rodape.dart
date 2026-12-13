import 'package:material_ui/material_ui.dart';

import '../tema/tema.dart';

/// A lista rola sem deslocar as ações ou a faixa, quando houver.
class PassoComRodape extends StatelessWidget {
  const PassoComRodape({
    super.key,
    this.faixa,
    this.margemSuperior = MedidasRota.espacoG,
    this.alinhamento = CrossAxisAlignment.stretch,
    required this.conteudo,
    required this.rodape,
  });

  /// A faixa ocupa o topo e cuida da própria área segura.
  final Widget? faixa;
  final double margemSuperior;
  final CrossAxisAlignment alinhamento;
  final List<Widget> conteudo;
  final List<Widget> rodape;

  @override
  Widget build(BuildContext context) {
    final acoes = Padding(
      padding: const EdgeInsets.fromLTRB(
        MedidasRota.margemTela,
        MedidasRota.espacoP,
        MedidasRota.margemTela,
        MedidasRota.espacoM,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rodape,
      ),
    );
    final corpo = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?faixa,
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              MedidasRota.margemTela,
              margemSuperior,
              MedidasRota.margemTela,
              MedidasRota.espacoG,
            ),
            child: Column(crossAxisAlignment: alinhamento, children: conteudo),
          ),
        ),
        if (faixa == null) acoes else SafeArea(top: false, child: acoes),
      ],
    );
    return Scaffold(body: faixa == null ? SafeArea(child: corpo) : corpo);
  }
}
