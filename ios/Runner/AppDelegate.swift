import Flutter
import UIKit
import WidgetKit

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
  private static var channel: FlutterMethodChannel?

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
    Self.channel = channel

    // An alert queued while the app is open -- by the Shortcuts action or the
    // share extension -- is passed straight to Dart to record. iOS only
    // delivers this while the app is running; one queued while it is closed
    // is picked up when it next opens.
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), nil,
      { _, _, _, _, _ in
        DispatchQueue.main.async {
          AlertInboxChannel.channel?.invokeMethod("alertsQueued", arguments: nil)
        }
      },
      AlertInbox.queuedNotification as CFString, nil, .deliverImmediately)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "pending":
        result(AlertInbox.pending().map(encode))
      case "remove":
        let ids = (call.arguments as? [String]) ?? []
        AlertInbox.remove(ids: Set(ids))
        result(nil)
      case "updateWidget":
        guard let args = call.arguments as? [String: Any],
              let snapshot = decodeSnapshot(args)
        else {
          result(FlutterError(code: "bad-args", message: "Unreadable widget figures", details: nil))
          return
        }
        // Only redraw when something changed: WidgetKit budgets reloads, and
        // the totals are rebuilt far more often than they move.
        if WidgetSnapshot.load().map({ $0.withoutTimestamp }) != snapshot.withoutTimestamp {
          snapshot.save()
          WidgetCenter.shared.reloadTimelines(ofKind: "MonthSpendWidget")
        }
        result(nil)
      case "widgetInstalled":
        // Asks iOS which of our widgets the user has placed, so the app never
        // suggests adding one that is already there.
        WidgetCenter.shared.getCurrentConfigurations { configs in
          let installed = (try? configs.get())?
            .contains { $0.kind == "MonthSpendWidget" } ?? false
          DispatchQueue.main.async { result(installed) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func decodeSnapshot(_ a: [String: Any]) -> WidgetSnapshot? {
    guard let month = a["monthName"] as? String,
          let spent = (a["spent"] as? NSNumber)?.doubleValue,
          let budget = (a["budget"] as? NSNumber)?.doubleValue,
          let currency = a["currency"] as? String,
          let pending = (a["pending"] as? NSNumber)?.intValue
    else { return nil }
    var last: WidgetSnapshot.Payment?
    if let p = a["lastPayment"] as? [String: Any],
       let name = p["name"] as? String,
       let amount = (p["amount"] as? NSNumber)?.doubleValue,
       let millis = (p["at"] as? NSNumber)?.doubleValue {
      last = .init(name: name, amount: amount, at: Date(timeIntervalSince1970: millis / 1000))
    }
    return WidgetSnapshot(monthName: month, spent: spent, budget: budget,
                          currency: currency, pending: pending,
                          lastPayment: last, updatedAt: Date())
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

private extension WidgetSnapshot {
  /// For comparing figures: the save time always differs.
  var withoutTimestamp: WidgetSnapshot {
    var copy = self
    copy.updatedAt = .distantPast
    return copy
  }
}
