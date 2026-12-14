import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../componentes/aviso_de_alerta.dart';
import '../componentes/caixa_de_aviso.dart';
import '../navegacao/rotas.dart';
import '../offline/pacote.dart';
import '../tema/tema.dart';
import 'avisos_da_rota.dart';
import 'publicacoes.dart';

String _brasilia(DateTime instante) {
  final hora = instante.toUtc().subtract(const Duration(hours: 3));
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(hora.day)}/${dois(hora.month)} às '
      '${dois(hora.hour)}:${dois(hora.minute)} (Brasília)';
}

Widget _cartao(Publicacao aviso) {
  final (tipo, icone) = switch (aviso.tipo) {
    'weather' => ('Clima', Icons.thunderstorm_outlined),
    'closure' => ('Trecho fechado', Icons.block),
    'detour' => ('Desvio', Icons.alt_route),
    _ => ('Geral', Icons.info_outline),
  };
  final titulo = '$tipo · ${aviso.titulo}';
  final texto = '${aviso.mensagem}\nVálido até ${_brasilia(aviso.vencimento)}';
  if (aviso.tipo == 'weather' || aviso.tipo == 'closure') {
    return AvisoDeAlerta(icone: icone, titulo: titulo, texto: texto);
  }
  return CaixaDeAviso(icone: icone, destaque: '$titulo\n', texto: texto);
}

/// Apenas esta seção ouve os prazos e a consulta. Uma mudança nos avisos
/// não precisa redesenhar o mapa, reiniciar o GPS ou alterar o SOS.
class SecaoDeAvisos extends StatelessWidget {
  const SecaoDeAvisos(
    this.avisos,
    this.pacote, {
    super.key,
    this.numero,
    this.todas = false,
  });

  final AvisosDaRota avisos;
  final Pacote pacote;
  final int? numero;
  final bool todas;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: avisos,
    builder: (context, _) {
      final copia = avisos.copia;
      final diverge = copia?.diverge(pacote) ?? false;
      final visiveis = avisos
          .ativos(pacote)
          .where((a) => todas || a.etapas.contains(numero));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MedidasRota.espacoP,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Avisos da associação',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          if (copia != null)
            Text('Última consulta: ${_brasilia(copia.consulta)}'),
          if (avisos.falhou)
            Text(
              copia == null
                  ? 'Não foi possível consultar os avisos.'
                  : 'Não foi possível atualizar. '
                        'Os avisos podem estar desatualizados.',
            ),
          if (diverge) ...[
            const Text(
              'A rota mudou. Confira o pacote para ver os avisos das etapas corretas.',
            ),
            OutlinedButton(
              onPressed: () => context.push(Rotas.pacote),
              child: const Text('Verificar pacote'),
            ),
          ],
          if (todas || numero != null) ...[
            if (copia != null && !diverge && !avisos.falhou && visiveis.isEmpty)
              Text(
                todas
                    ? 'Nenhum aviso ativo.'
                    : 'Nenhum aviso ativo nesta etapa.',
              ),
            for (final aviso in visiveis) ...[
              if (todas)
                for (final n in aviso.etapas)
                  _linkDaEtapa(context, pacote.etapas[n - 1]),
              _cartao(aviso),
            ],
          ] else
            const Text('Sem posição. Consulte os avisos por etapa.'),
          if (!todas)
            OutlinedButton(
              onPressed: () => context.push(Rotas.avisos),
              child: const Text('Etapas com avisos'),
            ),
          TextButton(
            onPressed: avisos.consultando ? null : avisos.atualizar,
            child: Text(
              avisos.consultando ? 'Consultando avisos…' : 'Atualizar avisos',
            ),
          ),
        ],
      );
    },
  );

  Widget _linkDaEtapa(BuildContext context, EtapaLocal etapa) => TextButton(
    onPressed: () => context.push(Rotas.etapa(etapa.numero)),
    child: Text('Etapa ${etapa.numero} · ${etapa.origem} → ${etapa.destino}'),
  );
}
