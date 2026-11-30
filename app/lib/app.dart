import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'api/cliente_api.dart';
import 'api/verificacao_api.dart';
import 'navegacao/rotas.dart';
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

  @override
  void initState() {
    super.initState();
    final api = widget.api;
    _criouApi = api == null;
    _api = api ?? ClienteApi();
    final sessao = widget.sessao;
    _criouSessao = sessao == null;
    _sessao = sessao ?? Sessao(cofre: CofreNaMemoria());
    _roteador = criarRoteador(
      localInicial: widget.localInicial,
      verificacao: VerificacaoApi(_api),
      sessao: _sessao,
      clienteDaSessao: ClienteDaSessao(api: _api, sessao: _sessao),
    );
  }

  @override
  void dispose() {
    _roteador.dispose();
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
    );
  }
}
