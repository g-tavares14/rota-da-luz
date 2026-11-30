import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/falha_da_api.dart';
import '../../componentes/aviso_de_alerta.dart';
import '../../componentes/cabecalho_de_etapa.dart';
import '../../componentes/campo_de_texto.dart';
import '../../componentes/formatadores.dart';
import '../../componentes/layout_de_formulario.dart';
import '../../componentes/opcao_em_cartao.dart';
import '../../componentes/tela_protegida.dart';
import '../../modelos/perfil.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';
import 'regras_do_cadastro.dart';

/// Salva o cadastro na API e guarda a cópia no celular.
typedef SalvarCadastro = Future<void> Function(DadosDoCadastro dados);

/// O que a tela mostra quando a API não responde (seção 4.1 da
/// especificação do cadastro).
const avisoDeCadastroSemInternet =
    'Sem internet agora. Seus dados continuam aqui; toque em Continuar de '
    'novo.';

/// Cadastro, passo 1 de 3: "Seus dados".
///
/// "Continuar" confere os campos na tela e chama [salvar]
/// (`PUT /v1/me/profile`). Com `200` segue para as permissões; campos que a
/// API recusou ficam marcados com a mensagem dela; sem resposta, tudo o que
/// foi digitado continua na tela.
class TelaCadastro extends StatefulWidget {
  const TelaCadastro({super.key, required this.salvar});

  final SalvarCadastro salvar;

  @override
  State<TelaCadastro> createState() => _TelaCadastroState();
}

class _TelaCadastroState extends State<TelaCadastro> {
  final _formulario = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _cpf = TextEditingController();
  final _contatoNome = TextEditingController();
  final _contatoCelular = TextEditingController();
  ModoDeViagem _modo = ModoDeViagem.aPe;
  bool _salvando = false;

  /// Mensagens da API por campo (`fields`), pelo nome do campo na API.
  Map<String, String> _errosDaApi = const {};

  /// Erro que não é de um campo: sem internet, ou o modo de viagem.
  String? _aviso;

  @override
  void dispose() {
    _nome.dispose();
    _cpf.dispose();
    _contatoNome.dispose();
    _contatoCelular.dispose();
    super.dispose();
  }

  /// Mexer num campo tira o erro que a API deu para ele.
  ValueChanged<String> _limparErro(String campo) => (_) {
    if (_errosDaApi.containsKey(campo) || _aviso != null) {
      setState(() {
        _errosDaApi = {..._errosDaApi}..remove(campo);
        _aviso = null;
      });
    }
  };

  Future<void> _continuar() async {
    if (_salvando) return;
    setState(() {
      _errosDaApi = const {};
      _aviso = null;
    });
    if (!(_formulario.currentState?.validate() ?? false)) return;

    setState(() => _salvando = true);
    try {
      await widget.salvar(
        DadosDoCadastro(
          nomeCompleto: juntarEspacos(_nome.text),
          cpf: _cpf.text,
          contatoNome: juntarEspacos(_contatoNome.text),
          contatoCelular: _contatoCelular.text,
          modo: _modo,
        ),
      );
    } on FalhaDaApi catch (falha) {
      if (!mounted) return;
      setState(() {
        _salvando = false;
        if (falha is ErroDaApi && falha.campos.isNotEmpty) {
          _errosDaApi = falha.campos;
          _aviso = falha.campos['travel_mode'];
        } else {
          _aviso = falha.passageira
              ? avisoDeCadastroSemInternet
              : falha.mensagem;
        }
      });
      return;
    } catch (_) {
      if (mounted) setState(() => _salvando = false);
      rethrow;
    }
    if (!mounted) return;
    setState(() => _salvando = false);
    await context.push(Rotas.permissoes);
  }

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    final aviso = _aviso;
    // A tela mostra o CPF digitado: sem captura e sem miniatura (Android).
    return TelaProtegida(
      child: Form(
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
              validador: (valor) => conferirNomeCompleto(valor ?? ''),
              erro: _errosDaApi['full_name'],
              somenteLeitura: _salvando,
              aoMudar: _limparErro('full_name'),
            ),
            const SizedBox(height: MedidasRota.espacoG),
            const RotuloDeCampo('CPF'),
            CampoDeTexto(
              key: const ValueKey('campo-cpf'),
              controlador: _cpf,
              rotuloAcessivel: 'CPF',
              dica: '000.000.000-00',
              teclado: TextInputType.number,
              mono: true,
              formatadores: const [FormatadorCpf()],
              validador: (valor) => conferirCpf(valor ?? ''),
              erro: _errosDaApi['cpf'],
              somenteLeitura: _salvando,
              aoMudar: _limparErro('cpf'),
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
              validador: (valor) => conferirNomeDoContato(valor ?? ''),
              erro: _errosDaApi['emergency_contact.name'],
              somenteLeitura: _salvando,
              aoMudar: _limparErro('emergency_contact.name'),
            ),
            const SizedBox(height: MedidasRota.espacoM),
            CampoDeTexto(
              key: const ValueKey('campo-contato-celular'),
              controlador: _contatoCelular,
              rotuloAcessivel: 'Celular do contato de emergência com DDD',
              dica: '(00) 00000-0000',
              teclado: TextInputType.phone,
              formatadores: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d()\s-]')),
                const FormatadorTelefone(),
              ],
              acaoDoTeclado: TextInputAction.done,
              validador: (valor) => conferirCelularDoContato(valor ?? ''),
              erro: _errosDaApi['emergency_contact.phone'],
              somenteLeitura: _salvando,
              aoMudar: _limparErro('emergency_contact.phone'),
            ),
            const SizedBox(height: MedidasRota.espacoP),
            Text(
              'Só usamos este número se você acionar o SOS. Avise essa pessoa '
              'de que ela é o seu contato.',
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: p.textoSecundario),
            ),
            const SizedBox(height: MedidasRota.espacoG),
            const RotuloDeCampo('Como você vai fazer a rota?'),
            Row(
              children: [
                Expanded(
                  child: OpcaoEmCartao(
                    key: const ValueKey('opcao-a-pe'),
                    rotulo: ModoDeViagem.aPe.rotulo,
                    icone: Icons.directions_walk,
                    selecionada: _modo == ModoDeViagem.aPe,
                    aoTocar: () => setState(() => _modo = ModoDeViagem.aPe),
                  ),
                ),
                const SizedBox(width: MedidasRota.espacoM - 4),
                Expanded(
                  child: OpcaoEmCartao(
                    key: const ValueKey('opcao-de-bike'),
                    rotulo: ModoDeViagem.deBike.rotulo,
                    icone: Icons.directions_bike,
                    selecionada: _modo == ModoDeViagem.deBike,
                    aoTocar: () => setState(() => _modo = ModoDeViagem.deBike),
                  ),
                ),
              ],
            ),
            if (aviso != null) ...[
              const SizedBox(height: MedidasRota.espacoM),
              Semantics(
                liveRegion: true,
                child: AvisoDeAlerta(
                  key: const ValueKey('erro-cadastro'),
                  texto: aviso,
                ),
              ),
            ],
          ],
          rodape: [
            FilledButton(
              onPressed: _salvando ? null : _continuar,
              child: Text(_salvando ? 'Salvando...' : 'Continuar'),
            ),
          ],
        ),
      ),
    );
  }
}
