import 'package:material_ui/material_ui.dart';

import '../../componentes/botao_voltar.dart';
import '../../componentes/icone_e_texto.dart';
import '../../componentes/numeros_de_emergencia.dart';
import '../../componentes/secao_recolhivel.dart';
import '../../tema/tema.dart';
import 'conteudo_primeiros_socorros.dart';

/// Primeiros socorros para os problemas mais comuns na rota. O conteúdo
/// vem junto com o app, então funciona sem internet.
///
/// Um assunto aberto por vez; abre já no primeiro (insolação), o mais
/// comum na caminhada.
class TelaPrimeirosSocorros extends StatefulWidget {
  const TelaPrimeirosSocorros({super.key, this.assuntos = assuntosDeSocorro});
  final List<AssuntoDeSocorro> assuntos;

  @override
  State<TelaPrimeirosSocorros> createState() => _TelaPrimeirosSocorrosState();
}

class _TelaPrimeirosSocorrosState extends State<TelaPrimeirosSocorros> {
  int? _aberto = 0;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            MedidasRota.espacoG - 4,
            MedidasRota.espacoG,
            MedidasRota.espacoG - 4,
            MedidasRota.espacoG,
          ),
          children: [
            Row(
              children: [
                const BotaoVoltar(),
                const SizedBox(width: MedidasRota.espacoM - 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Primeiros socorros',
                          style: textos.headlineMedium,
                        ),
                      ),
                      Text('Funciona sem internet', style: textos.titleSmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: MedidasRota.espacoG - 4),
            for (final (i, assunto) in widget.assuntos.indexed) ...[
              if (i > 0) const SizedBox(height: MedidasRota.espacoM - 4),
              SecaoRecolhivel(
                key: ValueKey('assunto-$i'),
                titulo: assunto.titulo,
                icone: assunto.icone,
                aberta: _aberto == i,
                aoTocar: () =>
                    setState(() => _aberto = _aberto == i ? null : i),
                conteudo: _Passos(assunto: assunto),
              ),
            ],
            const SizedBox(height: MedidasRota.espacoG),
            Text(
              'Orientações gerais. Não substituem o atendimento de um '
              'profissional de saúde.',
              style: textos.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _Passos extends StatelessWidget {
  const _Passos({required this.assunto});

  final AssuntoDeSocorro assunto;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final estilo = Theme.of(context).textTheme.bodyLarge?.copyWith(
      color: p.texto,
      fontSize: 17,
      fontWeight: TipografiaRota.semiNegrito,
    );
    final ligarPara = assunto.ligarPara;
    final urgente = ligarPara != null;

    Widget passo(int numero, String texto, {bool destaque = false}) => Padding(
      padding: const EdgeInsets.only(bottom: MedidasRota.espacoM - 4),
      child: IconeETexto(
        icone: Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Bolinha(
            fundo: destaque && urgente ? p.sos : p.texto,
            cor: destaque && urgente ? p.textoSobreSos : p.fundo,
            texto: '$numero',
          ),
        ),
        texto: Text(
          texto,
          style: destaque
              ? estilo?.copyWith(fontWeight: TipografiaRota.extraNegrito)
              : estilo,
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, texto) in assunto.passos.indexed) passo(i + 1, texto),
        passo(
          assunto.passos.length + 1,
          assunto.quandoPedirAjuda,
          destaque: true,
        ),
        if (ligarPara != null) ...[
          const SizedBox(height: 4),
          BotaoLigar(servico: ligarPara),
        ],
      ],
    );
  }
}
