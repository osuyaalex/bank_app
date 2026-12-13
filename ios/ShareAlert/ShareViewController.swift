import UIKit
import UniformTypeIdentifiers

/// "Share → BankAl": hands one bank alert to the app by hand.
///
/// The Shortcuts automation catches alerts as they arrive. This is for the
/// ones it cannot: an alert that came by email, one from before the
/// automation was set up, or text copied from anywhere else. The user checks
/// which bank sent it, taps Add, and the alert joins the same App Group queue
/// the automation writes to -- the app records it the next time it opens,
/// exactly as it would an automated one.
///
/// Plain UIKit with no storyboard: a share sheet is a small, short-lived
/// screen, and an extension has a tight memory budget, so there is no Flutter
/// in here at all.
final class ShareViewController: UIViewController {

  // MARK: State

  private var alertText = ""
  private var bank = Bank.remembered

  // MARK: Views

  private let card = UIView()
  private let messageView = UITextView()
  private let bankButton = UIButton(configuration: .gray())
  private let previewLabel = UILabel()
  private let addButton = UIButton(configuration: .filled())
  private let spinner = UIActivityIndicatorView(style: .medium)

  private static let brand = UIColor(red: 0x5A / 255, green: 0xA5 / 255, blue: 0xE2 / 255, alpha: 1)

  // MARK: Lifecycle

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor.black.withAlphaComponent(0.25)
    buildCard()
    spinner.startAnimating()
    Task { await loadSharedText() }
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    // Slide the card up rather than have it simply appear.
    card.transform = CGAffineTransform(translationX: 0, y: 40)
    card.alpha = 0
    UIView.animate(withDuration: 0.28, delay: 0, options: .curveEaseOut) {
      self.card.transform = .identity
      self.card.alpha = 1
    }
  }

  // MARK: Reading what was shared

  /// Finds the first piece of text in what the host app handed over.
  ///
  /// Apps share text in different shapes -- some as the item's attributed
  /// content, some as a plain-text attachment -- so both are tried.
  private func loadSharedText() async {
    let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
    var found = items.lazy.compactMap { $0.attributedContentText?.string }.first ?? ""

    if found.isEmpty {
      let providers = items.flatMap { $0.attachments ?? [] }
      for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
        if let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
          found = text
          break
        }
      }
    }

    alertText = found.trimmingCharacters(in: .whitespacesAndNewlines)
    // A bank named in the message beats the one used last time.
    if let named = Bank.mentioned(in: alertText) { bank = named }
    await MainActor.run { show() }
  }

  // MARK: Layout

  private func buildCard() {
    card.backgroundColor = .systemBackground
    card.layer.cornerRadius = 24
    card.layer.cornerCurve = .continuous
    card.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(card)

    let title = UILabel()
    title.text = "Add to BankAl"
    title.font = .systemFont(ofSize: 20, weight: .bold)

    let cancel = UIButton(type: .system)
    cancel.setTitle("Cancel", for: .normal)
    cancel.addAction(UIAction { [weak self] _ in self?.cancel() }, for: .touchUpInside)

    let header = UIStackView(arrangedSubviews: [title, UIView(), cancel])

    messageView.isEditable = false
    messageView.font = .systemFont(ofSize: 14)
    messageView.textColor = .secondaryLabel
    messageView.backgroundColor = .secondarySystemBackground
    messageView.layer.cornerRadius = 14
    messageView.textContainerInset = UIEdgeInsets(top: 12, left: 10, bottom: 12, right: 10)
    messageView.heightAnchor.constraint(equalToConstant: 120).isActive = true

    let bankCaption = UILabel()
    bankCaption.text = "From"
    bankCaption.font = .systemFont(ofSize: 15)
    bankCaption.textColor = .secondaryLabel

    // A pull-down menu rather than a picker wheel: one tap to see every
    // bank, one tap to choose, and the choice reads as a normal button.
    bankButton.showsMenuAsPrimaryAction = true
    bankButton.configuration?.cornerStyle = .capsule
    bankButton.configuration?.image = UIImage(systemName: "chevron.up.chevron.down")
    bankButton.configuration?.imagePlacement = .trailing
    bankButton.configuration?.imagePadding = 6
    bankButton.configuration?.preferredSymbolConfigurationForImage =
      UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)

    let bankRow = UIStackView(arrangedSubviews: [bankCaption, UIView(), bankButton])
    bankRow.alignment = .center

    previewLabel.font = .systemFont(ofSize: 15, weight: .semibold)
    previewLabel.numberOfLines = 0

    addButton.configuration?.baseBackgroundColor = Self.brand
    addButton.configuration?.cornerStyle = .large
    addButton.configuration?.title = "Add"
    addButton.configuration?.buttonSize = .large
    addButton.addAction(UIAction { [weak self] _ in self?.add() }, for: .touchUpInside)

    let stack = UIStackView(arrangedSubviews: [header, messageView, bankRow, previewLabel, spinner, addButton])
    stack.axis = .vertical
    stack.spacing = 16
    stack.setCustomSpacing(24, after: previewLabel)
    stack.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(stack)

    NSLayoutConstraint.activate([
      card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
      card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
      card.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),
      stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 20),
      stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
      stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
      stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20),
    ])

    messageView.isHidden = true
    bankRow.isHidden = false
    addButton.isEnabled = false
  }

  /// Fills the card once the shared text has arrived.
  private func show() {
    spinner.stopAnimating()
    spinner.isHidden = true
    messageView.isHidden = false

    guard !alertText.isEmpty else {
      messageView.text = "Nothing to add: share the text of a bank alert."
      previewLabel.text = nil
      addButton.isEnabled = false
      return
    }
    messageView.text = alertText
    addButton.isEnabled = true
    refreshBank()
    refreshPreview()
  }

  private func refreshBank() {
    bankButton.configuration?.title = bank.name
    bankButton.menu = UIMenu(children: Bank.all.map { option in
      UIAction(title: option.name, state: option == bank ? .on : .off) { [weak self] _ in
        self?.bank = option
        self?.refreshBank()
      }
    })
  }

  /// A quick read of the alert, so the user can see it is the right one.
  ///
  /// Only a preview: the app's own parser, which knows each bank's format,
  /// decides what is actually recorded.
  private func refreshPreview() {
    guard let glance = AlertGlance(alertText) else {
      previewLabel.text = "This doesn't look like a bank alert, but you can still add it."
      previewLabel.textColor = .secondaryLabel
      return
    }
    switch glance.direction {
    case .out:
      previewLabel.text = "↗ \(glance.amount) spent"
      previewLabel.textColor = .label
    case .in:
      previewLabel.text = "↙ \(glance.amount) received"
      previewLabel.textColor = .systemGreen
    case nil:
      previewLabel.text = glance.amount
      previewLabel.textColor = .label
    }
  }

  // MARK: Actions

  private func add() {
    AlertInbox.append(IncomingAlert(id: UUID(), sender: bank.sender, body: alertText, receivedAt: Date()))
    Bank.remembered = bank

    addButton.isEnabled = false
    addButton.configuration?.title = "Added"
    addButton.configuration?.image = UIImage(systemName: "checkmark")
    addButton.configuration?.imagePadding = 6
    UINotificationFeedbackGenerator().notificationOccurred(.success)

    // Long enough to see the tick, short enough not to wait for it.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
      self?.close { $0.completeRequest(returningItems: nil) }
    }
  }

  private func cancel() {
    close { $0.cancelRequest(withError: CocoaError(.userCancelled)) }
  }

  private func close(_ finish: @escaping (NSExtensionContext) -> Void) {
    UIView.animate(withDuration: 0.2, animations: {
      self.card.transform = CGAffineTransform(translationX: 0, y: 40)
      self.card.alpha = 0
      self.view.backgroundColor = .clear
    }, completion: { _ in
      if let context = self.extensionContext { finish(context) }
    })
  }
}

// MARK: - Banks

/// Who sent the alert. The app's parser reads Zenith and Wema with their own
/// hand-written rules, chosen by sender, so this matters more than it looks.
struct Bank: Equatable {
  let name: String
  /// What the app receives as the sender, as an SMS sender ID would read.
  let sender: String
  /// Words in a message that give the bank away.
  let clues: [String]

  static let all: [Bank] = [
    Bank(name: "Access", sender: "AccessBank", clues: ["ACCESS"]),
    Bank(name: "Ecobank", sender: "Ecobank", clues: ["ECOBANK"]),
    Bank(name: "FCMB", sender: "FCMB", clues: ["FCMB"]),
    Bank(name: "Fidelity", sender: "Fidelity", clues: ["FIDELITY"]),
    Bank(name: "First Bank", sender: "FirstBank", clues: ["FIRSTBANK", "FIRST BANK"]),
    Bank(name: "GTBank", sender: "GTBank", clues: ["GTBANK", "GTB", "GUARANTY"]),
    Bank(name: "Kuda", sender: "Kuda", clues: ["KUDA"]),
    Bank(name: "Moniepoint", sender: "Moniepoint", clues: ["MONIEPOINT"]),
    Bank(name: "OPay", sender: "OPay", clues: ["OPAY"]),
    Bank(name: "PalmPay", sender: "PalmPay", clues: ["PALMPAY"]),
    Bank(name: "Stanbic IBTC", sender: "Stanbic", clues: ["STANBIC"]),
    Bank(name: "Sterling", sender: "Sterling", clues: ["STERLING"]),
    Bank(name: "UBA", sender: "UBA", clues: ["UBA"]),
    Bank(name: "Union Bank", sender: "UnionBank", clues: ["UNION BANK", "UNIONBANK"]),
    Bank(name: "Wema / ALAT", sender: "WemaBank", clues: ["WEMA", "ALAT"]),
    Bank(name: "Zenith", sender: "Zenith", clues: ["ZENITH"]),
    Bank(name: "Other", sender: "Bank", clues: []),
  ]

  static func mentioned(in text: String) -> Bank? {
    let upper = text.uppercased()
    return all.first { bank in
      bank.clues.contains { clue in
        upper.range(of: "\\b\(NSRegularExpression.escapedPattern(for: clue))\\b",
                    options: .regularExpression) != nil
      }
    }
  }

  private static let rememberedKey = "bankal.shareLastBank"

  /// Most people have one bank, so the last choice is the best guess.
  static var remembered: Bank {
    get {
      let saved = AppGroup.defaults.string(forKey: rememberedKey)
      return all.first { $0.sender == saved } ?? all.first { $0.sender == "GTBank" }!
    }
    set { AppGroup.defaults.set(newValue.sender, forKey: rememberedKey) }
  }
}

// MARK: - A glance at the alert

/// The amount and direction of an alert, read loosely for the preview only.
struct AlertGlance {
  enum Direction { case out, `in` }

  let amount: String
  let direction: Direction?

  private static let amountPattern = try! NSRegularExpression(
    pattern: #"(?:NGN|₦|\bN)\s?(-?[\d,]+(?:\.\d{1,2})?)"#, options: [.caseInsensitive])
  private static let outWords = try! NSRegularExpression(
    pattern: #"\b(DR|DEBIT|DEBITED|SPENT|WITHDRAWAL|PURCHASE)\b"#, options: [.caseInsensitive])
  private static let inWords = try! NSRegularExpression(
    pattern: #"\b(CR|CREDIT|CREDITED|RECEIVED|DEPOSIT)\b"#, options: [.caseInsensitive])

  init?(_ text: String) {
    let whole = NSRange(text.startIndex..., in: text)
    guard let match = Self.amountPattern.firstMatch(in: text, range: whole),
          let range = Range(match.range(at: 1), in: text),
          let value = Double(text[range].replacingOccurrences(of: ",", with: "")),
          value != 0
    else { return nil }

    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 2
    amount = "₦" + (formatter.string(from: NSNumber(value: abs(value))) ?? "\(abs(value))")

    let out = Self.outWords.firstMatch(in: text, range: whole)?.range.location
    let into = Self.inWords.firstMatch(in: text, range: whole)?.range.location
    switch (out, into) {
    case let (o?, i?): direction = o < i ? .out : .in  // whichever the bank says first
    case (_?, nil): direction = .out
    case (nil, _?): direction = .in
    default: direction = nil
    }
  }
}
