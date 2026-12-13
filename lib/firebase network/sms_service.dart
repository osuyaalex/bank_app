import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/alert_source.dart';
import '../data/handed_in_alerts.dart';
import '../data/sms_inbox.dart';
import '../data/models.dart';
import '../data/pending_notifications.dart';
import '../data/spend_repository.dart';
import '../data/unseen_activity.dart';
import '../parsing/bank_alert.dart';

class SmsService{
  /// The one result the caller acts on.
  static const permissionDenied = 'SMS permission denied.';

  /// Scans recent messages, returning an error to show or null on success.
  ///
  /// Typed, and deliberately. It was `dynamic`, returned a String on the
  /// permission path and a bool at the end, and the home screen assigned the
  /// result to a `String?` -- so every *successful* scan threw
  /// `type 'bool' is not a subtype of type 'String?'`. The failure was
  /// invisible because it landed in a catch that only printed.
  Future<String?> getSmsMessages() async {
    // iPhone: no inbox to read, only the alerts Shortcuts has handed in.
    if (!AlertSource.readsInbox) return _recordHandedIn();

    var status = await Permission.sms.status;
    if (!status.isGranted) {
      status = await Permission.sms.request();
      if (!status.isGranted) {
        // ignore: avoid_print
        print('SMS permission denied.');
        return permissionDenied;
      }
    }

    final repo = SpendRepository();
    final marker = await _lastScanAt();
    final since = marker.since;

    // Not getAllSms: since flutter_sms_inbox 1.0.5 that silently returns only
    // the 200 most recent messages across inbox, sent and drafts.
    final messages = await SmsInbox.readRecent();
    messages.sort((a, b) => b.date!.compareTo(a.date!));

    DateTime? newest;
    var seen = 0;
    var pending = 0;
    var alerted = 0;

    for (final message in messages) {
      final when = message.date;
      if (when == null) continue;
      // Everything since the last scan, not merely today.
      //
      // This used to stop at the first message that was not from today, on
      // the assumption that the app is opened daily. It is not: a transaction
      // arriving on an evening the user never reopened the app was skipped
      // that night and skipped forever after, because the next scan only
      // looked at its own today. A real ₦7,500 data purchase was missing from
      // the records entirely, and nothing anywhere said so.
      if (!when.isAfter(since)) break;

      newest ??= when;
      seen++;

      final smsBody = message.body;
      if (smsBody == null || smsBody.isEmpty) continue;

      final outcome = await _recordOne(
        repo: repo,
        id: message.id!.toString(),
        sender: message.sender ?? '',
        body: smsBody,
        when: when,
        firstRun: marker.firstRun,
        mayAlert: alerted < _maxAlertsPerScan,
      );
      if (outcome.pending) pending++;
      if (outcome.alerted) alerted++;
    }

    // Anything beyond the first few becomes one line instead of a stack.
    if (pending > alerted && alerted > 0) {
      await PendingNotifications.showBacklog(pending - alerted);
    }

    // Only after a clean pass. Advancing the marker on a scan that threw
    // half way would skip whatever it had not reached yet.
    if (newest != null) await _setLastScanAt(newest);
    // ignore: avoid_print
    print('SCAN: $seen new, $pending pending, $alerted alerted '
        '(firstRun=${marker.firstRun})');

    {
      // Totals are derived from the records, so refresh them once the scan
      // has written whatever it found.
      try {
        await repo.rebuildCurrentMonthTotals();
      } catch (e) {
        // ignore: avoid_print
        print('Totals rebuild after scan failed: $e');
      }
    }

    return null;
  }

  /// Records one bank alert: parses it, files it, and asks about it if it is
  /// news nobody has sorted. Shared by the Android inbox scan and the iPhone
  /// import, so an alert is treated the same whichever way it arrived.
  ///
  /// `recorded` is false only when the alert parsed and the write failed, so
  /// the iPhone import knows to keep it and try again.
  Future<({bool pending, bool alerted, bool recorded})> _recordOne({
    required SpendRepository repo,
    required String id,
    required String sender,
    required String body,
    required DateTime when,
    required bool firstRun,
    required bool mayAlert,
  }) async {
    const nothing = (pending: false, alerted: false, recorded: true);
    switch (classifyAlert(body)) {
      case AlertKind.debit:
      case AlertKind.credit:
      case AlertKind.charge:
        final parsed = parseAlert(sender, body);
        if (parsed == null) return nothing;
        // Dated from the message where the bank printed none, so an alert
        // without its own timestamp still lands in the right month.
        final alert =
            parsed.occurredAt == null ? parsed.copyWith(occurredAt: when) : parsed;
        // Not `mirrorLegacyWrite`: it answers null both for "already counted"
        // and for "the write failed", and the iPhone import has to tell those
        // apart -- one is done, the other must stay queued for a retry. The
        // outcome for the Android scan is unchanged: a failure is still logged
        // and skipped, never allowed to break the scan.
        final TransactionRecord? mirrored;
        try {
          mirrored = await repo.recordTransaction(
            smsId: id,
            alert: alert,
            map: await repo.counterparties(),
          );
        } catch (e) {
          // ignore: avoid_print
          print('mirror write failed for $id: $e');
          return (pending: false, alerted: false, recorded: false);
        }
        // Already counted on an earlier run: nothing new, but done.
        if (mirrored == null) return nothing;
        // Filed on its own, into a budget the user has not looked at
        // since. Recorded so the home screen can say which one, instead of
        // leaving them to open every category and try to remember what was
        // there before.
        //
        // Guarded by `firstRun` for the same reason the notification below
        // is: the first scan is a backfill of history, not news, and
        // marking a hundred of them would light the whole screen on the
        // one day the user has never seen any of it.
        if (mirrored.status == TxnStatus.labeled &&
            mirrored.categoryId != null &&
            !firstRun) {
          await UnseenActivity.record(mirrored.categoryId!, id);
        }

        if (mirrored.status != TxnStatus.pending) {
          return nothing;
        }
        // Nothing else tells the user an unrecognised transaction is
        // waiting, so ask -- but only about something that just happened,
        // and only a few times.
        //
        // A first run is a backfill, not news: the user has not been away
        // from the app, they have just arrived at it, and the batch screen
        // is where that history gets sorted. Notifying there buried a new
        // user under one alert per transaction while they were still
        // onboarding.
        final isNews = DateTime.now().difference(when) < _newsWindow;
        if (!firstRun && isNews && mayAlert) {
          await PendingNotifications.show(
            mirrored,
            currencySymbol: await repo.currencySymbol(),
            quickPicks: await repo.pickerCategories(),
          );
          return (pending: true, alerted: true, recorded: true);
        }
        return (pending: true, alerted: false, recorded: true);
      case AlertKind.other:
        return nothing;
    }
  }

  /// The iPhone counterpart of the inbox scan.
  ///
  /// There is no inbox and no "since" marker: the queue holds exactly the
  /// alerts not yet recorded, each handed in as it arrived. Every one is news,
  /// so none of the first-run backfill caution applies.
  Future<String?> _recordHandedIn() async {
    final messages = await HandedInAlerts.pending();
    if (messages.isEmpty) return null;
    // Alerts are arriving, so the setup walkthrough has done its job.
    await HandedInAlerts.markReceived();

    final repo = SpendRepository();
    final done = <String>[];
    var pending = 0;
    var alerted = 0;

    for (final m in messages) {
      final outcome = await _recordOne(
        repo: repo,
        id: m.id,
        sender: m.sender,
        body: m.body,
        when: m.receivedAt ?? DateTime.now(),
        firstRun: false,
        mayAlert: alerted < _maxAlertsPerScan,
      );
      if (outcome.pending) pending++;
      if (outcome.alerted) alerted++;
      // A failed write stays queued for the next import.
      if (outcome.recorded) done.add(m.id);
    }

    if (pending > alerted && alerted > 0) {
      await PendingNotifications.showBacklog(pending - alerted);
    }
    // Totals first: they are what the user sees, and must not wait on the
    // queue being tidied.
    try {
      await repo.rebuildCurrentMonthTotals();
    } catch (e) {
      // ignore: avoid_print
      print('Totals rebuild after import failed: $e');
    }

    // If this fails the alerts are simply offered again next time. Writes are
    // keyed by alert id, so that re-records the same entries rather than
    // counting anything twice.
    try {
      await HandedInAlerts.remove(done);
    } catch (e) {
      // ignore: avoid_print
      print('Clearing recorded alerts failed: $e');
    }
    // ignore: avoid_print
    print('IMPORT: ${messages.length} handed in, ${done.length} recorded, '
        '$pending pending, $alerted alerted');
    return null;
  }

  static const _lastScanKey = 'lastSmsScanAt';

  /// When the inbox was last read to the end.
  ///
  /// A first run has no marker, and reaching back through the whole inbox
  /// would re-do the migration's work. Thirty days is enough to cover an app
  /// that has been uninstalled for a while without turning every fresh
  /// install into a full history import.
  Future<({DateTime since, bool firstRun})> _lastScanAt() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final millis = prefs.getInt(_lastScanKey);
      if (millis != null) {
        return (
          since: DateTime.fromMillisecondsSinceEpoch(millis),
          firstRun: false
        );
      }
    } catch (_) {/* fall through to the default window */}
    return (
      since: DateTime.now().subtract(const Duration(days: 30)),
      firstRun: true
    );
  }

  /// At most this many "what was this?" notifications from one scan.
  ///
  /// Anything beyond it becomes a single summary. A notification per pending
  /// transaction is right for one arriving now and catastrophic for a
  /// backfill: reaching back thirty days on a first run produced one per
  /// transaction across a month, which is what a new user actually saw.
  static const _maxAlertsPerScan = 3;

  /// A message older than this is history, not news.
  ///
  /// Asking "what was this?" about a payment from last week is a question the
  /// user cannot answer from memory, and it arrives with no context.
  static const _newsWindow = Duration(hours: 12);

  Future<void> _setLastScanAt(DateTime when) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastScanKey, when.millisecondsSinceEpoch);
    } catch (_) {
      // A marker that will not persist means the next scan re-reads a little
      // more than it needed to. Writes are keyed by SMS id, so that is wasted
      // work rather than double counting.
    }
  }
}