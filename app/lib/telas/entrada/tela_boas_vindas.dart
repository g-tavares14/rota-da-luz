import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Primeira tela do app. Leva para o cadastro ou para quem já tem conta.
class TelaBoasVindas extends StatelessWidget {
  const TelaBoasVindas({super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = PaletaRota.of(context);
    // O topo amarelo usa sempre texto escuro, também na Noite.
    const corSobreAmarelo = CoresRota.tinta;

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: p.destaque,
              border: const Border(
                bottom: BorderSide(
                  color: CoresRota.tinta,
                  width: MedidasRota.borda,
                ),
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  MedidasRota.margemTela,
                  MedidasRota.espacoGG,
                  MedidasRota.margemTela,
                  MedidasRota.espacoGG,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'APP DO PEREGRINO',
                      style: tema.textTheme.labelMedium?.copyWith(
                        color: corSobreAmarelo,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: MedidasRota.espacoP),
                    Text(
                      'Rota da Luz',
                      style: tema.textTheme.displayLarge?.copyWith(
                        color: corSobreAmarelo,
                      ),
                    ),
                    const SizedBox(height: MedidasRota.espacoM),
                    Text(
                      'De Mogi das Cruzes a Aparecida: cerca de 200 km, '
                      'a pé ou de bike.',
                      style: tema.textTheme.titleMedium?.copyWith(
                        color: corSobreAmarelo,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(MedidasRota.margemTela),
              child: Column(
                children: [
                  FilledButton.icon(
                    onPressed: () => context.push(Rotas.cadastro),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward, size: 28),
                    label: const Text('Começar'),
                  ),
                  const SizedBox(height: MedidasRota.espacoM),
                  TextButton(
                    onPressed: () => context.push(Rotas.entrar),
                    child: const Text('Já tenho conta'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
