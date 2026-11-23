import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'navegacao/rotas.dart';
import 'tema/tema.dart';

/// Raiz do app: tema, idioma e navegação.
class RotaDaLuzApp extends StatefulWidget {
  const RotaDaLuzApp({
    super.key,
    this.modoTema = ThemeMode.system,
    this.localInicial = Rotas.boasVindas,
  });

  /// Por enquanto segue o modo escuro do celular. A troca automática para a
  /// paleta Noite quando escurece vem numa próxima entrega.
  final ThemeMode modoTema;
  final String localInicial;

  @override
  State<RotaDaLuzApp> createState() => _RotaDaLuzAppState();
}

class _RotaDaLuzAppState extends State<RotaDaLuzApp> {
  late final GoRouter _roteador = criarRoteador(
    localInicial: widget.localInicial,
  );

  @override
  void dispose() {
    _roteador.dispose();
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
