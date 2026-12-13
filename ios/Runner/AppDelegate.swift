import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AlertInboxChannel") {
      AlertInboxChannel.register(messenger: registrar.messenger())
    }
  }
}

/// Lets Dart collect the alerts that Shortcuts handed in while it wasn't running.
enum AlertInboxChannel {
  static let name = "bankal/ios_alerts"

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "pending":
        result(AlertInbox.pending().map(encode))
      case "remove":
        let ids = (call.arguments as? [String]) ?? []
        AlertInbox.remove(ids: Set(ids))
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func encode(_ alert: IncomingAlert) -> [String: Any] {
    [
      "id": alert.id.uuidString,
      "sender": alert.sender,
      "body": alert.body,
      // Milliseconds, which is what Dart's DateTime expects.
      "receivedAt": Int(alert.receivedAt.timeIntervalSince1970 * 1000),
    ]
  }
}
