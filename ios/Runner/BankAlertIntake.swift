import AppIntents
import Foundation

/// A bank alert handed to BankAl from outside the app.
///
/// iOS never lets an app read the Messages inbox, so on iPhone alerts arrive
/// one at a time: a Shortcuts automation ("when I get a message containing
/// Debit...") runs `AddBankAlertIntent` with the message it just received.
struct IncomingAlert: Codable, Equatable {
  let id: UUID
  let sender: String
  let body: String
  let receivedAt: Date
}

/// Alerts waiting for the Flutter side to read them.
///
/// The intent can run while the app is closed, when there is no Flutter
/// engine to hand anything to, so alerts are queued here and drained the next
/// time Flutter asks.
enum AlertInbox {
  private static let key = "bankal.incomingAlerts"
  /// A runaway automation must not grow this forever.
  static let capacity = 500

  private static var defaults: UserDefaults { .standard }

  static func pending() -> [IncomingAlert] {
    guard let data = defaults.data(forKey: key) else { return [] }
    return (try? JSONDecoder().decode([IncomingAlert].self, from: data)) ?? []
  }

  static func append(_ alert: IncomingAlert) {
    var queue = pending()
    // Shortcuts can run an automation twice for one message.
    if queue.contains(where: { $0.sender == alert.sender && $0.body == alert.body }) {
      return
    }
    queue.append(alert)
    if queue.count > capacity { queue.removeFirst(queue.count - capacity) }
    save(queue)
  }

  /// Removes the alerts the app has finished recording.
  ///
  /// The app reads with `pending()` and removes afterwards, rather than
  /// emptying the queue as it reads: an import that fails half way leaves the
  /// rest here to be tried again, instead of losing them.
  static func remove(ids: Set<String>) {
    guard !ids.isEmpty else { return }
    save(pending().filter { !ids.contains($0.id.uuidString) })
  }

  private static func save(_ queue: [IncomingAlert]) {
    if let data = try? JSONEncoder().encode(queue) {
      defaults.set(data, forKey: key)
    }
  }
}

@available(iOS 16.0, *)
struct AddBankAlertIntent: AppIntent {
  static let title: LocalizedStringResource = "Add Bank Alert"
  static let description = IntentDescription(
    "Gives BankAl a bank alert text message so it can record the payment."
  )
  /// Runs in the background: the automation should not pull the user out of
  /// whatever they were doing every time their bank texts them.
  static let openAppWhenRun = false

  @Parameter(title: "Message", description: "The text of the bank alert.")
  var message: String

  @Parameter(title: "Sender", description: "Who sent it, for example GTBank.")
  var sender: String?

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let body = message.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !body.isEmpty else {
      return .result(dialog: "That message was empty, so BankAl skipped it.")
    }
    AlertInbox.append(
      IncomingAlert(
        id: UUID(),
        sender: sender?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
        body: body,
        receivedAt: Date()
      )
    )
    return .result(dialog: "Saved to BankAl.")
  }
}

/// Makes the action show up in Shortcuts as soon as the app is installed.
@available(iOS 16.0, *)
struct BankAlShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: AddBankAlertIntent(),
      phrases: ["Add a bank alert to \(.applicationName)"],
      shortTitle: "Add Bank Alert",
      systemImageName: "banknote"
    )
  }
}
