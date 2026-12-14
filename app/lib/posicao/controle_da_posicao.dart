import 'package:material_ui/material_ui.dart';

import '../inatividade/verificacao.dart';
import 'posicao_da_caminhada.dart';

/// Aviso na própria tela: o SOS e a navegação continuam disponíveis
/// mesmo enquanto a pessoa lê ou decide não compartilhar.
class ControleDaPosicao extends StatelessWidget {
  const ControleDaPosicao(this.posicao, this.verificacao, {super.key});

  final VerificacaoLocal verificacao;

  final PosicaoDaCaminhada posicao;

  void _parar(BuildContext context, {bool encerrar = false}) {
    final ativo = posicao.compartilhando;
    if (encerrar) {
      posicao.encerrar();
    } else {
      posicao.parar();
    }
    if (ativo) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Envio interrompido. Sem sinal, a última posição pode continuar visível por até 10 minutos após a leitura.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: posicao,
    builder: (context, _) {
      final caminhada = posicao.caminhada;
      if (caminhada == null) {
        return OutlinedButton(
          onPressed: posicao.iniciar,
          child: const Text('Iniciar caminhada'),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (posicao.compartilhando) ...[
            Text(
              'Compartilhamento de posição ativo',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(posicao.situacao),
            FilledButton(
              onPressed: () => _parar(context),
              child: const Text('Parar de compartilhar'),
            ),
          ] else ...[
            const Text('Compartilhamento desligado neste celular'),
            if (posicao.podeCompartilhar)
              ExpansionTile(
                key: ObjectKey(caminhada),
                tilePadding: EdgeInsets.zero,
                title: const Text('Compartilhar minha posição nesta caminhada'),
                children: [
                  const Text(
                    'Para sua segurança, a associação recebe suas coordenadas, precisão e horário no máximo a cada 5 minutos, só com o app em primeiro plano. Sem sinal, a última leitura pode ser enviada depois.\n\n'
                    'Só o plantonista responsável por um SOS ativo aberto durante este compartilhamento pode ver a última posição, sem histórico. Não há monitoramento ao vivo.\n\n'
                    'Você pode parar aqui a qualquer hora. No celular, o envio para na hora e a pendência é apagada. A associação deixa de ver a posição quando recebe o aviso de parada ou, no máximo, 10 minutos após a leitura. A limpeza do servidor é feita a cada hora. Isso não encerra um SOS.',
                  ),
                  FilledButton(
                    onPressed: () => posicao.autorizar(caminhada),
                    child: const Text('Concordo em compartilhar'),
                  ),
                ],
              )
            else
              const Text(
                'Para compartilhar, permita a localização durante o uso.',
              ),
          ],
          ListenableBuilder(
            listenable: verificacao,
            builder: (context, _) {
              if (!verificacao.disponivel) {
                return const Text(
                  '“Tudo bem?” indisponível: o pacote não contém apoios oficiais.',
                );
              }
              return SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Perguntar se estou bem nesta caminhada'),
                subtitle: Text(
                  verificacao.ativa && verificacao.aguardandoGps
                      ? 'Verificação pausada: aguardando GPS'
                      : 'Após 2 h parado longe de apoios, o app pergunta se está tudo bem. Sem resposta em 15 min, o aviso fica só no celular. Não aciona o SOS. Bloquear a tela ou sair do app interrompe a contagem.',
                ),
                value: verificacao.ativa,
                onChanged: posicao.podeUsarGps || verificacao.ativa
                    ? (ligar) => verificacao.escolher(caminhada, ligar)
                    : null,
              );
            },
          ),
          TextButton(
            onPressed: () => _parar(context, encerrar: true),
            child: const Text('Cheguei ou quero encerrar a caminhada'),
          ),
        ],
      );
    },
  );
}
