# BankAl on iPhone

**BankAl** is a budgeting app for Nigerian bank accounts. Every time your bank sends you an alert ("₦4,500 was taken from your account at Shoprite"), BankAl reads it, files the payment under the right budget, such as Food or Transport, and shows you how much of your month's budget is left.

On Android this was easy: an app can read your text messages if you allow it. **An iPhone never lets an app read your text messages.** So for a long time BankAl simply didn't work on iPhone.

This document explains how I made it work on iPhone using native iOS code (Swift, SwiftUI and UIKit), the problems I ran into along the way, and how I measured and improved its speed. It's written so anyone can follow it, with or without a programming background. The code is shown in short pieces, each with a link to the full file.

<p align="center">
  <img src="images/demo.gif" width="380" alt="A bank alert arrives, BankAl records it, and the home-screen widget updates">
</p>

<p align="center"><i>A real run on the iPhone simulator: a bank alert comes in, BankAl records it by itself, and the widget on the home screen updates.<br>Everything on the home screen except the BankAl widget is blurred.</i></p>

---

## Contents

1. [The idea in one minute](#1-the-idea-in-one-minute)
2. [What I built](#2-what-i-built)
   - [The "Add Bank Alert" action](#21-the-add-bank-alert-action-app-intents)
   - [A shared box the app and its add-ons can all reach](#22-a-shared-box-the-app-and-its-add-ons-can-all-reach-app-group)
   - [The home-screen widget](#23-the-home-screen-widget-swiftui--widgetkit)
   - [Share → BankAl](#24-share--bankal-uikit-share-extension)
   - [How the Flutter app and the Swift code talk](#25-how-the-flutter-app-and-the-swift-code-talk)
3. [Problems I hit, and how I solved them](#3-problems-i-hit-and-how-i-solved-them)
4. [Measuring and improving speed](#4-measuring-and-improving-speed-instruments)
5. [What is not done yet](#5-what-is-not-done-yet)
6. [Try it yourself](#6-try-it-yourself)
7. [Where everything lives](#7-where-everything-lives)

---

## 1. The idea in one minute

An iPhone won't let BankAl read your messages, but it does let **you** set up a rule in Apple's built-in **Shortcuts** app:

> *"When I get a text message containing 'Acct', run BankAl's **Add Bank Alert** action and pass it the message."*

Nigerian bank alerts almost always contain the word "Acct", so this rule catches them. You set it up once, and from then on every bank alert reaches BankAl by itself, silently and in the background.

```mermaid
flowchart LR
    A["🏦 Bank sends an SMS"] --> B["Shortcuts rule:<br/>message contains 'Acct'"]
    B --> C["BankAl's 'Add Bank Alert'<br/>action (Swift)"]
    C --> D["Shared box<br/>(App Group)"]
    D --> E["BankAl app records it<br/>and updates your budgets"]
    E --> F["Home-screen widget<br/>shows the new total"]
    G["📧 Email or copied alert"] --> H["Share → BankAl<br/>(Share Extension)"]
    H --> D
```

The rest of BankAl is written in **Flutter**, which shares one set of code between Android and iPhone. Everything in this document is **native iPhone code** written specifically for iOS, plus the small amount of Flutter code that connects to it.

---

## 2. What I built

### 2.1 The "Add Bank Alert" action (App Intents)

**In plain words:** BankAl now teaches the Shortcuts app a new action called **Add Bank Alert**. Any shortcut or automation can use it to hand BankAl a message.

<p align="center">
  <img src="images/shortcut-action.png" width="300" alt="The Add Bank Alert action inside a shortcut">
</p>

This is built with Apple's **App Intents** framework. The whole action is one small Swift structure (shortened slightly here):

```swift
struct AddBankAlertIntent: AppIntent {
  static let title: LocalizedStringResource = "Add Bank Alert"
  // Runs in the background: your bank texting you shouldn't pull you out of
  // whatever you were doing.
  static let openAppWhenRun = false

  @Parameter(title: "Message") var message: String
  @Parameter(title: "Sender")  var sender: String?

  func perform() async throws -> some IntentResult {
    AlertInbox.append(IncomingAlert(id: UUID(), sender: sender ?? "",
                                    body: message, receivedAt: Date()))
    return .result()   // finish silently, with no pop-up (see problem 3.3)
  }
}
```

📄 Full file: [`ios/Runner/BankAlertIntake.swift`](../../ios/Runner/BankAlertIntake.swift)

**Setting up the rule, one step per screen.** Creating a Shortcuts automation takes seven taps in another app, and my first version of the instructions was one long page of text that nobody would read, including me. So I rebuilt it as a guide with **one step per screen**: a drawing of exactly what to tap (glowing), a few words, and a "Done, next" button. It appears once, the first time an iPhone user reaches the home screen, and it's always available from the menu.

<p align="center">
  <img src="images/setup-steps.png" alt="The seven setup steps, one per screen">
</p>

BankAl also shows a "Connect your bank alerts" banner until the first alert arrives, and hides the guide for good once alerts are coming in.

---

### 2.2 A shared box the app and its add-ons can all reach (App Group)

**In plain words:** on an iPhone, every app and every add-on (the widget, the share screen) lives in its own sealed room and can't see into the others. An **App Group** is a shared box that all of them are given a key to.

BankAl's add-ons put alerts and figures into that box, and the app reads them from it:

| What goes in the box | Put there by | Read by |
|---|---|---|
| Bank alerts waiting to be recorded | The Shortcuts action, the share screen | The app |
| This month's figures | The app | The widget |

📄 [`ios/Shared/AppGroup.swift`](../../ios/Shared/AppGroup.swift) · [`ios/Shared/WidgetSnapshot.swift`](../../ios/Shared/WidgetSnapshot.swift)

Two details that matter:

- **Nothing gets lost.** The app only removes an alert from the box *after* it has been saved to the database. If anything fails half way, the alert stays in the box and is tried again next time.
- **A "new alert" signal.** Whenever something is added to the box, a system-wide signal (a *Darwin notification*) goes out. If BankAl is open, it records the alert immediately. Section 3.7 explains why this was needed.

```swift
static func append(_ alert: IncomingAlert) {
  var queue = pending()
  // Shortcuts can run an automation twice for one message.
  if queue.contains(where: { $0.sender == alert.sender && $0.body == alert.body }) { return }
  queue.append(alert)
  save(queue)
  // Tell the app, if it's open, that there's something new to record.
  CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
    CFNotificationName(queuedNotification as CFString), nil, nil, true)
}
```

---

### 2.3 The home-screen widget (SwiftUI + WidgetKit)

**In plain words:** a small card on your iPhone's home screen, or lock screen, that shows how much you've spent this month, how much of your budget is left, and your last payment, without opening the app.

<p align="center">
  <img src="images/widget-medium.png" width="420" alt="The BankAl widget on the home screen">
</p>

It comes in four sizes: small and medium for the home screen, and round and rectangular for the lock screen. It follows dark mode, and the ring turns red if you go over budget.

A widget is a separate tiny program. It can't reach the internet database or run any of the Flutter code. So the app does the maths and leaves the finished figures in the shared box, and the widget just draws whatever is there:

```swift
func getTimeline(in context: Context, completion: @escaping (Timeline<SpendEntry>) -> Void) {
  let entry = SpendEntry(date: Date(), snapshot: WidgetSnapshot.load())   // read from the shared box
  let nextHour = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
  completion(Timeline(entries: [entry], policy: .after(nextHour)))
}
```

When the figures change, the app tells iOS to redraw the widget straight away. It only does this when the numbers actually changed, because iOS limits how often a widget may be redrawn.

📄 [`ios/BankAlWidget/BankAlWidget.swift`](../../ios/BankAlWidget/BankAlWidget.swift)

**Helping people find it.** Most people don't know how to add a widget, and iPhone doesn't allow an app to add one by itself. So after someone has had **two payments tracked**, the point where the app has proven useful, BankAl asks once: *"Your month, one glance away. Add BankAl to your home screen?"* It shows a preview of the widget with their own numbers. "Show me how" opens a three-step guide:

<p align="center">
  <img src="images/widget-guide.png" alt="Three-step guide for adding the widget">
</p>

BankAl checks with iOS first and never asks someone who has already added the widget.

*(Android has the same widget, written in Kotlin. There, the app can ask Android to place it with one tap.)*

---

### 2.4 Share → BankAl (UIKit Share Extension)

**In plain words:** some alerts can't be caught by the Shortcuts rule: alerts sent by **email**, old alerts from before the rule was set up, or text copied from somewhere. For those, you can select the text in any app, tap **Share**, and choose **BankAl**.

A small card slides up showing:

- **the alert text**;
- **which bank sent it**, guessed from the message, or the bank you picked last time, with a menu of 16 Nigerian banks to change it;
- **a quick preview**, such as *"↗ ₦4,500 spent"* or *"↙ ₦20,000 received"*, so you can check it's the right message;
- an **Add** button.

It's built with **UIKit** (Apple's older, hands-on way of building screens) and contains no Flutter at all. Share screens are given very little memory by iOS, so it needs to be small and quick. The alert goes into the same shared box as the Shortcuts action, so the app treats both exactly the same way.

```swift
private func add() {
  AlertInbox.append(IncomingAlert(id: UUID(), sender: bank.sender,
                                  body: alertText, receivedAt: Date()))
  Bank.remembered = bank                       // most people only have one bank
  addButton.configuration?.title = "Added"
  UINotificationFeedbackGenerator().notificationOccurred(.success)   // a small vibration
  DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
    self?.close { $0.completeRequest(returningItems: nil) }
  }
}
```

The bank matters more than it looks: BankAl reads Zenith and Wema alerts with special rules of their own, chosen by who sent the message.

📄 [`ios/ShareAlert/ShareViewController.swift`](../../ios/ShareAlert/ShareViewController.swift)

---

### 2.5 How the Flutter app and the Swift code talk

The Flutter side and the Swift side talk through a **method channel**, which works like a phone line between the two. Flutter can ask Swift for things, and Swift can call Flutter:

| Call | Direction | What it does |
|---|---|---|
| `pending` | Flutter → Swift | "Give me the alerts waiting in the shared box." |
| `remove` | Flutter → Swift | "These are saved now; take them out of the box." |
| `updateWidget` | Flutter → Swift | "Here are this month's figures for the widget." |
| `widgetInstalled` | Flutter → Swift | "Has the user put the widget on their screen?" |
| `alertsQueued` | Swift → Flutter | "A new alert just arrived. Record it now." |

📄 [`ios/Runner/AppDelegate.swift`](../../ios/Runner/AppDelegate.swift) · [`lib/data/handed_in_alerts.dart`](../../lib/data/handed_in_alerts.dart) · [`lib/data/widget_bridge.dart`](../../lib/data/widget_bridge.dart)

---

## 3. Problems I hit, and how I solved them

These are real problems from this work, in the order they happened.

### 3.1 The project wouldn't open in Xcode at all

**What happened:** Xcode, Apple's tool for building iPhone apps, said the app's build plan didn't exist.

**How I found it:** looking through the iOS folder, seven of Xcode's files had an extra `.xml` on the end of their names, for example `Main.storyboard.xml` instead of `Main.storyboard`, so Xcode couldn't recognise them. The project's history showed they had been saved that way since the very first save in February 2025, so the iPhone version had never been buildable from the repository.

**Fix:** renamed the seven files back.

### 3.2 The newest Xcode refused to build the Firebase libraries

**What happened:** BankAl uses Google's Firebase for its database and sign-in. With the latest Xcode, the build failed with errors deep inside Firebase's own code.

**How I found it:** the errors were inside Firebase's code, not BankAl's, which pointed at an older Firebase version meeting a newer Xcode.

**Fix:** updated Firebase to the newest release *within the same major version*. That fixed the build while avoiding the bigger changes a new major version brings, which could break other parts of the app.

### 3.3 A friendly "Saved!" pop-up silently held up every alert after it

**What happened:** my first version of the action showed a little "Saved to BankAl" message. While testing, alerts started piling up and not arriving.

**How I found it:** Shortcuts waits for you to dismiss that pop-up before it runs the automation again. So the first alert was saved, and every later one queued behind a pop-up nobody was looking at.

**Fix:** the action now finishes silently. You only see Shortcuts' own small tick.

### 3.4 "Hot restart" doesn't reload Swift code

**What happened:** after adding new Swift code, the app crashed with *"MissingPluginException: no implementation found for method remove"*.

**How I found it:** Flutter's quick "hot restart" only reloads the Flutter code. The phone was still running the *old* Swift code, which didn't have the new `remove` call yet. A full stop-and-run fixed it.

**What this uncovered:** a failure at the "remove" step was stopping the budget totals from being updated. I reordered the steps so the totals, which are what the user sees, are always updated first, and a failed clean-up can't block them.

### 3.5 "3 handed in, 0 recorded"

**What happened:** three alerts reached the app, but none were recorded, and they were also removed from the box.

**How I found it:** I traced the function that saves an alert. It returned "nothing" in two completely different situations: *"this alert was already saved before"* (fine, safe to remove) and *"saving failed"* (not fine, keep it for a retry). The app couldn't tell the two apart.

**Fix:** the iPhone import now calls the saving step directly and handles each outcome separately. A failed save stays in the box and is tried again later.

### 3.6 Fitting the widget into a Flutter project

**What happened:** an iPhone widget is a separate program packed inside the app, and Flutter projects aren't set up for one out of the box. The first build with the widget failed because Xcode couldn't find the widget's settings file.

**How I found it:** the error showed Xcode looking for the file one folder too high: the file's location was recorded relative to the wrong folder.

**Fix:** corrected the location. I also placed the step that copies the widget into the app *before* Flutter's own final build step. That order matters because the other way round is a known cause of a "dependency cycle" (step A waiting on step B, which is waiting on step A). And I gave the widget and the share screen the same settings file, so they always carry the same version number as the app.

### 3.7 Some alerts arrived 22 seconds late, or not until much later

**What happened:** while measuring speed (section 4), two alerts took about 22 seconds to show up instead of about 3.

**How I found it:** I recorded the screen and looked frame by frame. The Shortcuts tick appeared in the Dynamic Island *after* BankAl was already on screen. BankAl checks the box when it opens, so it had checked a moment too early, found nothing, and wouldn't check again until the next time it was opened. On a real phone, the same thing would happen if an alert arrived **while you were using BankAl**: it would sit there until you left the app and came back.

**Fix:** the "new alert" signal from section 2.2. As soon as an alert is put in the box, BankAl hears about it and records it. If it's already in the middle of recording, it goes round once more afterwards, because the run already in progress may have looked too early. I tested the exact situation again with timestamps:

| Time | What happened |
|---|---|
| 00:26:05.6 | BankAl opens and checks the box. Nothing there yet. |
| 00:26:07.3 | The Shortcut puts the alert in the box. BankAl gets the signal in the **same millisecond**. |
| 00:26:10.9 | Alert recorded. Before the fix, it would have waited until the next time BankAl was opened. |

### 3.8 Firebase's security check fails on the simulator

**What happened:** Firebase *App Check*, which proves requests come from the real BankAl app, can't run on the iPhone simulator because the simulator isn't real Apple hardware.

**Fix:** BankAl now uses App Check's special debug mode in test builds and Apple's real check (*App Attest*) in release builds.

---

## 4. Measuring and improving speed (Instruments)

I used **Instruments**, Apple's tool for measuring an app's speed and memory, together with timers I placed in the code.

**The widget is light.** Redrawing it takes about **25 milliseconds** of processor time, almost all of it inside Apple's own code. It uses **15.6 MB** of memory against iOS's limit of about 30 MB for widgets. It gets the new figures **60 milliseconds** after the app has them. Nothing there needed fixing.

**Recording an alert was slower than it needed to be.** Timing each step of recording one alert showed about 4 seconds in total, mostly spent on **four updates to the online database made one after another**, even though none of them depends on the others:

1. updating the older-style monthly record;
2. saving the new totals;
3. checking whether any budget has just been exceeded;
4. sending the figures to the widget.

**Fix:** run the four at the same time, so the total time is roughly the slowest one instead of all four added together. If one of them fails, the others still finish.

```dart
await Future.wait([
  db.runTransaction(/* update the older-style monthly record */),
  monthRef(key).set({'spend': byCategory, 'charges': charges}, SetOptions(merge: true)),
  _warnOnNewlyOverBudget(key, byCategory),
  _publishToWidget(key, monthTotal, lastPayment),
]);
```

| | Before | After |
|---|---|---|
| Recalculating the month's totals | 2.2 – 3.2 s | **1.3 – 1.6 s** |
| Recording one alert, start to finish | 3.4 – 4.3 s | **2.8 – 3.2 s** |
| Widget told to update, after BankAl opens | about 3.8 s | **about 1.9 s** |

*(Measured on the iPhone simulator over several runs each. The temporary timers were removed afterwards.)*

The same calculation runs after every change in the app (sorting a payment, correcting one, an Android SMS scan), so all of those got faster too, on Android as well as iPhone.

📄 [`lib/data/spend_repository.dart`](../../lib/data/spend_repository.dart) (`rebuildCurrentMonthTotals`)

---

## 5. What is not done yet

I'd rather be clear about these than leave them unsaid:

- **Crash reports from real users (Xcode Organizer).** BankAl isn't on the App Store or TestFlight yet, so Apple has no crash reports to show.
- **App launch time.** Flutter test builds on the simulator are deliberately slow, so launch timings there would be meaningless. This needs a real iPhone with a performance build. That's next.
- **Testing with real bank texts on a real iPhone.** Everything above was tested on the iPhone simulator with realistic alert messages. The end-to-end test with a real bank SMS on a physical iPhone is the next step.

---

## 6. Try it yourself

### Easiest: watch it

The animation at the top of this page is a real, unedited run, trimmed and captioned.

### Run it on the iPhone simulator (for developers)

You'll need a Mac with **Xcode** and **Flutter** installed. This was built with Xcode 27.2 and Flutter 3.47.5.

```bash
git clone https://github.com/osuyaalex/bank_app.git
cd bank_app
flutter pub get
open -a Simulator
flutter run            # pick the iPhone simulator when asked
```

Create an account in the app. A simulator can't receive text messages, so to send BankAl a test alert:

1. In the simulator's **Shortcuts** app, create a shortcut named **BankAl Test** with one action, **Add Bank Alert**. Set **Message** to *Shortcut Input* and **Sender** to `WemaBank`.
2. Run this on your Mac. It hands the shortcut a sample alert:

```bash
xcrun simctl openurl booted "shortcuts://run-shortcut?name=BankAl%20Test&input=text&text=DR%3ANGN%202%2C500.00%0AAcct%20No%3A0123456789%0ADesc%20%3APOS%20Buy%20on%2014-12-2026%40Psk*chowdeck%0ABal%20%3ANGN%2012%2C000.00"
```

3. Open BankAl. The ₦2,500 payment appears, ready to be sorted into a budget.

### On a real iPhone

Installing it on a phone requires signing it with an Apple developer account, and the bank-alert feature needs real bank texts. The practical way to try it on a real iPhone will be **TestFlight**, Apple's beta-testing app, once BankAl is published there.

---

## 7. Where everything lives

| What | File |
|---|---|
| "Add Bank Alert" action | [`ios/Runner/BankAlertIntake.swift`](../../ios/Runner/BankAlertIntake.swift) |
| Shared box, alert queue, "new alert" signal | [`ios/Shared/AppGroup.swift`](../../ios/Shared/AppGroup.swift) |
| Figures shared with the widget | [`ios/Shared/WidgetSnapshot.swift`](../../ios/Shared/WidgetSnapshot.swift) |
| Home and lock-screen widget | [`ios/BankAlWidget/BankAlWidget.swift`](../../ios/BankAlWidget/BankAlWidget.swift) |
| Share → BankAl screen | [`ios/ShareAlert/ShareViewController.swift`](../../ios/ShareAlert/ShareViewController.swift) |
| Flutter ↔ Swift connection | [`ios/Runner/AppDelegate.swift`](../../ios/Runner/AppDelegate.swift) |
| Recording handed-in alerts | [`lib/firebase network/sms_service.dart`](../../lib/firebase%20network/sms_service.dart), [`lib/data/background_scan.dart`](../../lib/data/background_scan.dart) |
| Setup guide and widget guide | [`lib/main_page/iphone_alerts_setup_page.dart`](../../lib/main_page/iphone_alerts_setup_page.dart), [`lib/main_page/widget_guide_page.dart`](../../lib/main_page/widget_guide_page.dart) |
| Android widget (Kotlin) | [`android/app/src/main/kotlin/com/example/banking_app/MonthSpendWidget.kt`](../../android/app/src/main/kotlin/com/example/banking_app/MonthSpendWidget.kt) |
