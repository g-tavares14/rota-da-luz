import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'sessao/cofre.dart';
import 'sessao/sessao.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Lê os tokens antes da primeira tela, para quem já entrou abrir direto
  // lá dentro. Enquanto isso, o celular mostra a tela de abertura.
  final sessao = await Sessao.carregar(CofreSeguro());
  runApp(RotaDaLuzApp(sessao: sessao, offline: true));
}
