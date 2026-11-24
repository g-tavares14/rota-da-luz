import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/barra_de_progresso.dart';
import '../../componentes/cabecalho_de_etapa.dart';
import '../../componentes/caixa_de_marcar.dart';
import '../../componentes/item_com_estado.dart';
import '../../componentes/layout_de_formulario.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Uma parte do pacote offline e quanto ela pesa.
class ParteDoPacote {
  const ParteDoPacote(this.nome, this.megabytes);

  final String nome;
  final int megabytes;
}

/// Exemplo: os tamanhos de verdade vêm do pacote gerado com o GPX da
/// associação.
const partesDoPacote = [
  ParteDoPacote('Mapa offline das 7 etapas', 110),
  ParteDoPacote('9 cidades e pontos de carimbo', 8),
  ParteDoPacote('Água, comida e pouso no caminho', 46),
  ParteDoPacote('Contatos de emergência e primeiros socorros', 18),
];

/// Cadastro, passo 3 de 3: "Baixe a rota antes de sair".
///
/// Nesta entrega o download é simulado: a barra anda sozinha em [duracao].
class TelaPacote extends StatefulWidget {
  const TelaPacote({super.key, this.duracao = const Duration(seconds: 12)});

  /// Quanto tempo o download simulado leva do 0 ao 100%.
  final Duration duracao;

  @override
  State<TelaPacote> createState() => _TelaPacoteState();
}

class _TelaPacoteState extends State<TelaPacote>
    with SingleTickerProviderStateMixin {
  late final AnimationController _download = AnimationController(
    vsync: this,
    duration: widget.duracao,
  )..forward();

  bool _soNoWifi = true;

  static final int _totalMb = partesDoPacote.fold(
    0,
    (soma, parte) => soma + parte.megabytes,
  );

  @override
  void dispose() {
    _download.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _download,
      builder: (context, _) {
        final baixadoMb = (_download.value * _totalMb).floor();
        final pronto = _download.isCompleted;
        final segundosRestantes =
            (1 - _download.value) * widget.duracao.inMilliseconds / 1000;

        return LayoutDeFormulario(
          cabecalho: const CabecalhoDeEtapa(passo: 3),
          titulo: 'Baixe a rota antes de sair',
          subtitulo: 'Use o Wi-Fi. Depois, tudo funciona sem sinal.',
          conteudo: [
            _CartaoDoDownload(
              valor: _download.value,
              baixadoMb: baixadoMb,
              totalMb: _totalMb,
              segundosRestantes: segundosRestantes,
            ),
            const SizedBox(height: MedidasRota.espacoG - 4),
            for (final (i, parte) in partesDoPacote.indexed) ...[
              ItemComEstado(
                key: ValueKey('parte-$i'),
                texto: parte.nome,
                estado: _estadoDa(i, baixadoMb),
              ),
              const SizedBox(height: MedidasRota.espacoP),
            ],
            const SizedBox(height: MedidasRota.espacoP),
            CaixaDeMarcar(
              key: const ValueKey('so-no-wifi'),
              rotulo: 'Baixar só no Wi-Fi',
              marcada: _soNoWifi,
              aoMudar: (valor) => setState(() => _soNoWifi = valor),
            ),
          ],
          rodape: [
            Semantics(
              liveRegion: true,
              child: Text(
                pronto
                    ? 'Pronto. Pode sair do Wi-Fi.'
                    : 'Não saia do Wi-Fi até chegar a 100%.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: MedidasRota.espacoP + 4),
            FilledButton(
              onPressed: () => context.go(Rotas.largada),
              child: const Text('Continuar'),
            ),
          ],
        );
      },
    );
  }

  /// As partes baixam em ordem: pronta se o total já passou dela, em
  /// andamento se é a que está chegando agora.
  EstadoDoItem _estadoDa(int indice, int baixadoMb) {
    var inicio = 0;
    for (var i = 0; i < indice; i++) {
      inicio += partesDoPacote[i].megabytes;
    }
    final fim = inicio + partesDoPacote[indice].megabytes;
    if (baixadoMb >= fim) return EstadoDoItem.pronto;
    if (baixadoMb >= inicio) return EstadoDoItem.emAndamento;
    return EstadoDoItem.pendente;
  }
}

/// Texto do tempo que falta, ex.: "≈ 1 min no Wi-Fi".
String tempoRestante(double segundos) {
  if (segundos <= 0) return 'tudo no celular';
  final minutos = (segundos / 60).round();
  if (minutos < 1) return 'menos de 1 min no Wi-Fi';
  return '≈ $minutos min no Wi-Fi';
}

/// Cartão amarelo com a porcentagem, os megabytes e a barra.
class _CartaoDoDownload extends StatelessWidget {
  const _CartaoDoDownload({
    required this.valor,
    required this.baixadoMb,
    required this.totalMb,
    required this.segundosRestantes,
  });

  final double valor;
  final int baixadoMb;
  final int totalMb;
  final double segundosRestantes;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = PaletaRota.of(context);
    final cor = p.textoSobreCartaoDestaque;
    final pronto = valor >= 1;
    final porcento = (valor * 100).floor();
    final noite = tema.brightness == Brightness.dark;

    return Semantics(
      label: pronto
          ? 'Pacote baixado, $totalMb megabytes'
          : 'Baixando o pacote: $porcento por cento, $baixadoMb de $totalMb '
                'megabytes',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        decoration: BoxDecoration(
          color: p.cartaoDestaque,
          borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
          border: Border.all(
            color: noite ? p.destaque : p.borda,
            width: MedidasRota.borda,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              pronto ? 'PACOTE BAIXADO' : 'BAIXANDO O PACOTE',
              style: tema.textTheme.labelMedium?.copyWith(
                color: cor,
                fontSize: 15,
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Com letra grande no celular, o número encolhe em vez de
                // empurrar o resto para fora do cartão.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '$porcento%',
                      style: tema.textTheme.displayLarge?.copyWith(
                        color: cor,
                        fontSize: 54,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: MedidasRota.espacoM),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        pronto ? '$totalMb MB' : '$baixadoMb de $totalMb MB',
                        textAlign: TextAlign.end,
                        style: tema.textTheme.titleMedium?.copyWith(color: cor),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tempoRestante(segundosRestantes),
                        textAlign: TextAlign.end,
                        style: tema.textTheme.titleSmall?.copyWith(color: cor),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: MedidasRota.espacoP + 4),
            BarraDeProgresso(
              valor: valor,
              corPreenchimento: noite ? p.destaque : cor,
              corTrilho: noite ? p.fundo : p.superficie,
              corBorda: noite ? p.destaque : cor,
            ),
          ],
        ),
      ),
    );
  }
}
