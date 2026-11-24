import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../componentes/cabecalho_de_etapa.dart';
import '../../componentes/cartao_de_permissao.dart';
import '../../componentes/layout_de_formulario.dart';
import '../../navegacao/rotas.dart';
import '../../tema/tema.dart';

/// As permissões do celular que o app pede no cadastro.
enum PermissaoDoApp { localizacao, notificacoes, atividadeFisica }

/// Cadastro, passo 2 de 3: "Permita para o app cuidar de você".
///
/// Nesta entrega a tela é só visual: "Permitir" marca a permissão como
/// ativa sem abrir o pedido do sistema. O pedido de verdade vem na entrega
/// de permissões e perfil salvo.
class TelaPermissoes extends StatefulWidget {
  const TelaPermissoes({super.key, this.jaPermitidas = const {}});

  /// Permissões que já começam ativas (ex.: quem volta a esta tela).
  final Set<PermissaoDoApp> jaPermitidas;

  @override
  State<TelaPermissoes> createState() => _TelaPermissoesState();
}

class _TelaPermissoesState extends State<TelaPermissoes> {
  late final Set<PermissaoDoApp> _permitidas = {...widget.jaPermitidas};

  void _permitir(PermissaoDoApp permissao) {
    // Provisório: aqui entra o pedido do sistema (permission_handler).
    setState(() => _permitidas.add(permissao));
  }

  @override
  Widget build(BuildContext context) {
    CartaoDePermissao cartao(
      PermissaoDoApp permissao, {
      required IconData icone,
      required String titulo,
      required String explicacao,
    }) => CartaoDePermissao(
      key: ValueKey('permissao-${permissao.name}'),
      icone: icone,
      titulo: titulo,
      explicacao: explicacao,
      permitida: _permitidas.contains(permissao),
      aoPermitir: () => _permitir(permissao),
    );

    return LayoutDeFormulario(
      cabecalho: const CabecalhoDeEtapa(passo: 2),
      titulo: 'Permita para o app cuidar de você',
      conteudo: [
        cartao(
          PermissaoDoApp.localizacao,
          icone: Icons.location_on_outlined,
          titulo: 'Localização o tempo todo',
          explicacao:
              'Carimbo automático, aviso de fora da rota e SOS com a sua '
              'posição.',
        ),
        const SizedBox(height: MedidasRota.espacoM - 4),
        cartao(
          PermissaoDoApp.notificacoes,
          icone: Icons.notifications_none,
          titulo: 'Notificações',
          explicacao:
              'Avisos de calor, de trecho de risco e recados da associação.',
        ),
        const SizedBox(height: MedidasRota.espacoM - 4),
        cartao(
          PermissaoDoApp.atividadeFisica,
          icone: Icons.directions_walk,
          titulo: 'Atividade física',
          explicacao:
              'Conta seus passos para confirmar a caminhada no certificado.',
        ),
        const SizedBox(height: MedidasRota.espacoG),
        const _AvisoDePrivacidade(),
      ],
      rodape: [
        FilledButton(
          onPressed: () => context.push(Rotas.pacote),
          child: const Text('Continuar'),
        ),
      ],
    );
  }
}

/// Cadeado e a frase sobre o que é feito com a trilha GPS.
class _AvisoDePrivacidade extends StatelessWidget {
  const _AvisoDePrivacidade();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(Icons.lock_outline, size: 26),
        ),
        const SizedBox(width: MedidasRota.espacoM - 4),
        Expanded(
          child: Text(
            'Sua trilha GPS serve só para validar o certificado. Localização '
            'ao vivo, só quando você aciona o SOS.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ],
    );
  }
}
