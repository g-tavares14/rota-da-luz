import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/cartao_de_atalho.dart';
import '../../componentes/linha_com_icone.dart';
import '../../componentes/numeros_de_emergencia.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';
import 'dados_de_exemplo.dart';

/// Depois de segurar o SOS: confirma o que foi enviado, mostra a posição
/// para ler ao atendente e o que fazer enquanto a ajuda chega.
///
/// Só visual: mostra sempre o caso "sem internet, foi por SMS" do design.
/// O botão de voltar do celular não fecha esta tela, para o alerta não
/// sumir por engano; sai só por "Cancelar alerta".
class TelaAlertaEnviado extends StatefulWidget {
  const TelaAlertaEnviado({super.key, this.enviadoEm});

  /// Hora do envio. Padrão: agora.
  final DateTime? enviadoEm;

  @override
  State<TelaAlertaEnviado> createState() => _TelaAlertaEnviadoState();
}

class _TelaAlertaEnviadoState extends State<TelaAlertaEnviado> {
  late final DateTime _enviadoEm = widget.enviadoEm ?? DateTime.now();

  String get _hora {
    String dois(int n) => n.toString().padLeft(2, '0');
    return '${dois(_enviadoEm.hour)}:${dois(_enviadoEm.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final textos = Theme.of(context).textTheme;

    return PopScope(
      canPop: false,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Cabecalho(hora: _hora),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    MedidasRota.espacoG - 4,
                    MedidasRota.espacoM,
                    MedidasRota.espacoG - 4,
                    MedidasRota.espacoM,
                  ),
                  children: [
                    const _OQueFoiEnviado(),
                    const SizedBox(height: MedidasRota.espacoP + 3),
                    const _LeiaParaOAtendente(),
                    const SizedBox(height: MedidasRota.espacoP + 3),
                    const NumerosDeEmergencia(preenchidos: true),
                    const SizedBox(height: MedidasRota.espacoP + 3),
                    CartaoDeAtalho(
                      icone: Icons.home_outlined,
                      titulo: 'Apoio mais perto: ${ExemploSos.apoioMaisPerto}',
                      subtitulo: ExemploSos.descricaoApoio,
                      aoTocar: () => ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          const SnackBar(
                            content: Text(
                              'O caminho até o apoio no mapa chega em breve.',
                            ),
                          ),
                        ),
                    ),
                    const SizedBox(height: MedidasRota.espacoP + 3),
                    CartaoDeAtalho(
                      icone: Icons.medical_services_outlined,
                      titulo: 'Primeiros socorros',
                      subtitulo: 'Funciona sem internet',
                      aoTocar: () => context.push(Rotas.primeirosSocorros),
                    ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    MedidasRota.espacoG - 4,
                    MedidasRota.espacoP,
                    MedidasRota.espacoG - 4,
                    MedidasRota.espacoM,
                  ),
                  child: OutlinedButton(
                    onPressed: () => context.pop(),
                    child: Text(
                      'Cancelar alerta: estou bem',
                      style: textos.labelLarge?.copyWith(color: p.texto),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Faixa vermelha do topo: "✓ Alerta enviado · 14:32 · por SMS".
class _Cabecalho extends StatelessWidget {
  const _Cabecalho({required this.hora});

  final String hora;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final textos = Theme.of(context).textTheme;
    final topo = MediaQuery.paddingOf(context).top;

    return Container(
      padding: EdgeInsets.fromLTRB(
        MedidasRota.espacoG - 4,
        topo + MedidasRota.espacoGG,
        MedidasRota.espacoG - 4,
        MedidasRota.espacoG - 4,
      ),
      decoration: BoxDecoration(
        color: p.sos,
        border: Border(
          bottom: BorderSide(color: p.borda, width: MedidasRota.borda),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Bolinha(
                fundo: p.textoSobreSos,
                cor: p.sos,
                icone: Icons.check,
                tamanho: 44,
              ),
              const SizedBox(width: MedidasRota.espacoM - 4),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Alerta enviado',
                    style: textos.headlineLarge?.copyWith(
                      color: p.textoSobreSos,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: MedidasRota.espacoP),
          Text(
            '$hora · por SMS, sem internet',
            style: textos.titleMedium?.copyWith(color: p.textoSobreSos),
          ),
        ],
      ),
    );
  }
}

/// Lista do que já saiu e do que ainda espera internet.
class _OQueFoiEnviado extends StatelessWidget {
  const _OQueFoiEnviado();

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final estilo = Theme.of(context).textTheme.titleSmall
        ?.copyWith(fontSize: 17, fontWeight: TipografiaRota.semiNegrito);

    Widget feito(String texto) => LinhaComIcone(
      icone: Bolinha(fundo: p.texto, cor: p.fundo, icone: Icons.check),
      texto: Text(texto, style: estilo),
    );

    return Container(
      padding: const EdgeInsets.all(MedidasRota.espacoM),
      decoration: BoxDecoration(
        color: p.superficie,
        borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
        border: Border.all(color: p.borda, width: MedidasRota.borda),
      ),
      child: Column(
        children: [
          feito('SMS com sua posição para ${ExemploSos.contato}'),
          const SizedBox(height: MedidasRota.espacoM - 4),
          feito('Associação avisada por SMS'),
          const SizedBox(height: MedidasRota.espacoM - 4),
          LinhaComIcone(
            icone: const Icon(Icons.schedule, size: 30),
            texto: Text(
              'Posição ao vivo: liga quando houver internet',
              style: estilo,
            ),
          ),
        ],
      ),
    );
  }
}

/// Cartão amarelo com as coordenadas em letra grande, para ditar ao
/// atendente do 193/192/190.
class _LeiaParaOAtendente extends StatelessWidget {
  const _LeiaParaOAtendente();

  static String _coordenada(double valor) => valor.toStringAsFixed(4);

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final textos = Theme.of(context).textTheme;
    final cor = p.textoSobreCartaoDestaque;
    final coordenadas =
        '${_coordenada(ExemploSos.latitude)}, '
        '${_coordenada(ExemploSos.longitude)}';

    return Container(
      padding: const EdgeInsets.all(MedidasRota.espacoM),
      decoration: BoxDecoration(
        color: p.cartaoDestaque,
        borderRadius: BorderRadius.circular(MedidasRota.raioCartao),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.light
              ? p.borda
              : p.destaque,
          width: MedidasRota.borda,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'LEIA PARA O ATENDENTE',
            style: textos.labelMedium?.copyWith(color: cor),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              coordenadas,
              key: const ValueKey('coordenadas'),
              semanticsLabel: 'Coordenadas: $coordenadas',
              style: TipografiaRota.mono.copyWith(
                fontSize: 32,
                color: cor,
                letterSpacing: 1,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            ExemploSos.ondeEsta,
            style: textos.titleSmall?.copyWith(color: cor, fontSize: 17),
          ),
        ],
      ),
    );
  }
}
