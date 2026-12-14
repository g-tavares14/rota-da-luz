import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../api/cliente_api.dart';
import '../fila/banco_da_fila.dart';
import '../navegacao/rotas.dart';
import '../offline/caminhada.dart';
import 'ponto.dart';

bool _ganhou(Selo? selo) =>
    selo != null &&
    selo.metodo != 'manual' &&
    (selo.estado == 'pending' || selo.estado == 'sent');

String _situacao(Selo? selo) => switch (selo?.estado) {
  'rejected' => switch (selo?.motivo) {
    'invalid_point' => 'Ponto desconhecido. Atualize o pacote.',
    'invalid_recorded_at' => 'Data inválida. Confira o relógio do celular.',
    'outside_radius' => 'Fora do raio. Use o QR do ponto.',
    'invalid_stamp' => 'Comprovante inválido. Confira o código do ponto.',
    _ => 'Registro recusado. Faça uma nova leitura.',
  },
  'expired' => 'Envio expirado. Faça uma nova leitura.',
  'sent' =>
    selo?.metodo == 'manual' ? 'Enviado para revisão da associação' : 'Enviado',
  'pending' =>
    selo?.metodo == 'manual'
        ? 'Pedido guardado para revisão'
        : 'Guardado no celular',
  _ => 'A visitar',
};

class Passaporte extends StatelessWidget {
  const Passaporte(this.app, {super.key, this.slug});
  final Caminhada app;
  final String? slug;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final pontos = app.pacote?.carimbos ?? <PontoDeCarimbo>[];
      final selos = app.selos;
      Selo? selo(PontoDeCarimbo p) => selos[(p.slug, p.teste)];
      final ganhos = pontos.where((p) => _ganhou(selo(p))).length;
      final tema = Theme.of(context);
      final ponto = pontos.where((p) => p.slug == slug).firstOrNull;
      final atual = ponto == null ? null : selo(ponto);
      return Scaffold(
        appBar: AppBar(title: const Text('Passaporte')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
            children: [
              if (app.ensaio && slug == null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.workspace_premium_outlined),
                  title: const Text('Certificado de teste'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push<void>(Rotas.certificado),
                ),
              if (slug != null) ...[
                Icon(
                  _ganhou(atual) ? Icons.verified_rounded : Icons.info_outline,
                  size: 80,
                  color: tema.colorScheme.primary,
                ),
                const SizedBox(height: 20),
                Text(
                  _ganhou(atual)
                      ? 'Você ganhou o carimbo de ${ponto!.rotulo}'
                      : atual == null
                      ? 'Carimbo não encontrado'
                      : 'Pedido de ${ponto!.rotulo}',
                  style: tema.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                if (atual != null)
                  Text(_situacao(atual), textAlign: TextAlign.center),
                if (ponto?.teste == true)
                  const Text(
                    'Teste • Sem validade oficial',
                    textAlign: TextAlign.center,
                  ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => context.go(Rotas.carimbos),
                  child: const Text('Ver passaporte'),
                ),
                if (app.ensaio && ponto?.slug == 'aparecida')
                  OutlinedButton(
                    onPressed: () => context.push<void>(Rotas.chegada),
                    child: const Text('Ver chegada'),
                  ),
              ] else if (pontos.isEmpty) ...[
                const Text(
                  'Baixe o pacote da rota para ver os pontos de carimbo.',
                ),
                FilledButton(
                  onPressed: () => context.go(Rotas.caminho),
                  child: const Text('Ir para o caminho'),
                ),
              ] else ...[
                Text(
                  '$ganhos de ${pontos.length} carimbos',
                  style: tema.textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: ganhos / pontos.length),
                const SizedBox(height: 12),
                if (pontos.any((p) => p.teste))
                  const Text(
                    'Carimbos de teste não contam para o certificado oficial.',
                  ),
                if (app.erroCarimbo case final erro?) Text(erro),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => context.push<void>(Rotas.lerQr),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Ler QR ou digitar código'),
                ),
                for (final p in pontos)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      _ganhou(selo(p))
                          ? Icons.verified_rounded
                          : selo(p) == null
                          ? Icons.radio_button_unchecked
                          : Icons.schedule,
                      color: tema.colorScheme.primary,
                    ),
                    title: Text(p.rotulo),
                    subtitle: Text(
                      '${p.teste ? "Teste • " : ""}${_situacao(selo(p))}',
                    ),
                  ),
                const Divider(),
                Text(
                  app.regioes.ativas
                      ? 'Detecção em segundo plano ativa'
                      : 'Carimbo automático',
                  style: tema.textTheme.titleMedium,
                ),
                const Text(
                  'Com a localização em “Sempre”, o app verifica a entrada nos pontos mesmo fechado. Guarda a distância e a precisão, sem gravar sua trilha. Você também pode usar o QR sem GPS.',
                ),
                OutlinedButton(
                  onPressed: () async {
                    try {
                      if (await Geolocator.openAppSettings()) return;
                    } on Exception {
                      // Alguns aparelhos não aceitam o atalho.
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Abra os ajustes de localização do aparelho.',
                          ),
                        ),
                      );
                    }
                  },
                  child: const Text('Ajustes de localização'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class LeitorDeCarimbo extends StatefulWidget {
  const LeitorDeCarimbo(this.app, {super.key});
  final Caminhada app;
  @override
  State<LeitorDeCarimbo> createState() => _Leitor();
}

class _Leitor extends State<LeitorDeCarimbo> {
  bool camera = false;
  String? slug, erro;
  final codigo = TextEditingController();

  @override
  void dispose() {
    codigo.dispose();
    super.dispose();
  }

  void _registrar(Json dados) {
    if (widget.app.registrar(dados)) {
      context.pushReplacement(
        Rotas.carimboDe(
          dados['point']! as String,
          peloQr: dados['method'] == 'qr',
        ),
      );
    } else {
      setState(
        () => erro =
            widget.app.erroCarimbo ??
            'Este ponto já tem um registro ou a sessão está indisponível.',
      );
    }
  }

  Future<void> _ler(BarcodeCapture captura) async {
    final valor = captura.barcodes.firstOrNull?.rawValue;
    if (!mounted || !camera || valor == null) return;
    setState(() => camera = false);
    final app = widget.app;
    final pacote = app.pacote;
    final conta = app.sessao.credenciais?.contaId;
    if (pacote == null) return;
    for (final ponto in pacote.carimbos) {
      final dados = await ponto.porQr(valor);
      if (!mounted ||
          app.pacote != pacote ||
          conta != app.sessao.credenciais?.contaId) {
        return;
      }
      if (dados != null) return _registrar(dados);
    }
    setState(
      () => erro =
          'QR inválido para esta rota. Confira o ponto ou atualize o app.',
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.app,
    builder: (context, _) {
      final pontos = widget.app.pacote?.carimbos ?? <PontoDeCarimbo>[];
      final ponto = pontos.where((p) => p.slug == slug).firstOrNull;
      return Scaffold(
        appBar: AppBar(title: const Text('Registrar passagem')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
            children: [
              if (pontos.isEmpty)
                const Text('Baixe o pacote da rota antes de carimbar.')
              else ...[
                if (chaveDaAssociacao.isEmpty)
                  const Text(
                    'Leitura de QR indisponível nesta versão. Use o GPS ou digite o código impresso.',
                  )
                else if (camera) ...[
                  SizedBox(
                    height: 260,
                    child: MobileScanner(
                      onDetect: _ler,
                      errorBuilder: (context, error) => const Center(
                        child: Text(
                          'Câmera indisponível. Digite o código abaixo.',
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => camera = false),
                    child: const Text('Fechar câmera'),
                  ),
                ] else
                  FilledButton.icon(
                    onPressed: () => setState(() {
                      camera = true;
                      erro = null;
                    }),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Abrir câmera'),
                  ),
                if (erro != null)
                  Text(
                    erro!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 24),
                Text(
                  'Código impresso',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text(
                  'A associação precisa revisar seu pedido antes de confirmar o carimbo.',
                ),
                DropdownButtonFormField<String>(
                  key: ValueKey(widget.app.pacote),
                  initialValue: ponto?.slug,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Ponto de carimbo',
                  ),
                  items: [
                    for (final p in pontos)
                      DropdownMenuItem(value: p.slug, child: Text(p.rotulo)),
                  ],
                  onChanged: (valor) => setState(() => slug = valor),
                ),
                TextField(
                  controller: codigo,
                  keyboardType: TextInputType.number,
                  maxLength: 12,
                  decoration: const InputDecoration(
                    labelText: 'Código de 6 a 12 dígitos',
                  ),
                ),
                FilledButton(
                  onPressed: ponto == null
                      ? null
                      : () {
                          final dados = ponto.manual(codigo.text.trim());
                          if (dados == null) {
                            setState(() => erro = 'Digite de 6 a 12 números.');
                            return;
                          }
                          setState(() => camera = false);
                          _registrar(dados);
                        },
                  child: const Text('Guardar pedido'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
