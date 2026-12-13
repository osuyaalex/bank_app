import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/handed_in_alerts.dart';
import 'widget/step_walkthrough.dart';

/// How an iPhone user gets their bank alerts into the app, one step at a time.
///
/// iOS lets no app read Messages, so the user creates a Shortcuts automation
/// once and the phone hands each bank text over as it arrives. The app cannot
/// create that automation for them, so this walkthrough is the whole setup.
///
/// One instruction per screen, with a drawing of the thing to tap, because the
/// first version -- six steps as paragraphs on one page -- was not read even by
/// the people who wrote it. The user leaves for Shortcuts between steps; the
/// page they were on is still here when they come back.
class IphoneAlertsSetupPage extends StatelessWidget {
  const IphoneAlertsSetupPage({super.key});

  static const _seenKey = 'iphoneAlertSetupSeen';

  /// Whether the walkthrough should still open by itself: not once it has been
  /// shown, and not once alerts are arriving, which means it is already done.
  static Future<bool> seen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getBool(_seenKey) ?? false) ||
          await HandedInAlerts.everReceived();
    } catch (_) {
      // Rather miss the automatic showing than show it on every launch.
      return true;
    }
  }

  static Future<void> markSeen() async {
    try {
      await (await SharedPreferences.getInstance()).setBool(_seenKey, true);
    } catch (_) {/* worst case it opens once more */}
  }

  static Future<void> _openShortcuts(BuildContext context) async {
    final opened = await launchUrl(Uri.parse('shortcuts://'));
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Open Shortcuts from your home screen.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final openShortcuts =
        (label: 'Open Shortcuts', onTap: () => _openShortcuts(context));
    return StepWalkthrough(
      doneTitle: 'You\'re all set',
      doneText: 'Your next bank alert lands in BankAl by itself.',
      steps: [
        WalkStep('Open the Shortcuts app', 'It\'s already on your iPhone.',
            const _ShortcutsIcon(), link: openShortcuts),
        WalkStep('Tap Automation, then +', null, const _TabBarPicture(),
            link: openShortcuts),
        const WalkStep('Pick Message', null, _TriggerListPicture()),
        const WalkStep('Type Acct under\n"Message Contains"',
            'Almost every Nigerian bank alert has it.', _ContainsPicture()),
        const WalkStep('Choose Run Immediately',
            'So you never have to tap anything.', _RunImmediatelyPicture()),
        const WalkStep('Add "Add Bank Alert"',
            'Tap New Blank Automation, then search.', _SearchPicture()),
        const WalkStep('Fill in Message and Sender',
            'Tap each one and pick Shortcut Input.', _ActionPicture()),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Pictures: small drawings of the Shortcuts screens, with the thing to tap
// glowing. Drawn rather than screenshotted, so they stay sharp and can be
// simplified down to the one element that matters on each step.
// ---------------------------------------------------------------------------

class _ShortcutsIcon extends StatelessWidget {
  const _ShortcutsIcon();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Glow(
          radius: 34,
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff3B5BDB), Color(0xffE64980)],
              ),
            ),
            child: const Icon(Icons.layers_rounded, size: 64, color: Colors.white),
          ),
        ),
        const SizedBox(height: 12),
        const Text('Shortcuts',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _TabBarPicture extends StatelessWidget {
  const _TabBarPicture();

  @override
  Widget build(BuildContext context) {
    Widget tab(IconData icon, String label, {bool on = false}) {
      final colour = on ? walkDeepBlue : Colors.black38;
      final content = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: colour),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(fontSize: 11, color: colour)),
          ],
        ),
      );
      return on ? Glow(child: content) : content;
    }

    return MockScreen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Glow(
              radius: 20,
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                    color: Colors.white, shape: BoxShape.circle),
                child: const Icon(Icons.add, color: walkDeepBlue),
              ),
            ),
          ),
          const SizedBox(height: 70),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                tab(Icons.layers_outlined, 'Shortcuts'),
                tab(Icons.schedule, 'Automation', on: true),
                tab(Icons.grid_view_rounded, 'Gallery'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TriggerListPicture extends StatelessWidget {
  const _TriggerListPicture();

  @override
  Widget build(BuildContext context) {
    return const MockScreen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MockRow('Time of Day', icon: Icons.access_time, iconColor: Colors.black38),
          SizedBox(height: 8),
          MockRow('Email', icon: Icons.mail_outline, iconColor: Colors.black38),
          SizedBox(height: 8),
          Glow(
            radius: 12,
            child: MockRow('Message',
                icon: Icons.chat_bubble, iconColor: Color(0xff34C759)),
          ),
          SizedBox(height: 8),
          MockRow('Wi-Fi', icon: Icons.wifi, iconColor: Colors.black38),
        ],
      ),
    );
  }
}

class _ContainsPicture extends StatelessWidget {
  const _ContainsPicture();

  @override
  Widget build(BuildContext context) {
    return const MockScreen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MockRow('Sender', trailing: Text('Any',
              style: TextStyle(color: Colors.black38))),
          SizedBox(height: 8),
          Glow(
            radius: 12,
            child: MockRow(
              'Message Contains',
              trailing: TypingText(text: 'Acct'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RunImmediatelyPicture extends StatelessWidget {
  const _RunImmediatelyPicture();

  @override
  Widget build(BuildContext context) {
    return const MockScreen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MockRow('Run After Confirmation',
              trailing: Icon(Icons.circle_outlined, color: Colors.black26)),
          SizedBox(height: 8),
          Glow(
            radius: 12,
            child: MockRow('Run Immediately',
                trailing: Icon(Icons.check_circle, color: walkDeepBlue)),
          ),
        ],
      ),
    );
  }
}

class _SearchPicture extends StatelessWidget {
  const _SearchPicture();

  @override
  Widget build(BuildContext context) {
    return MockScreen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xffE4E4EA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(Icons.search, size: 18, color: Colors.black45),
                SizedBox(width: 8),
                Text('Add Bank Alert', style: TextStyle(fontSize: 15)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Glow(
            radius: 12,
            child: MockRow(
              'Add Bank Alert',
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xff0D47A1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text('BankAl',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        fontStyle: FontStyle.italic)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionPicture extends StatelessWidget {
  const _ActionPicture();

  @override
  Widget build(BuildContext context) {
    Widget chip(String label) => Glow(
          radius: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xffE8F2FB),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(label,
                style: const TextStyle(
                    fontSize: 13,
                    color: walkDeepBlue,
                    fontWeight: FontWeight.w600)),
          ),
        );

    return MockScreen(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(
              children: [
                Icon(Icons.account_balance, size: 18, color: Color(0xff0D47A1)),
                SizedBox(width: 8),
                Text('Add Bank Alert',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ],
            ),
            const Divider(height: 22),
            Row(
              children: [
                const Expanded(child: Text('Message')),
                chip('Shortcut Input'),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(child: Text('Sender')),
                chip('Sender'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
