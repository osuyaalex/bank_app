import 'package:flutter/services.dart';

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
