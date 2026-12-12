import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/perfil_api.dart';
import '../api/verificacao_api.dart';
import '../modelos/previa_da_caminhada.dart';
import '../offline/caminhada.dart';
import '../offline/telas.dart';
import '../passaporte/telas.dart';
import '../sessao/cliente_da_sessao.dart';
import '../sessao/sessao.dart';
import '../telas/abas/tela_caminho.dart';
import '../telas/abas/tela_carimbos.dart';
import '../telas/abas/tela_mapa.dart';
import '../telas/abas/tela_perfil.dart';
import '../telas/avisos/tela_avisos.dart';
import '../telas/caminho/tela_etapa.dart';
import '../telas/caminho/tela_etapas.dart';
import '../telas/carimbos/tela_carimbo_recebido.dart';
import '../telas/carimbos/tela_certificado.dart';
import '../telas/carimbos/tela_chegada.dart';
import '../telas/carimbos/tela_ler_qr.dart';
import '../telas/entrada/tela_boas_vindas.dart';
import '../telas/entrada/tela_cadastro.dart';
import '../telas/entrada/tela_codigo.dart';
import '../telas/entrada/tela_entrar.dart';
import '../telas/entrada/tela_largada.dart';
import '../telas/entrada/tela_pacote.dart';
import '../telas/entrada/tela_permissoes.dart';
import '../telas/mapa/tela_fora_da_rota.dart';
import '../telas/sos/tela_alerta_enviado.dart';
import '../telas/sos/tela_primeiros_socorros.dart';
import '../telas/sos/tela_sos.dart';
import '../telas/sos/tela_tudo_bem.dart';
import 'casca_com_abas.dart';

/// Endereços das telas. Use sempre estas constantes em vez de texto solto.
abstract final class Rotas {
  // Entrada (antes de ter conta)
  static const boasVindas = '/';
  static const cadastro = '/cadastro';
  static const entrar = '/entrar';
  static const permissoes = '/permissoes';
  static const pacote = '/pacote';
  static const largada = '/largada';

  /// A tela Entrar abre esta rota com um `PedidoDeCodigo` no `extra`.
  static const codigo = '/codigo';

  /// Tela do código só com o destino, sem pedido na API (exemplos e testes).
  static String codigoPara(String destino, {bool porEmail = false}) => Uri(
    path: codigo,
    queryParameters: {'para': destino, 'via': porEmail ? 'email' : 'sms'},
  ).toString();

  // Abas da caminhada
  static const caminho = '/caminho';
  static const etapas = '/caminho/etapas';
  static String etapa(int numero) => '/caminho/etapas/$numero';
  static const mapa = '/mapa';
  static const foraDaRota = '/mapa/fora-da-rota';
  static const carimbos = '/carimbos';
  static const perfil = '/perfil';

  // Dentro da aba Caminho (a barra de abas continua embaixo)
  static const avisos = '/caminho/avisos';

  // Dentro da aba Carimbos (com a barra de abas)
  static const certificado = '/carimbos/certificado';

  // Por cima de tudo, sem barra de abas
  static const sos = '/sos';
  static const lerQr = '/ler-qr';
  static const chegada = '/chegada';

  /// "Você ganhou o carimbo". Use [carimboDe] para montar o endereço.
  static const carimboRecebido = '/carimbo/:cidade';

  /// Ex.: `/carimbo/paraibuna` ou `/carimbo/taubate?por=qr`.
  static String carimboDe(String cidade, {bool peloQr = false}) =>
      '/carimbo/$cidade${peloQr ? '?por=qr' : ''}';
  static const alertaEnviado = '/sos/enviado';
  static const primeirosSocorros = '/primeiros-socorros';
  static const tudoBem = '/tudo-bem';
}

/// Telas de quem ainda não entrou. Com a sessão aberta, o roteador leva
/// para a primeira tela de dentro ([telaDeQuemEntrou]).
const _telasDeEntrada = {Rotas.boasVindas, Rotas.entrar, Rotas.codigo};

/// Telas que nunca dependem da sessão: o SOS e os primeiros socorros
/// aparecem sempre (decisão 0009).
const _telasDeSeguranca = {
  Rotas.sos,
  Rotas.alertaEnviado,
  Rotas.primeirosSocorros,
};

/// O que a tela Entrar diz quando a API terminou a sessão.
const avisoDeSessaoTerminada =
    'Sua sessão terminou. Entre de novo com o código.';

/// Onde fica quem está com a sessão aberta: o cadastro, se a conta ainda
/// não passou por ele, ou o Caminho.
String telaDeQuemEntrou(Sessao sessao) =>
    sessao.cadastroCompleto ? Rotas.caminho : Rotas.cadastro;

/// Cria o roteador do app.
///
/// Segue a [sessao]: quem já entrou não vê as telas de entrada. Assim o app
/// reabre logado, e o código certo leva ao cadastro (conta nova) ou ao
/// Caminho (conta antiga). Quando a API termina a sessão, o app volta para
/// Entrar, menos nas telas de segurança. O cadastro precisa da sessão para
/// salvar: sem ela, também leva a Entrar.
GoRouter criarRoteador({
  required Caminhada? caminhada,
  required PreviaDaCaminhada? previa,
  String localInicial = Rotas.boasVindas,
  required VerificacaoApi verificacao,
  required Sessao sessao,
  required ClienteDaSessao clienteDaSessao,
}) {
  assert((previa == null) != (caminhada == null));
  final perfilApi = PerfilApi(clienteDaSessao);
  final chaveRaiz = GlobalKey<NavigatorState>(debugLabel: 'raiz');
  return GoRouter(
    navigatorKey: chaveRaiz,
    initialLocation: localInicial,
    refreshListenable: sessao,
    redirect: (context, state) {
      final local = state.matchedLocation;
      if (sessao.aberta && _telasDeEntrada.contains(local)) {
        return telaDeQuemEntrou(sessao);
      }
      if (sessao.terminouPelaApi &&
          !_telasDeEntrada.contains(local) &&
          !_telasDeSeguranca.contains(local)) {
        return Rotas.entrar;
      }
      if (!sessao.aberta && local == Rotas.cadastro) return Rotas.entrar;
      return null;
    },
    routes: [
      GoRoute(
        path: Rotas.boasVindas,
        builder: (context, state) => const TelaBoasVindas(),
      ),
      GoRoute(
        path: Rotas.cadastro,
        builder: (context, state) => TelaCadastro(
          salvar: (dados) async {
            final perfil = await perfilApi.salvar(dados);
            await sessao.guardarPerfil(perfil);
          },
        ),
      ),
      GoRoute(
        path: Rotas.entrar,
        builder: (context, state) => TelaEntrar(
          verificacao: verificacao,
          aviso: sessao.terminouPelaApi ? avisoDeSessaoTerminada : null,
        ),
      ),
      GoRoute(
        path: Rotas.codigo,
        builder: (context, state) {
          final extra = state.extra;
          if (extra is PedidoDeCodigo) {
            return TelaCodigo(
              destino: extra.enviada.destinoMascarado,
              porEmail: extra.enviada.canal == CanalDeVerificacao.email,
              esperaParaReenviar: extra.espera,
              reenviar: extra.reenviar,
              verificacaoId: extra.enviada.id,
              confirmar: (verificacaoId, codigo) async {
                final credenciais = await verificacao.confirmarCodigo(
                  verificacaoId: verificacaoId,
                  codigo: codigo,
                );
                await sessao.abrir(credenciais);
              },
            );
          }
          final parametros = state.uri.queryParameters;
          return TelaCodigo(
            destino: parametros['para'] ?? 'o seu celular',
            porEmail: parametros['via'] == 'email',
          );
        },
      ),
      GoRoute(
        path: Rotas.permissoes,
        builder: (context, state) => caminhada == null
            ? const TelaPermissoes()
            : TelaOffline(caminhada, Rotas.permissoes),
      ),
      GoRoute(
        path: Rotas.pacote,
        builder: (context, state) => caminhada == null
            ? const TelaPacote()
            : TelaOffline(caminhada, Rotas.pacote),
      ),
      GoRoute(
        path: Rotas.largada,
        builder: (context, state) => caminhada == null
            ? const TelaLargada()
            : TelaOffline(caminhada, Rotas.pacote),
      ),
      // O SOS abre por cima das abas, em tela cheia.
      GoRoute(
        path: Rotas.sos,
        parentNavigatorKey: chaveRaiz,
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          child: caminhada == null
              ? const TelaSos()
              : TelaOffline(caminhada, Rotas.sos),
        ),
      ),
      // A câmera do QR também abre em tela cheia, por cima das abas.
      GoRoute(
        path: Rotas.lerQr,
        parentNavigatorKey: chaveRaiz,
        pageBuilder: (context, state) => MaterialPage(
          fullscreenDialog: true,
          child: caminhada == null
              ? const TelaLerQr()
              : LeitorDeCarimbo(caminhada),
        ),
      ),
      GoRoute(
        path: Rotas.carimboRecebido,
        parentNavigatorKey: chaveRaiz,
        builder: (context, state) => caminhada != null
            ? Passaporte(caminhada, slug: state.pathParameters['cidade'])
            : TelaCarimboRecebido(
                idDaCidade: state.pathParameters['cidade']!,
                peloQr: state.uri.queryParameters['por'] == 'qr',
              ),
      ),
      GoRoute(
        path: Rotas.chegada,
        parentNavigatorKey: chaveRaiz,
        builder: (context, state) =>
            caminhada != null ? Passaporte(caminhada) : const TelaChegada(),
      ),
      // Troca o SOS depois de segurar o botão. Só sai por "Cancelar alerta".
      GoRoute(
        path: Rotas.alertaEnviado,
        parentNavigatorKey: chaveRaiz,
        builder: (context, state) => caminhada == null
            ? const TelaAlertaEnviado()
            : TelaOffline(caminhada, Rotas.sos),
      ),
      GoRoute(
        path: Rotas.primeirosSocorros,
        parentNavigatorKey: chaveRaiz,
        builder: (context, state) => caminhada == null
            ? const TelaPrimeirosSocorros()
            : TelaOffline(caminhada, Rotas.primeirosSocorros),
      ),
      // Pergunta de segurança quando o peregrino fica parado muito tempo.
      GoRoute(
        path: Rotas.tudoBem,
        parentNavigatorKey: chaveRaiz,
        pageBuilder: (context, state) =>
            const MaterialPage(fullscreenDialog: true, child: TelaTudoBem()),
      ),
      // Cada aba guarda o próprio histórico (IndexedStack).
      StatefulShellRoute.indexedStack(
        builder: (context, state, casca) => CascaComAbas(casca: casca),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Rotas.caminho,
                builder: (context, state) => caminhada == null
                    ? TelaCaminho(previa: previa!)
                    : TelaOffline(caminhada, Rotas.caminho),
                routes: [
                  GoRoute(
                    path: 'avisos',
                    builder: (context, state) => TelaAvisos(),
                  ),
                  GoRoute(
                    path: 'etapas',
                    builder: (context, state) => caminhada == null
                        ? TelaEtapas(etapas: previa!.etapas)
                        : TelaOffline(caminhada, Rotas.etapas),
                    routes: [
                      GoRoute(
                        path: ':numero',
                        redirect: (context, state) =>
                            caminhada == null &&
                                _etapaPeloNumero(state, previa!.etapas) == null
                            ? Rotas.etapas
                            : null,
                        builder: (context, state) => caminhada != null
                            ? TelaOffline(
                                caminhada,
                                Rotas.etapas,
                                numero: int.tryParse(
                                  state.pathParameters['numero'] ?? '',
                                ),
                              )
                            : TelaEtapa(
                                detalhe: previa!.detalhe(
                                  _etapaPeloNumero(state, previa.etapas)!,
                                ),
                                totalDeEtapas: previa.etapas.length,
                              ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Rotas.mapa,
                builder: (context, state) => caminhada == null
                    ? TelaMapa(momento: previa!.dia)
                    : TelaOffline(caminhada, Rotas.mapa),
                routes: [
                  // Abre sozinho quando a geofence avisar que saiu da rota.
                  GoRoute(
                    path: 'fora-da-rota',
                    builder: (context, state) => caminhada == null
                        ? const TelaForaDaRota()
                        : TelaOffline(caminhada, Rotas.mapa),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Rotas.carimbos,
                builder: (context, state) => caminhada != null
                    ? Passaporte(caminhada)
                    : const TelaCarimbos(),
                routes: [
                  GoRoute(
                    path: 'certificado',
                    builder: (context, state) => caminhada != null
                        ? Passaporte(caminhada)
                        : const TelaCertificado(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Rotas.perfil,
                builder: (context, state) => TelaPerfil(
                  perfil: sessao.perfil,
                  caminhada: caminhada,
                  sair: sessao.aberta ? clienteDaSessao.sair : null,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

/// Etapa do endereço `/caminho/etapas/:numero`, ou null se não existe.
Etapa? _etapaPeloNumero(GoRouterState state, List<Etapa> etapas) {
  final numero = int.tryParse(state.pathParameters['numero'] ?? '');
  for (final etapa in etapas) {
    if (etapa.numero == numero) return etapa;
  }
  return null;
}
