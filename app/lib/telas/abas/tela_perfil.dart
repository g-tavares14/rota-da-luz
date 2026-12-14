import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/avatar_de_iniciais.dart';
import '../../componentes/cartao_de_link.dart';
import '../../componentes/formatadores.dart';
import '../../componentes/interruptor_com_texto.dart';
import '../../componentes/linha_de_ajuste.dart';
import '../../componentes/seletor_em_segmentos.dart';
import '../../componentes/titulo_de_secao.dart';
import '../../modelos/perfil.dart';
import '../../navegacao/rotas.dart';
import '../../offline/caminhada.dart';
import '../../tema/tema.dart';

/// Como o app escolhe as cores: sempre Sol, sempre Noite, ou automático
/// (Noite quando escurece).
enum ModoDeLeitura { sol, noite, auto }

/// Tamanhos de texto oferecidos no Perfil, do menor para o maior.
const tamanhosDeTexto = ['Normal', 'Grande', 'Muito grande'];

/// Aba Perfil: quem é o peregrino, segurança e ajustes do app.
///
/// O nome, o modo e o contato de emergência vêm da cópia do [perfil] que o
/// cadastro guardou; sem ela, ficam os de exemplo do design. A etapa, o
/// pacote e os ajustes ainda são só visuais: as escolhas ficam nesta tela.
///
/// "Sair deste celular" aparece com a sessão aberta e chama [sair].
class TelaPerfil extends StatefulWidget {
  const TelaPerfil({super.key, this.perfil, this.sair, this.caminhada});

  final Perfil? perfil;
  final Caminhada? caminhada;

  /// Revoga a sessão e apaga os tokens e a cópia do perfil.
  final Future<void> Function()? sair;

  @override
  State<TelaPerfil> createState() => _TelaPerfilState();
}

class _TelaPerfilState extends State<TelaPerfil> {
  // Dados de exemplo do design, para quando não há perfil guardado.
  static const _nomeDeExemplo = 'Ana Paula Ribeiro';
  static const _modalidadeDeExemplo = 'A pé';
  static const _contatoDeExemplo = 'Marcos · (12) 99876-5432';
  static const _etapa = 4;
  static const _totalDeEtapas = 7;
  static const _pacote = '182 MB · baixado em 15/11';

  var _modo = ModoDeLeitura.sol;
  var _tamanhoDoTexto = 1;
  var _economiaDeBateria = true;
  var _saindo = false;

  String get _nome => widget.perfil?.nomeCompleto ?? _nomeDeExemplo;
  String get _modalidade => widget.perfil?.modo.rotulo ?? _modalidadeDeExemplo;

  String get _contato {
    final perfil = widget.perfil;
    if (perfil == null) return _contatoDeExemplo;
    final celular = perfil.contatoCelular.replaceFirst(RegExp(r'^\+55'), '');
    return '${perfil.contatoNome} · ${FormatadorTelefone.formatar(celular)}';
  }

  Future<void> _sairDesteCelular(Future<void> Function() sair) async {
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair deste celular?'),
        content: const Text(
          'Para entrar de novo, você recebe outro código. O pacote offline '
          'continua baixado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            key: const ValueKey('confirmar-sair'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmou != true || !mounted) return;
    setState(() => _saindo = true);
    widget.caminhada?.posicao.encerrar();
    await sair();
    if (mounted) context.go(Rotas.boasVindas);
  }

  void _avisarQueFalta(String oQue) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$oQue vem numa próxima versão.')));
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final p = PaletaRota.of(context);
    const entreSecoes = SizedBox(height: MedidasRota.espacoG + 4);
    const abaixoDoTitulo = SizedBox(height: MedidasRota.espacoP + 4);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(MedidasRota.margemTela),
          children: [
            Row(
              children: [
                AvatarDeIniciais(nome: _nome),
                const SizedBox(width: MedidasRota.espacoM),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(_nome, style: tema.textTheme.headlineSmall),
                      ),
                      Text(
                        widget.caminhada != null
                            ? _modalidade
                            : '$_modalidade · etapa $_etapa de $_totalDeEtapas',
                        style: tema.textTheme.titleSmall,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => _avisarQueFalta('Editar o perfil'),
                  style: TextButton.styleFrom(
                    foregroundColor: p.link,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                  child: const Text('Editar'),
                ),
              ],
            ),
            entreSecoes,
            const TituloDeSecao('Segurança'),
            abaixoDoTitulo,
            CartaoDeLink(
              icone: Icons.phone_outlined,
              titulo: 'Contato de emergência',
              descricao: _contato,
              aoTocar: () => _avisarQueFalta('Trocar o contato de emergência'),
            ),
            const SizedBox(height: MedidasRota.espacoM),
            CartaoDeLink(
              icone: Icons.medical_services_outlined,
              titulo: 'Saúde (opcional)',
              descricao: 'Sangue, alergias, remédios',
              aoTocar: () => _avisarQueFalta('A ficha de saúde'),
            ),
            entreSecoes,
            const TituloDeSecao('Leitura no sol'),
            abaixoDoTitulo,
            SeletorEmSegmentos<ModoDeLeitura>(
              segmentos: const [
                Segmento(
                  valor: ModoDeLeitura.sol,
                  rotulo: 'Sol',
                  icone: Icons.light_mode_outlined,
                ),
                Segmento(
                  valor: ModoDeLeitura.noite,
                  rotulo: 'Noite',
                  icone: Icons.dark_mode_outlined,
                ),
                Segmento(valor: ModoDeLeitura.auto, rotulo: 'Auto'),
              ],
              selecionado: _modo,
              aoEscolher: (modo) => setState(() => _modo = modo),
            ),
            const SizedBox(height: MedidasRota.espacoM),
            LinhaDeAjuste(
              titulo: 'Tamanho do texto',
              descricao: tamanhosDeTexto[_tamanhoDoTexto],
              controle: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _BotaoDeTamanho(
                    rotulo: 'A−',
                    leitura: 'Diminuir o texto',
                    fonte: 18,
                    aoTocar: _tamanhoDoTexto > 0
                        ? () => setState(() => _tamanhoDoTexto--)
                        : null,
                  ),
                  const SizedBox(width: MedidasRota.espacoM - 4),
                  _BotaoDeTamanho(
                    rotulo: 'A+',
                    leitura: 'Aumentar o texto',
                    fonte: 24,
                    aoTocar: _tamanhoDoTexto < tamanhosDeTexto.length - 1
                        ? () => setState(() => _tamanhoDoTexto++)
                        : null,
                  ),
                ],
              ),
            ),
            entreSecoes,
            const TituloDeSecao('Celular'),
            abaixoDoTitulo,
            LinhaDeAjuste(
              titulo: 'Economia de bateria',
              descricao: 'GPS a cada 2 min fora de trechos de risco',
              controle: InterruptorComTexto(
                rotulo: 'Economia de bateria',
                valor: _economiaDeBateria,
                aoMudar: (valor) => setState(() => _economiaDeBateria = valor),
              ),
            ),
            const SizedBox(height: MedidasRota.espacoM + 4),
            LinhaDeAjuste(
              titulo: 'Pacote offline',
              descricao: widget.caminhada == null
                  ? _pacote
                  : widget.caminhada!.pacote == null
                  ? 'Ainda não baixado'
                  : 'Versão ${widget.caminhada!.pacote!.versao}',
              controle: OutlinedButton(
                onPressed: () => context.push(Rotas.pacote),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, MedidasRota.alvoMinimo),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  textStyle: tema.textTheme.titleMedium,
                ),
                child: const Text('Atualizar'),
              ),
            ),
            if (widget.sair case final sair?) ...[
              entreSecoes,
              OutlinedButton.icon(
                key: const ValueKey('sair-deste-celular'),
                onPressed: _saindo ? null : () => _sairDesteCelular(sair),
                icon: const Icon(Icons.logout),
                label: Text(_saindo ? 'Saindo...' : 'Sair deste celular'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Botão quadrado "A−" / "A+". Fica apagado no menor e no maior tamanho.
class _BotaoDeTamanho extends StatelessWidget {
  const _BotaoDeTamanho({
    required this.rotulo,
    required this.leitura,
    required this.fonte,
    required this.aoTocar,
  });

  final String rotulo;
  final String leitura;
  final double fonte;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    final p = PaletaRota.of(context);
    return Semantics(
      button: true,
      enabled: aoTocar != null,
      label: leitura,
      excludeSemantics: true,
      child: OutlinedButton(
        onPressed: aoTocar,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.square(MedidasRota.alvoMinimo),
          fixedSize: const Size.square(MedidasRota.alvoMinimo),
          padding: EdgeInsets.zero,
          disabledForegroundColor: p.textoSecundario,
          side: BorderSide(
            color: aoTocar == null ? p.textoSecundario : p.borda,
            width: MedidasRota.borda,
          ),
          textStyle: TextStyle(
            fontFamily: TipografiaRota.familia,
            fontSize: fonte,
            fontWeight: TipografiaRota.extraNegrito,
          ),
        ),
        child: Text(rotulo),
      ),
    );
  }
}
