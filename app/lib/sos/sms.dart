import 'dart:io';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'pedido.dart';

Uri enderecoSms(String numero, String texto) => Uri(
  scheme: 'sms',
  path: numero,
  query: 'body=${Uri.encodeComponent(texto)}',
);

/// Apenas abre o editor. O usuário ainda precisa confirmar o envio.
Future<bool> prepararSms(String numero, String texto) async {
  if (celularValido(numero) == null) return false;
  try {
    if (Platform.isIOS) {
      return await const MethodChannel('rota_da_luz/sms').invokeMethod<bool>(
            'preparar',
            {'numero': numero, 'texto': texto},
          ) ??
          false;
    }
    return await launchUrl(
      enderecoSms(numero, texto),
      mode: LaunchMode.externalApplication,
    );
  } on Exception {
    return false;
  }
}
