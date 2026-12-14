import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';

import '../fila/banco_da_fila.dart';
import '../fila/fila_de_saida.dart';
import '../fila/uuid_v7.dart';
import '../offline/pacote.dart';
import '../passaporte/ponto.dart';
import '../sessao/cliente_da_sessao.dart';
import '../sessao/sessao.dart';

/// A opção de compilação não habilita o serviço em profile nem em release.
const ensaioDeCertificados =
    kDebugMode && bool.fromEnvironment('CERTIFICATES_DEMO');

/// A tela só mostra o estado confirmado pela fila ou pela consulta do titular.
/// A amostra do ensaio nunca serve como comprovante oficial.
class CertificadoDaConta extends ChangeNotifier {
  CertificadoDaConta(
    this._banco,
    this._fila,
    this._cliente,
    this._sessao,
    this._pacote,
  ) : _geracao = _sessao.geracao {
    _banco.limparPdfs(manter: _conta);
    _limparCompartilhamentos();
    _sessao.addListener(_entrada);
  }

  final BancoDaFila _banco;
  final FilaDeSaida _fila;
  final ClienteDaSessao _cliente;
  final Sessao _sessao;
  final Pacote? Function() _pacote;
  int _geracao;
  bool _fechado = false;
  bool ocupado = false;
  String? erro;
  ui.Image? _imagem;
  ui.Image? get imagem => _imagem;

  String? get _conta =>
      _sessao.cadastroCompleto ? _sessao.credenciais?.contaId : null;
  PedidoLocal? get pedido => _conta == null ? null : _banco.pedido(_conta!);
  bool get podePedir {
    final pacote = _pacote();
    return _conta != null &&
        pacote != null &&
        pacote.versao > 0 &&
        !pacote.provisoria &&
        pacote.carimbos.any((p) => p.slug == 'aparecida' && !p.teste);
  }

  bool _atual(int geracao) => !_fechado && _sessao.geracao == geracao;

  void _entrada() {
    if (_geracao != _sessao.geracao) {
      _geracao = _sessao.geracao;
      _descartarImagem();
      _banco.limparPdfs();
      _limparCompartilhamentos();
      ocupado = false;
      erro = null;
    }
    notifyListeners();
  }

  void _descartarImagem() {
    _imagem?.dispose();
    _imagem = null;
  }

  // O plugin printing deixa o arquivo do seletor no cache privado do Android
  // ou no temporário do iOS. Limpar somente arquivos deste recurso.
  static void _limparCompartilhamentos() {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      final pasta = Platform.isAndroid
          ? Directory('${Directory.systemTemp.path}/share')
          : Directory.systemTemp;
      if (!pasta.existsSync()) return;
      for (final arquivo in pasta.listSync(followLinks: false)) {
        if (arquivo is File &&
            arquivo.path.startsWith('${pasta.path}/rota-amostra-') &&
            arquivo.path.endsWith('.pdf')) {
          arquivo.deleteSync();
        }
      }
    } on FileSystemException {
      // Repetir no próximo início; nunca reutilizar o mesmo nome.
    }
  }

  Future<void> _fazer(
    Future<void> Function(String conta, int geracao) acao,
    String aviso,
  ) async {
    final conta = _conta;
    if (_fechado || ocupado || conta == null) return;
    final geracao = _geracao;
    ocupado = true;
    erro = null;
    notifyListeners();
    try {
      await acao(conta, geracao);
    } catch (_) {
      // O plugin nativo e a API podem enviar mensagens com dados privados.
      if (_atual(geracao)) erro = aviso;
    } finally {
      if (_atual(geracao)) {
        ocupado = false;
        notifyListeners();
      }
    }
  }

  Future<void> pedir() => _fazer((conta, geracao) async {
    if (!podePedir) return;
    _banco.pedirCertificado(conta, _pacote()!.versao, DateTime.now());
    notifyListeners();
    await _consultar(conta, geracao);
  }, 'Não foi possível concluir agora. Confira o andamento abaixo.');

  Future<void> consultar() => _fazer(
    _consultar,
    'Não foi possível atualizar. Mostrando a última situação conhecida.',
  );

  Future<void> _consultar(String conta, int geracao) async {
    if (pedido?.estado == 'pending') await _fila.enviar();
    if (!_atual(geracao)) return;
    final local = pedido;
    if (local == null ||
        !const {'received', 'in_review', 'approved'}.contains(local.estado)) {
      return;
    }
    final resposta = await _cliente.get(
      '/v1/certificates/${local.id}',
      statusEsperado: 200,
    );
    if (!_atual(geracao)) return;
    final estado = resposta['status'];
    if (resposta['id'] != local.id ||
        estado is! String ||
        !const {
          'received',
          'in_review',
          'approved',
          'issued',
          'rejected',
        }.contains(estado)) {
      throw const FormatException();
    }
    _banco.atualizarPedido(conta, local.id, estado);
  }

  Future<void> abrir({bool baixar = false}) => _fazer((conta, geracao) async {
    final local = pedido;
    if (local == null || local.estado != 'issued') return;
    final bytes = baixar
        ? await _cliente.pdf('/v1/certificates/${local.id}/pdf')
        : _banco.pdf(conta, local.id);
    if (!_atual(geracao)) return;
    if (bytes == null ||
        bytes.length < 16 ||
        !latin1.decode(bytes.sublist(0, 5)).startsWith('%PDF-') ||
        !latin1
            .decode(bytes.sublist(bytes.length - 16))
            .trimRight()
            .endsWith('%%EOF')) {
      throw const FormatException();
    }
    // Um corpo HTTP bem formado ainda pode ser um arquivo truncado. Somente
    // depois de abrir a folha no leitor do sistema substituímos a cópia.
    if (!(await Printing.info()).canRaster) throw const FormatException();
    if (!_atual(geracao)) return;
    final pagina = await Printing.raster(
      bytes,
      pages: const [0],
      dpi: 108,
    ).single.timeout(const Duration(seconds: 15));
    if (!_atual(geracao)) return;
    final nova = await pagina.toImage();
    if (!_atual(geracao) || pedido?.id != local.id) {
      nova.dispose();
      return;
    }
    try {
      if (baixar) _banco.guardarPdf(conta, local.id, bytes);
    } catch (_) {
      nova.dispose();
      rethrow;
    }
    _descartarImagem();
    _imagem = nova;
  }, 'Não foi possível abrir o PDF. Tente novamente.');

  Future<void> compartilhar(ui.Rect origem) => _fazer((conta, geracao) async {
    final local = pedido;
    if (local == null || local.estado != 'issued' || _imagem == null) return;
    final bytes = _banco.pdf(conta, local.id);
    if (bytes == null) return;
    if (!(await Printing.info()).canShare) throw const FormatException();
    if (!_atual(geracao) || pedido?.id != local.id) return;
    // Nenhum destinatário automático. O sistema oferece os aplicativos.
    await Printing.sharePdf(
      bytes: bytes,
      bounds: origem,
      filename: 'rota-amostra-${uuidV7()}.pdf',
    );
    if (!_atual(geracao)) _limparCompartilhamentos();
  }, 'Não foi possível abrir o compartilhamento.');

  @override
  void dispose() {
    _fechado = true;
    _sessao.removeListener(_entrada);
    _descartarImagem();
    super.dispose();
  }
}
