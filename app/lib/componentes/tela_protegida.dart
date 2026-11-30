import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Canal com o Android para ligar e desligar a proteção da tela.
const canalDaTelaProtegida = MethodChannel('rota_da_luz/tela_protegida');

/// Protege a tela enquanto [child] estiver aberto: no Android, liga o
/// `FLAG_SECURE`, que bloqueia a captura de tela e deixa em branco a
/// miniatura na lista de apps recentes. Serve para telas que mostram o CPF.
///
/// No iPhone não há equivalente e nada acontece.
class TelaProtegida extends StatefulWidget {
  const TelaProtegida({super.key, required this.child});

  final Widget child;

  @override
  State<TelaProtegida> createState() => _TelaProtegidaState();
}

class _TelaProtegidaState extends State<TelaProtegida> {
  @override
  void initState() {
    super.initState();
    _proteger(true);
  }

  @override
  void dispose() {
    _proteger(false);
    super.dispose();
  }

  static Future<void> _proteger(bool ligar) async {
    try {
      await canalDaTelaProtegida.invokeMethod<void>('proteger', ligar);
    } on MissingPluginException {
      // iPhone, testes e desktop: não há o canal, a tela segue sem proteção.
    } on PlatformException catch (erro) {
      debugPrint('Tela protegida não pôde mudar: ${erro.code}');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
