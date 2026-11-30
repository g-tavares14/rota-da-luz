package br.org.rotadaluz.rota_da_luz

import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Telas com o CPF ligam a proteção: sem captura de tela e com a
        // miniatura em branco na lista de apps recentes (TelaProtegida).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rota_da_luz/tela_protegida")
            .setMethodCallHandler { call, result ->
                if (call.method != "proteger") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (call.arguments == true) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                }
                result.success(null)
            }
    }
}
