import 'package:material_ui/material_ui.dart';

import '../componentes/tela_protegida.dart';
import '../offline/caminhada.dart';
import 'certificado.dart';

class TelaDoPedido extends StatelessWidget {
  const TelaDoPedido(this.app, {super.key});
  final Caminhada app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => TelaProtegida(
      child: Scaffold(
        appBar: AppBar(title: const Text('Certificado')),
        body: SafeArea(
          child: app.certificado == null
              ? const Center(child: Text('Aguardando os dados do celular.'))
              : _Pedido(app.certificado!),
        ),
      ),
    ),
  );
}

class _Pedido extends StatelessWidget {
  const _Pedido(this.servico);
  final CertificadoDaConta servico;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: servico,
    builder: (context, _) {
      final local = servico.pedido;
      final estado = local?.estado;
      final ocupado = servico.ocupado;
      final texto = Theme.of(context).textTheme;
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
        children: [
          Text('AMOSTRA SEM VALIDADE', style: texto.labelLarge),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(switch (estado) {
              'pending' => 'Pedido guardado no celular',
              'received' => 'Pedido recebido',
              'in_review' => 'Pedido em revisão',
              'approved' => 'Aprovado. Preparando o PDF.',
              'issued' => 'Certificado de teste disponível',
              'rejected' => 'Pedido recusado na revisão',
              'failed' => 'Erro no envio do pedido',
              _ => 'Chegada a Aparecida',
            }, style: texto.headlineSmall),
          ),
          const SizedBox(height: 12),
          if (estado == null || estado == 'failed') ...[
            if (servico.podePedir) ...[
              const Text(
                'Ao chegar a Aparecida, peça o certificado mesmo sem sinal. A API confere os carimbos das nove cidades. Este pedido não comprova a chegada.',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: ocupado ? null : servico.pedir,
                child: const Text('Pedir certificado de teste'),
              ),
            ] else
              const Text(
                'Entre com cadastro completo e baixe a rota com o ponto oficial de Aparecida. Carimbos provisórios não valem.',
              ),
          ] else if (estado == 'issued') ...[
            if (servico.imagem case final imagem?) ...[
              AspectRatio(
                aspectRatio: imagem.width / imagem.height,
                child: InteractiveViewer(
                  maxScale: 6,
                  child: RawImage(image: imagem, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 16),
              Builder(
                builder: (context) => FilledButton(
                  onPressed: ocupado
                      ? null
                      : () {
                          final caixa =
                              context.findRenderObject()! as RenderBox;
                          servico.compartilhar(
                            caixa.localToGlobal(Offset.zero) & caixa.size,
                          );
                        },
                  child: const Text('Compartilhar PDF'),
                ),
              ),
              const Text(
                'Você escolhe o destino. A cópia enviada fica fora do app.',
              ),
            ] else if (local!.baixado)
              FilledButton(
                onPressed: ocupado ? null : servico.abrir,
                child: const Text('Abrir PDF offline'),
              ),
            OutlinedButton(
              onPressed: ocupado ? null : () => servico.abrir(baixar: true),
              child: Text(local!.baixado ? 'Baixar de novo' : 'Baixar PDF'),
            ),
          ] else if (estado != 'rejected') ...[
            Text(
              estado == 'pending'
                  ? 'Ainda não há recibo da API. O app tentará enviar quando a conexão voltar.'
                  : 'Receber o pedido não significa que o PDF já está pronto.',
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: ocupado ? null : servico.consultar,
              child: const Text('Atualizar andamento'),
            ),
          ],
          if (ocupado) const LinearProgressIndicator(),
          if (servico.erro case final erro?)
            Semantics(liveRegion: true, child: Text(erro)),
        ],
      );
    },
  );
}
