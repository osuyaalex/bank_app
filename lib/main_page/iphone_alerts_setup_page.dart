import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// How an iPhone user gets their bank alerts into the app.
///
/// Android reads the SMS inbox; iOS lets no app do that. On iPhone the user
/// creates a Shortcuts automation once, and from then on every bank text is
/// handed to the app's "Add Bank Alert" action as it arrives. The app cannot
/// create that automation for them -- Apple does not allow it -- so this
/// screen is the whole of the setup, and it has to be plain enough to follow
/// with the Shortcuts app open beside it.
class IphoneAlertsSetupPage extends StatelessWidget {
  const IphoneAlertsSetupPage({super.key});

  static const _seenKey = 'iphoneAlertSetupSeen';

  /// Whether the screen has been shown once, so it can open itself on a
  /// first launch and then only from the menu.
  static Future<bool> seen() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_seenKey) ?? false;
    } catch (_) {
      // Rather miss the automatic showing than show it on every launch.
      return true;
    }
  }

  static Future<void> markSeen() async {
    try {
      await (await SharedPreferences.getInstance()).setBool(_seenKey, true);
    } catch (_) {/* shown again next launch, which is harmless */}
  }

  static const _steps = <(String, String)>[
    (
      'Open Shortcuts and start an automation',
      'Go to the Automation tab at the bottom and tap New Automation '
          '(or + at the top).',
    ),
    (
      'Choose Message',
      'Leave Sender empty. Under Message Contains, type a word every alert '
          'from your bank includes. "Acct" works for most Nigerian banks.',
    ),
    (
      'Choose Run Immediately',
      'Not "Run After Confirmation" -- otherwise you would have to tap every '
          'time your bank texts you. Then tap Next.',
    ),
    (
      'Add BankAl\'s action',
      'Tap New Blank Automation, search for "Add Bank Alert" and add it.',
    ),
    (
      'Pass it the message',
      'Tap Message and choose Shortcut Input. Then tap Sender, choose '
          'Shortcut Input again, tap it and pick Sender.',
    ),
    (
      'Tap Done',
      'From now on each bank alert is recorded as it arrives, and shows here '
          'the next time you open BankAl.',
    ),
  ];

  Future<void> _openShortcuts(BuildContext context) async {
    final opened = await launchUrl(Uri.parse('shortcuts://'));
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Open the Shortcuts app from your home screen.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text('Bank alerts on iPhone', style: TextStyle(fontSize: 18)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text(
              'iPhones don\'t let apps read your messages. Instead, you can '
              'have your iPhone pass each bank alert to BankAl as it arrives. '
              'It takes about a minute to set up, once.',
              style: th.bodyMedium?.copyWith(color: Colors.black87, height: 1.4),
            ),
            const SizedBox(height: 20),
            for (var i = 0; i < _steps.length; i++)
              _Step(number: i + 1, title: _steps[i].$1, detail: _steps[i].$2),
            const SizedBox(height: 4),
            Text(
              'Only alerts that arrive after setup come in. If one of your banks '
              'doesn\'t use "Acct", add a second automation with a word it does use.',
              style: th.bodySmall?.copyWith(color: Colors.black54, height: 1.4),
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xff5AA5E2),
                minimumSize: const Size.fromHeight(50),
              ),
              onPressed: () => _openShortcuts(context),
              child: const Text('Open Shortcuts'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('I\'ll do it later'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.detail});

  final int number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final th = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: const Color(0xffE8F2FB),
            child: Text(
              '$number',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xff2F7CC0),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: th.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(detail,
                    style: th.bodySmall?.copyWith(color: Colors.black54, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
