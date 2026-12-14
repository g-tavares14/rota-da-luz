import 'package:material_ui/material_ui.dart';

import '../telas/sos/tela_tudo_bem.dart';
import 'verificacao.dart';

/// Não empilha uma rota sobre o SOS. A pergunta só existe enquanto a
/// caminhada estiver em primeiro plano e as abas forem a tela atual.
class AbasDaCaminhada extends StatefulWidget {
  const AbasDaCaminhada(this.verificacao, this.abas, {super.key});
  final VerificacaoLocal verificacao;
  final Widget abas;

  @override
  State<AbasDaCaminhada> createState() => _AbasDaCaminhadaState();
}

class _AbasDaCaminhadaState extends State<AbasDaCaminhada> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.verificacao.abasVisiveis(ModalRoute.isCurrentOf(context) == true);
  }

  @override
  void dispose() {
    widget.verificacao.abasVisiveis(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final verificacao = widget.verificacao;
    return ListenableBuilder(
      listenable: verificacao,
      child: widget.abas,
      builder: (context, abas) {
        final perguntar = verificacao.pergunta;
        return PopScope(
          canPop: !perguntar,
          onPopInvokedWithResult: (saiu, _) {
            if (!saiu && perguntar) verificacao.responder();
          },
          child: Stack(
            children: [
              Offstage(offstage: perguntar, child: abas),
              if (perguntar)
                // Uma etapa pode ter seu próprio Navigator. Consumir o
                // voltar antes dele preserva a página por trás da pergunta.
                BackButtonListener(
                  onBackButtonPressed: () async {
                    if (!verificacao.pergunta) return false;
                    verificacao.responder();
                    return true;
                  },
                  child: TelaTudoBem(verificacao: verificacao),
                ),
            ],
          ),
        );
      },
    );
  }
}
