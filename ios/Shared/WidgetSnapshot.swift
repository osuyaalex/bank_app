import Foundation

/// What the widget shows, written by the app whenever the month's totals
/// change and read by the widget whenever iOS asks it to draw.
///
/// The widget cannot reach Firestore or run Dart, so it never computes
/// anything itself: the app hands it finished numbers through the App Group.
struct WidgetSnapshot: Codable, Equatable {
  struct Payment: Codable, Equatable {
    var name: String
    var amount: Double
    var at: Date
  }

  var monthName: String
  var spent: Double
  var budget: Double
  var currency: String
  /// Payments waiting for the user to say which budget they belong to.
  var pending: Int
  var lastPayment: Payment?
  var updatedAt: Date

  /// How much of the budget is used, 0...1. Zero when there is no budget,
  /// rather than a division by zero.
  var usedFraction: Double {
    guard budget > 0 else { return 0 }
    return min(max(spent / budget, 0), 1)
  }

  var left: Double { budget - spent }
  var isOver: Bool { budget > 0 && spent > budget }

  private static let key = "bankal.widgetSnapshot"

  static func load() -> WidgetSnapshot? {
    guard let data = AppGroup.defaults.data(forKey: key) else { return nil }
    return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
  }

  func save() {
    if let data = try? JSONEncoder().encode(self) {
      AppGroup.defaults.set(data, forKey: Self.key)
    }
  }

  /// Shown in the widget gallery and while a real snapshot loads.
  static let preview = WidgetSnapshot(
    monthName: "December",
    spent: 84_500,
    budget: 120_000,
    currency: "₦",
    pending: 2,
    lastPayment: Payment(name: "Chowdeck", amount: 4_200, at: Date()),
    updatedAt: Date()
  )
}

extension Double {
  /// "₦84,500" -- whole units, grouped. Kobo is noise on a widget.
  func money(_ currency: String) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.maximumFractionDigits = 0
    return currency + (f.string(from: NSNumber(value: abs(self))) ?? "\(Int(abs(self)))")
  }
}
