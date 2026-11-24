import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/botao_segurar.dart';
import '../../componentes/botao_voltar.dart';
import '../../componentes/linha_com_icone.dart';
import '../../componentes/numeros_de_emergencia.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';
import 'dados_de_exemplo.dart';

/// Pedir ajuda: segurar o botão por 3 segundos manda a posição para o
/// contato de emergência e para a associação.
///
/// Só visual: completar o toque abre a tela de alerta enviado, mas nada é
/// enviado ainda.
class TelaSos extends StatelessWidget {
  const TelaSos({super.key});

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    const negrito = TextStyle(fontWeight: TipografiaRota.extraNegrito);

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                MedidasRota.margemTela,
                MedidasRota.espacoG,
                MedidasRota.margemTela,
                MedidasRota.espacoM,
              ),
              sliver: SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const BotaoVoltar.fechar(),
                        const SizedBox(width: MedidasRota.espacoM),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              'Pedir ajuda',
                              style: textos.headlineLarge,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: MedidasRota.espacoG),
                    Text(
                      'Segure o botão por 3 segundos. Se soltar antes, nada é '
                      'enviado.',
                      style: textos.bodyLarge,
                    ),
                    const SizedBox(height: MedidasRota.espacoG),
                    Center(
                      child: BotaoSegurar(
                        key: const ValueKey('botao-segurar-sos'),
                        aoCompletar: () =>
                            context.pushReplacement(Rotas.alertaEnviado),
                      ),
                    ),
                    const SizedBox(height: MedidasRota.espacoG),
                    LinhaComIcone(
                      icone: const Icon(Icons.location_on_outlined),
                      texto: Text.rich(
                        TextSpan(
                          style: textos.bodyLarge,
                          children: const [
                            TextSpan(text: 'Sua posição vai para '),
                            TextSpan(text: ExemploSos.contato, style: negrito),
                            TextSpan(text: ' e para a '),
                            TextSpan(text: 'associação', style: negrito),
                            TextSpan(text: '.'),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: MedidasRota.espacoM),
                    LinhaComIcone(
                      icone: const Icon(Icons.mail_outline),
                      texto: Text(
                        'Sem internet, vai por SMS. Sem sinal nenhum, sai '
                        'assim que o celular pegar.',
                        style: textos.bodyLarge,
                      ),
                    ),
                    const Spacer(),
                    const SizedBox(height: MedidasRota.espacoG),
                    Text('OU LIGUE DIRETO', style: textos.labelMedium),
                    const SizedBox(height: MedidasRota.espacoP + 2),
                    const NumerosDeEmergencia(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
