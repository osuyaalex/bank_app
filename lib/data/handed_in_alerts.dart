import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'migration.dart' show InboxMessage;

/// Bank alerts handed to the app on iPhone, where it cannot read the inbox.
///
/// A Shortcuts automation passes each bank text to the native "Add Bank
/// Alert" action, which queues it (see `ios/Runner/BankAlertIntake.swift`).
/// This reads that queue, and removes entries only once they are recorded.
class HandedInAlerts {
  HandedInAlerts._();

  static const _channel = MethodChannel('bankal/ios_alerts');

  /// Everything waiting to be recorded, oldest first.
  static Future<List<InboxMessage>> pending() async {
    final raw =
        await _channel.invokeListMethod<Map<Object?, Object?>>('pending') ??
            const [];
    return [
      for (final m in raw)
        InboxMessage(
          id: 'ios-${m['id']}',
          sender: m['sender'] as String? ?? '',
          body: m['body'] as String? ?? '',
          receivedAt: DateTime.fromMillisecondsSinceEpoch(
              m['receivedAt'] as int? ?? 0),
        ),
    ];
  }

  static const _everReceivedKey = 'iphoneAlertEverReceived';

  /// Whether an alert has ever been handed in on this phone -- the sign that
  /// the Shortcuts automation is set up, so nobody needs showing how.
  static Future<bool> everReceived() async {
    bool value;
    try {
      value = (await SharedPreferences.getInstance()).getBool(_everReceivedKey) ??
          false;
    } catch (_) {
      value = false;
    }
    received.value = value;
    return value;
  }

  /// The same answer, for screens that should change the moment it does --
  /// the home banner disappears when the first alert arrives. Null until
  /// [everReceived] has been read once.
  static final received = ValueNotifier<bool?>(null);

  static Future<void> markReceived() async {
    received.value = true;
    try {
      await (await SharedPreferences.getInstance())
          .setBool(_everReceivedKey, true);
    } catch (_) {/* asked once more at worst */}
  }

  /// Calls [onQueued] whenever an alert is queued while the app is open, so
  /// it can be recorded without waiting for the app to be reopened. Null
  /// stops listening.
  static void listen(void Function()? onQueued) {
    _channel.setMethodCallHandler(onQueued == null
        ? null
        : (call) async {
            if (call.method == 'alertsQueued') onQueued();
          });
  }

  /// Takes recorded alerts off the queue. [ids] are as [pending] gave them.
  static Future<void> remove(Iterable<String> ids) async {
    final native = [
      for (final id in ids)
        if (id.startsWith('ios-')) id.substring(4),
    ];
    if (native.isEmpty) return;
    await _channel.invokeMethod('remove', native);
  }
}
