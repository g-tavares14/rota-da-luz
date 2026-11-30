import '../modelos/perfil.dart';
import '../sessao/cliente_da_sessao.dart';
import 'falha_da_api.dart';

/// O perfil do peregrino na API (`PUT /v1/me/profile`).
class PerfilApi {
  PerfilApi(this._cliente);

  final ClienteDaSessao _cliente;

  /// Salva o cadastro inteiro: o primeiro e a edição são o mesmo pedido.
  /// Campos errados voltam como [ErroDaApi] `invalid_profile`, com uma
  /// mensagem por campo em [ErroDaApi.campos].
  Future<Perfil> salvar(DadosDoCadastro dados) async {
    final resposta = await _cliente.put(
      '/v1/me/profile',
      corpo: dados.paraApi(),
    );
    final perfil = Perfil.ler(resposta);
    if (perfil == null) {
      throw const SemResposta(MotivoSemResposta.respostaEstranha);
    }
    return perfil;
  }
}
