import Flutter
import UIKit
import MessageUI
import native_geofence

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, MFMessageComposeViewControllerDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    NativeGeofencePlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let sms = FlutterMethodChannel(name: "rota_da_luz/sms",
                                   binaryMessenger: engineBridge.applicationRegistrar.messenger())
    sms.setMethodCallHandler { [weak self] call, result in
      guard call.method == "preparar" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let self, MFMessageComposeViewController.canSendText(),
            let dados = call.arguments as? [String: String],
            let numero = dados["numero"], let texto = dados["texto"],
            let tela = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
              .first(where: { $0.activationState == .foregroundActive })?.windows.first(where: { $0.isKeyWindow })?.rootViewController,
            tela.presentedViewController == nil else {
        result(false)
        return
      }
      let editor = MFMessageComposeViewController()
      editor.messageComposeDelegate = self
      editor.recipients = [numero]
      editor.body = texto
      tela.present(editor, animated: true) { result(true) }
    }
  }

  func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                    didFinishWith result: MessageComposeResult) {
    controller.dismiss(animated: true)
  }
}
