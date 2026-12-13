import SwiftUI
import WidgetKit

// MARK: - Timeline

struct SpendEntry: TimelineEntry {
  let date: Date
  let snapshot: WidgetSnapshot?
}

/// Tells WidgetKit what to draw and when.
///
/// The widget never polls. The app writes a new snapshot whenever the month's
/// totals change and asks WidgetKit to reload, so the timeline here is a
/// single entry. The hourly refresh is only a backstop for the "updated"
/// wording; the numbers themselves only change when the app says so.
struct SpendProvider: TimelineProvider {
  func placeholder(in context: Context) -> SpendEntry {
    SpendEntry(date: Date(), snapshot: .preview)
  }

  func getSnapshot(in context: Context, completion: @escaping (SpendEntry) -> Void) {
    // The widget gallery shows sample figures rather than an empty card.
    let snapshot = context.isPreview ? .preview : WidgetSnapshot.load()
    completion(SpendEntry(date: Date(), snapshot: snapshot ?? .preview))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<SpendEntry>) -> Void) {
    let entry = SpendEntry(date: Date(), snapshot: WidgetSnapshot.load())
    let nextHour = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
    completion(Timeline(entries: [entry], policy: .after(nextHour)))
  }
}

// MARK: - Widget

@main
struct BankAlWidgets: WidgetBundle {
  var body: some Widget {
    MonthSpendWidget()
  }
}

struct MonthSpendWidget: Widget {
  static let kind = "MonthSpendWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: SpendProvider()) { entry in
      MonthSpendView(entry: entry)
    }
    .configurationDisplayName("This month")
    .description("What you've spent against your budget.")
    .supportedFamilies([
      .systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular,
    ])
  }
}

// MARK: - Views

private let brand = Color(red: 0x5A / 255, green: 0xA5 / 255, blue: 0xE2 / 255)
private let overBudget = Color(red: 0.86, green: 0.30, blue: 0.27)

struct MonthSpendView: View {
  @Environment(\.widgetFamily) private var family
  let entry: SpendEntry

  var body: some View {
    Group {
      if let s = entry.snapshot {
        switch family {
        case .systemMedium: MediumView(s: s)
        case .accessoryCircular: CircularView(s: s)
        case .accessoryRectangular: RectangularView(s: s)
        default: SmallView(s: s)
        }
      } else {
        EmptyView_(family: family)
      }
    }
    // A tap opens BankAl. No widgetURL: the app has no iOS deep-link routing
    // yet, so a link to a specific screen would arrive and be ignored.
    .widgetBackground()
  }
}

/// The ring: how much of the month's budget is gone.
struct BudgetRing: View {
  let s: WidgetSnapshot
  var lineWidth: CGFloat = 9

  var body: some View {
    ZStack {
      Circle().stroke(brand.opacity(0.18), lineWidth: lineWidth)
      Circle()
        .trim(from: 0, to: s.usedFraction)
        .stroke(s.isOver ? overBudget : brand,
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
        .rotationEffect(.degrees(-90))
      Text("\(Int((s.usedFraction * 100).rounded()))%")
        .font(.system(size: 15, weight: .bold, design: .rounded))
        .minimumScaleFactor(0.6)
    }
  }
}

struct SmallView: View {
  let s: WidgetSnapshot

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(s.monthName.uppercased())
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.secondary)
      BudgetRing(s: s)
        .frame(width: 62, height: 62)
        .frame(maxWidth: .infinity)
      Spacer(minLength: 0)
      Text(s.spent.money(s.currency))
        .font(.system(size: 17, weight: .bold, design: .rounded))
        .minimumScaleFactor(0.6)
        .lineLimit(1)
      LeftLine(s: s)
    }
  }
}

struct MediumView: View {
  let s: WidgetSnapshot

  var body: some View {
    HStack(spacing: 16) {
      BudgetRing(s: s, lineWidth: 11).frame(width: 96, height: 96)
      VStack(alignment: .leading, spacing: 5) {
        Text("\(s.monthName) so far")
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.secondary)
        Text(s.spent.money(s.currency))
          .font(.system(size: 22, weight: .bold, design: .rounded))
          .minimumScaleFactor(0.6)
          .lineLimit(1)
        LeftLine(s: s)
        Spacer(minLength: 2)
        if let p = s.lastPayment {
          Label {
            Text("\(p.name) · \(p.amount.money(s.currency))").lineLimit(1)
          } icon: {
            Image(systemName: "arrow.up.right")
          }
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
        }
        if s.pending > 0 {
          Text("\(s.pending) to sort")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(brand)
        }
      }
      Spacer(minLength: 0)
    }
  }
}

/// "₦35,500 left" or "₦4,000 over" -- the line people actually glance for.
struct LeftLine: View {
  let s: WidgetSnapshot

  var body: some View {
    if s.budget <= 0 {
      Text("No budget set")
        .font(.system(size: 12)).foregroundStyle(.secondary)
    } else {
      Text(s.isOver ? "\(s.left.money(s.currency)) over" : "\(s.left.money(s.currency)) left")
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(s.isOver ? overBudget : .secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
  }
}

/// Lock screen, round: just the ring.
struct CircularView: View {
  let s: WidgetSnapshot

  var body: some View {
    Gauge(value: s.usedFraction) {
      Image(systemName: "creditcard")
    } currentValueLabel: {
      Text("\(Int((s.usedFraction * 100).rounded()))")
    }
    .gaugeStyle(.accessoryCircularCapacity)
  }
}

/// Lock screen, wide: the figures in words.
struct RectangularView: View {
  let s: WidgetSnapshot

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text("BankAl · \(s.monthName)").font(.headline).widgetAccentable()
      Text("\(s.spent.money(s.currency)) spent")
      if s.budget > 0 {
        Text(s.isOver ? "\(s.left.money(s.currency)) over" : "\(s.left.money(s.currency)) left")
          .foregroundStyle(.secondary)
      }
    }
    .lineLimit(1)
    .minimumScaleFactor(0.7)
  }
}

/// Before the app has written anything: say what to do, not show zeros.
struct EmptyView_: View {
  let family: WidgetFamily

  var body: some View {
    switch family {
    case .accessoryCircular:
      Image(systemName: "creditcard")
    case .accessoryRectangular:
      Text("Open BankAl to start")
    default:
      VStack(spacing: 6) {
        Image(systemName: "creditcard").font(.title2).foregroundStyle(brand)
        Text("Open BankAl to see this month")
          .font(.system(size: 12, weight: .medium))
          .multilineTextAlignment(.center)
          .foregroundStyle(.secondary)
      }
    }
  }
}

private extension View {
  /// iOS 17 requires widgets to declare their background this way; iOS 16
  /// does not have the API.
  @ViewBuilder func widgetBackground() -> some View {
    if #available(iOSApplicationExtension 17.0, *) {
      containerBackground(for: .widget) { Color(.systemBackground) }
    } else {
      background(Color(.systemBackground))
    }
  }
}
