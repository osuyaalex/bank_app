import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hands the home-screen widget the figures it shows, on both phones.
///
/// Neither widget can run Dart or reach Firestore, so each draws whatever was
/// last handed to it here:
///
/// * iPhone: a SwiftUI widget in its own process, reached through the App
///   Group -- Swift saves the figures there and asks WidgetKit to redraw.
/// * Android: a Kotlin `AppWidgetProvider` that reads the same preferences
///   file Flutter writes. Writing there works even from the background SMS
///   scan, where no Flutter screen exists to ask for a redraw; the widget
///   picks the figures up on its next one.
///
/// Called after every rebuild of the month's totals -- the one place a scan, an import, a
/// tag and a correction all pass through -- so it is never behind the app.
class WidgetBridge {
  WidgetBridge._();

  static const _ios = MethodChannel('bankal/ios_alerts');
  static const _android = MethodChannel('bankal/widget');
  static const _snapshotKey = 'widgetSnapshot';

  static Future<void> publish({
    required String monthName,
    required double spent,
    required double budget,
    required String currency,
    required int pending,
    ({String name, double amount, DateTime at})? lastPayment,
  }) async {
    final figures = {
      'monthName': monthName,
      'spent': spent,
      'budget': budget,
      'currency': currency,
      'pending': pending,
      if (lastPayment != null)
        'lastPayment': {
          'name': lastPayment.name,
          'amount': lastPayment.amount,
          'at': lastPayment.at.millisecondsSinceEpoch,
        },
    };
    try {
      if (Platform.isIOS) {
        await _ios.invokeMethod('updateWidget', figures);
      } else if (Platform.isAndroid) {
        final prefs = await SharedPreferences.getInstance();
        final encoded = jsonEncode(figures);
        if (prefs.getString(_snapshotKey) == encoded) return; // nothing moved
        await prefs.setString(_snapshotKey, encoded);
        try {
          await _android.invokeMethod('refresh');
        } on MissingPluginException {
          // The background scan's engine has no activity to answer. The
          // figures are saved; the widget shows them on its next redraw.
        }
      }
    } catch (e) {
      // A stale widget is no reason to fail the rebuild that called this.
      // ignore: avoid_print
      print('Widget update failed: $e');
    }
  }

  /// Whether the user has put the BankAl widget on their home (or iPhone lock)
  /// screen. False when the phone cannot say.
  static Future<bool> isInstalled() async {
    try {
      if (Platform.isIOS) {
        return await _ios.invokeMethod<bool>('widgetInstalled') ?? false;
      }
      if (Platform.isAndroid) {
        return await _android.invokeMethod<bool>('isInstalled') ?? false;
      }
    } catch (_) {
      /* cannot tell: treat as not placed */
    }
    return false;
  }

  /// Android only: asks the launcher to place the widget, which shows its own
  /// "Add to home screen?" dialog. False where the launcher cannot -- the
  /// caller then shows how to add it by hand. iPhone never can.
  static Future<bool> requestPin() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _android.invokeMethod<bool>('requestPin') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// "CHOWDECK" -> "Chowdeck", "NETFLIXCOM" -> "Netflixcom". Counterparty keys
  /// are upper-cased for matching; the widget has room for one short name.
  static String displayName(String key) => key
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');
}
