import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/cabecalho_de_etapa.dart';
import '../../componentes/campo_de_texto.dart';
import '../../componentes/formatadores.dart';
import '../../componentes/layout_de_formulario.dart';
import '../../componentes/opcao_em_cartao.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// Como o peregrino vai fazer a rota.
enum ModoDeViagem { aPe, deBike }

/// Cadastro, passo 1 de 3: "Seus dados".
///
/// Nesta entrega a tela é só visual: confere se os campos estão preenchidos,
/// mas ainda não salva nada.
class TelaCadastro extends StatefulWidget {
  const TelaCadastro({super.key});

  @override
  State<TelaCadastro> createState() => _TelaCadastroState();
}

class _TelaCadastroState extends State<TelaCadastro> {
  final _formulario = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _documento = TextEditingController();
  final _contatoNome = TextEditingController();
  final _contatoTelefone = TextEditingController();
  ModoDeViagem _modo = ModoDeViagem.aPe;

  @override
  void dispose() {
    _nome.dispose();
    _documento.dispose();
    _contatoNome.dispose();
    _contatoTelefone.dispose();
    super.dispose();
  }

  String? _validarNome(String? valor) {
    final partes = (valor ?? '').trim().split(RegExp(r'\s+'));
    if (partes.length < 2 || partes.any((p) => p.isEmpty)) {
      return 'Escreva o nome completo, como vai sair no certificado.';
    }
    return null;
  }

  String? _validarDocumento(String? valor) {
    final texto = (valor ?? '').trim();
    if (texto.isEmpty) return 'Digite o seu CPF ou o número do passaporte.';
    final ehCpf = RegExp(r'^[\d.\-]+$').hasMatch(texto);
    if (ehCpf && contarDigitos(texto) != 11) {
      return 'O CPF tem 11 números.';
    }
    return null;
  }

  String? _validarContatoNome(String? valor) {
    if ((valor ?? '').trim().isEmpty) {
      return 'Diga quem avisar numa emergência.';
    }
    return null;
  }

  String? _validarContatoTelefone(String? valor) {
    final texto = valor ?? '';
    if (contarDigitos(texto) == 0) {
      return 'Digite o telefone do contato com o DDD.';
    }
    if (!telefoneCompleto(texto)) {
      return 'Confira o número: o DDD e mais 8 números (fixo) ou 9 '
          '(celular).';
    }
    return null;
  }

  void _continuar() {
    if (!(_formulario.currentState?.validate() ?? false)) return;
    // Provisório: as permissões (passo 2) e o perfil salvo vêm em outra
    // entrega. Até lá, segue direto para o app.
    context.go(Rotas.caminho);
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formulario,
      child: LayoutDeFormulario(
        cabecalho: const CabecalhoDeEtapa(passo: 1),
        titulo: 'Seus dados',
        subtitulo: 'Uma tela só. O nome sai igual no certificado.',
        conteudo: [
          const RotuloDeCampo('Nome completo'),
          CampoDeTexto(
            key: const ValueKey('campo-nome'),
            controlador: _nome,
            rotuloAcessivel: 'Nome completo',
            dica: 'Como no documento',
            teclado: TextInputType.name,
            maiusculas: TextCapitalization.words,
            preenchimentoAutomatico: const [AutofillHints.name],
            validador: _validarNome,
          ),
          const SizedBox(height: MedidasRota.espacoG),
          const RotuloDeCampo('CPF ou passaporte'),
          CampoDeTexto(
            key: const ValueKey('campo-documento'),
            controlador: _documento,
            rotuloAcessivel: 'CPF ou passaporte',
            dica: '000.000.000-00',
            mono: true,
            formatadores: const [FormatadorCpfOuPassaporte()],
            validador: _validarDocumento,
          ),
          const SizedBox(height: MedidasRota.espacoG),
          const RotuloDeCampo('Contato de emergência'),
          CampoDeTexto(
            key: const ValueKey('campo-contato-nome'),
            controlador: _contatoNome,
            rotuloAcessivel: 'Nome do contato de emergência',
            dica: 'Nome e parentesco',
            teclado: TextInputType.name,
            maiusculas: TextCapitalization.words,
            validador: _validarContatoNome,
          ),
          const SizedBox(height: MedidasRota.espacoM),
          CampoDeTexto(
            key: const ValueKey('campo-contato-telefone'),
            controlador: _contatoTelefone,
            rotuloAcessivel: 'Telefone do contato de emergência com DDD',
            dica: '(00) 00000-0000',
            teclado: TextInputType.phone,
            formatadores: [
              FilteringTextInputFormatter.allow(RegExp(r'[\d()\s-]')),
              const FormatadorTelefone(),
            ],
            acaoDoTeclado: TextInputAction.done,
            validador: _validarContatoTelefone,
          ),
          const SizedBox(height: MedidasRota.espacoG),
          const RotuloDeCampo('Como você vai fazer a rota?'),
          Row(
            children: [
              Expanded(
                child: OpcaoEmCartao(
                  key: const ValueKey('opcao-a-pe'),
                  rotulo: 'A pé',
                  icone: Icons.directions_walk,
                  selecionada: _modo == ModoDeViagem.aPe,
                  aoTocar: () => setState(() => _modo = ModoDeViagem.aPe),
                ),
              ),
              const SizedBox(width: MedidasRota.espacoM - 4),
              Expanded(
                child: OpcaoEmCartao(
                  key: const ValueKey('opcao-de-bike'),
                  rotulo: 'De bike',
                  icone: Icons.directions_bike,
                  selecionada: _modo == ModoDeViagem.deBike,
                  aoTocar: () => setState(() => _modo = ModoDeViagem.deBike),
                ),
              ),
            ],
          ),
        ],
        rodape: [
          FilledButton(onPressed: _continuar, child: const Text('Continuar')),
        ],
      ),
    );
  }
}
