import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'api/cliente_api.dart';
import 'api/verificacao_api.dart';
import 'navegacao/rotas.dart';
import 'tema/tema.dart';

/// Raiz do app: tema, idioma e navegação.
class RotaDaLuzApp extends StatefulWidget {
  const RotaDaLuzApp({
    super.key,
    this.modoTema = ThemeMode.system,
    this.localInicial = Rotas.boasVindas,
    this.api,
  });

  /// Por enquanto segue o modo escuro do celular. A troca automática para a
  /// paleta Noite quando escurece vem numa próxima entrega.
  final ThemeMode modoTema;
  final String localInicial;

  /// Cliente da API. Quando não é passado, o app cria um próprio e o fecha ao
  /// sair.
  final ClienteApi? api;

  @override
  State<RotaDaLuzApp> createState() => _RotaDaLuzAppState();
}

class _RotaDaLuzAppState extends State<RotaDaLuzApp> {
  late final bool _criouApi = widget.api == null;
  late final ClienteApi _api = widget.api ?? ClienteApi();
  late final VerificacaoApi _verificacao = VerificacaoApi(_api);
  late final GoRouter _roteador = criarRoteador(
    localInicial: widget.localInicial,
    verificacao: _verificacao,
  );

  @override
  void dispose() {
    _roteador.dispose();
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
