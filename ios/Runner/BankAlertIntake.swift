import AppIntents
import Foundation

// The queue itself (`IncomingAlert`, `AlertInbox`) lives in
// Shared/AppGroup.swift, so the share extension can use it too.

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

  /// Finishes without a dialog. A result dialog waits for the user to tap
  /// Done, and while it is open Shortcuts holds every later run behind it --
  /// so a burst of bank texts would sit unrecorded until someone noticed.
  func perform() async throws -> some IntentResult {
    let body = message.trimmingCharacters(in: .whitespacesAndNewlines)
    // An empty message is not an alert; there is nobody to tell.
    guard !body.isEmpty else { return .result() }
    AlertInbox.append(
      IncomingAlert(
        id: UUID(),
        sender: sender?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
        body: body,
        receivedAt: Date()
      )
    )
    return .result()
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
