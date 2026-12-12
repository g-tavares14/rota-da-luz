import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'api/cliente_api.dart';
import 'api/verificacao_api.dart';
import 'modelos/previa_da_caminhada.dart';
import 'navegacao/rotas.dart';
import 'offline/caminhada.dart';
import 'sessao/cliente_da_sessao.dart';
import 'sessao/cofre.dart';
import 'sessao/sessao.dart';
import 'tema/tema.dart';

/// Raiz do app: tema, idioma e navegação.
class RotaDaLuzApp extends StatefulWidget {
  const RotaDaLuzApp({
    super.key,
    this.modoTema = ThemeMode.system,
    this.localInicial = Rotas.boasVindas,
    this.api,
    this.sessao,
    this.previa,
  });

  /// Por enquanto segue o modo escuro do celular. A troca automática para a
  /// paleta Noite quando escurece vem numa próxima entrega.
  final ThemeMode modoTema;
  final String localInicial;

  /// Cliente da API. Quando não é passado, o app cria um próprio e o fecha ao
  /// sair.
  final ClienteApi? api;

  /// Sessão já lida do celular (`main.dart`). Quando não é passada, o app
  /// começa sem ninguém dentro e guarda a sessão só na memória.
  final Sessao? sessao;

  /// O ponto de entrada ativa os serviços do aparelho. As prévias das
  /// telas podem rodar sem plugins, rede ou armazenamento persistente.
  final PreviaDaCaminhada? previa;

  @override
  State<RotaDaLuzApp> createState() => _RotaDaLuzAppState();
}

class _RotaDaLuzAppState extends State<RotaDaLuzApp> {
  late final ClienteApi _api;

  /// Se o [_api] foi criado aqui, e por isso é fechado aqui.
  late final bool _criouApi;
  late final Sessao _sessao;
  late final bool _criouSessao;
  late final GoRouter _roteador;
  Caminhada? _caminhada;
  late final _local = ValueNotifier(widget.localInicial);

  void _mudouTela() {
    // O roteador também notifica durante a montagem da primeira tela.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _roteador.routerDelegate.currentConfiguration.isNotEmpty) {
        _local.value = _roteador.state.uri.path;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    final api = widget.api;
    _criouApi = api == null;
    _api = api ?? ClienteApi();
    final sessao = widget.sessao;
    _criouSessao = sessao == null;
    _sessao = sessao ?? Sessao(cofre: CofreNaMemoria());
    final cliente = ClienteDaSessao(api: _api, sessao: _sessao);
    if (widget.previa == null) {
      _caminhada = Caminhada(_sessao, cliente);
      unawaited(_caminhada!.iniciar());
    }
    _roteador = criarRoteador(
      caminhada: _caminhada,
      previa: widget.previa,
      localInicial: widget.localInicial,
      verificacao: VerificacaoApi(_api),
      sessao: _sessao,
      clienteDaSessao: cliente,
    );
    _caminhada?.aoCarimbar = (slug) {
      if (mounted &&
          _roteador.routerDelegate.currentConfiguration.isNotEmpty &&
          const {
            Rotas.caminho,
            Rotas.mapa,
            Rotas.etapas,
            Rotas.carimbos,
          }.contains(_roteador.state.uri.path)) {
        unawaited(_roteador.push<void>(Rotas.carimboDe(slug)));
      }
    };
    if (widget.previa == null) _roteador.routerDelegate.addListener(_mudouTela);
  }

  @override
  void dispose() {
    _roteador.routerDelegate.removeListener(_mudouTela);
    _local.dispose();
    _roteador.dispose();
    _caminhada?.dispose();
    if (_criouSessao) _sessao.dispose();
    if (_criouApi) _api.fechar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Rota da Luz',
      debugShowCheckedModeBanner: false,
      theme: TemaRota.sol,
      darkTheme: TemaRota.noite,
      themeMode: widget.modoTema,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _roteador,
      builder: widget.previa != null
          ? null
          : (context, child) => ListenableBuilder(
              listenable: _local,
              child: child,
              builder: (context, conteudo) {
                final local = _local.value;
                final mostrar =
                    {
                      Rotas.boasVindas,
                      Rotas.entrar,
                      Rotas.codigo,
                      Rotas.cadastro,
                      Rotas.primeirosSocorros,
                      Rotas.lerQr,
                      Rotas.chegada,
                      Rotas.tudoBem,
                    }.contains(local) ||
                    local.startsWith('/carimbo/');
                return Column(
                  children: [
                    if (mostrar)
                      Material(
                        color: PaletaRota.of(context).sos,
                        child: SafeArea(
                          bottom: false,
                          child: SizedBox(
                            width: double.infinity,
                            child: TextButton(
                              onPressed: () => _roteador.push<void>(Rotas.sos),
                              style: TextButton.styleFrom(
                                foregroundColor: PaletaRota.of(context)
                                    .textoSobreSos,
                              ),
                              child: const Text('SOS · Pedir ajuda'),
                            ),
                          ),
                        ),
                      ),
                    Expanded(child: conteudo!),
                  ],
                );
              },
            ),
    );
  }
}
