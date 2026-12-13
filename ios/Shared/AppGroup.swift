import Foundation

/// Storage shared by the app and its extensions.
///
/// iOS gives the app, the widget and the share extension separate sandboxes:
/// none can read the others' `UserDefaults.standard`. An App Group is the one
/// container they all have access to, granted by the same
/// `com.apple.security.application-groups` entitlement on every target.
enum AppGroup {
  static let id = "group.com.example.bankingApp"

  /// Falls back to the target's own storage if the group is unavailable --
  /// a missing entitlement, typically. Things keep working inside the app;
  /// only the sharing is lost, and `isAvailable` says so.
  static var defaults: UserDefaults {
    UserDefaults(suiteName: id) ?? .standard
  }

  static var isAvailable: Bool {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) != nil
  }
}

/// A bank alert handed to BankAl from outside the app.
///
/// iOS never lets an app read the Messages inbox, so on iPhone alerts arrive
/// one at a time: from a Shortcuts automation running `AddBankAlertIntent`,
/// or from the share extension.
struct IncomingAlert: Codable, Equatable {
  let id: UUID
  let sender: String
  let body: String
  let receivedAt: Date
}

/// Alerts waiting for the Flutter side to record them.
///
/// Lives in the App Group so the share extension can add to it. Alerts arrive
/// while the app is closed, when there is no Flutter engine to hand anything
/// to, so they wait here until the app reads them.
enum AlertInbox {
  private static let key = "bankal.incomingAlerts"
  /// A runaway automation must not grow this forever.
  static let capacity = 500

  /// Posted whenever an alert is queued, so an app that is already open can
  /// record it straight away. Opening the app checks the queue too, but an
  /// automation can finish *after* the app came to the front -- or run while
  /// the user is in it -- and then nothing would look again until the next
  /// time the app was reopened. A Darwin notification reaches the app from
  /// any process: the Shortcuts action and the share extension alike.
  static let queuedNotification = "com.example.bankingApp.alertQueued"

  private static var defaults: UserDefaults {
    moveOutOfAppStorageOnce()
    return AppGroup.defaults
  }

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
    CFNotificationCenterPostNotification(
      CFNotificationCenterGetDarwinNotifyCenter(),
      CFNotificationName(queuedNotification as CFString), nil, nil, true)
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
      AppGroup.defaults.set(data, forKey: key)
    }
  }

  /// The queue used to live in the app's own storage. Anything still waiting
  /// there is carried into the group the first time the queue is touched, so
  /// an update never strands an unrecorded alert.
  private static var moved = false
  private static func moveOutOfAppStorageOnce() {
    guard !moved, AppGroup.isAvailable else { return }
    moved = true
    let old = UserDefaults.standard
    guard let data = old.data(forKey: key),
          let waiting = try? JSONDecoder().decode([IncomingAlert].self, from: data)
    else { return }
    let group = AppGroup.defaults
    let already = group.data(forKey: key)
      .flatMap { try? JSONDecoder().decode([IncomingAlert].self, from: $0) } ?? []
    let merged = already + waiting.filter { w in !already.contains { $0.id == w.id } }
    if let encoded = try? JSONEncoder().encode(merged) {
      group.set(encoded, forKey: key)
      old.removeObject(forKey: key)
    }
  }
}
