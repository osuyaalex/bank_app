import 'dart:io' show Platform;

import 'package:permission_handler/permission_handler.dart';

/// Where this phone's bank alerts come from.
///
/// On Android the app reads the SMS inbox itself, which needs the SMS
/// permission. iOS has no such permission and never will: no app can read
/// Messages. There, alerts are handed in one at a time by a Shortcuts
/// automation (see `ios/Runner/BankAlertIntake.swift`), so there is nothing
/// to ask for and nothing the user can have refused.
class AlertSource {
  AlertSource._();

  /// True where the app reads the SMS inbox itself.
  static bool get readsInbox => Platform.isAndroid;

  /// Whether the app has what it needs to receive bank alerts.
  ///
  /// Always true on iPhone, so screens built around the Android permission
  /// stop telling iPhone users to switch on something that does not exist.
  static Future<bool> hasAccess() async {
    if (!readsInbox) return true;
    return Permission.sms.isGranted;
  }
}
