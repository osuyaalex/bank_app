import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/handed_in_alerts.dart';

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
class IphoneAlertsSetupPage extends StatefulWidget {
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

  @override
  State<IphoneAlertsSetupPage> createState() => _IphoneAlertsSetupPageState();
}

const _blue = Color(0xff5AA5E2);
const _deepBlue = Color(0xff2F7CC0);

class _Step {
  const _Step(this.title, this.hint, this.picture, {this.opensShortcuts = false});
  final String title;
  final String? hint;
  final Widget picture;
  final bool opensShortcuts;
}

class _IphoneAlertsSetupPageState extends State<IphoneAlertsSetupPage> {
  final _pages = PageController();
  int _index = 0;

  static final _steps = <_Step>[
    const _Step(
      'Open the Shortcuts app',
      'It\'s already on your iPhone.',
      _ShortcutsIcon(),
      opensShortcuts: true,
    ),
    const _Step(
      'Tap Automation, then +',
      null,
      _TabBarPicture(),
      opensShortcuts: true,
    ),
    const _Step(
      'Pick Message',
      null,
      _TriggerListPicture(),
    ),
    const _Step(
      'Type Acct under\n"Message Contains"',
      'Almost every Nigerian bank alert has it.',
      _ContainsPicture(),
    ),
    const _Step(
      'Choose Run Immediately',
      'So you never have to tap anything.',
      _RunImmediatelyPicture(),
    ),
    const _Step(
      'Add "Add Bank Alert"',
      'Tap New Blank Automation, then search.',
      _SearchPicture(),
    ),
    const _Step(
      'Fill in Message and Sender',
      'Tap each one and pick Shortcut Input.',
      _ActionPicture(),
    ),
  ];

  bool get _onLastStep => _index == _steps.length - 1;
  bool get _finished => _index == _steps.length;

  void _go(int to) => _pages.animateToPage(
        to,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );

  Future<void> _openShortcuts() async {
    final opened = await launchUrl(Uri.parse('shortcuts://'));
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Open Shortcuts from your home screen.')),
      );
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final step = _finished ? null : _steps[_index];
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              index: _index,
              total: _steps.length,
              finished: _finished,
              onBack: _index == 0 || _finished ? null : () => _go(_index - 1),
              onClose: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _index = i),
                children: [
                  for (final s in _steps) _StepView(step: s),
                  const _DoneView(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Column(
                children: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _blue,
                      minimumSize: const Size.fromHeight(54),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: _finished
                        ? () => Navigator.of(context).pop()
                        : () => _go(_index + 1),
                    child: Text(
                      _finished
                          ? 'Finish'
                          : _onLastStep
                              ? 'Done'
                              : 'Done, next  →',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                  ),
                  SizedBox(
                    height: 44,
                    child: step != null && step.opensShortcuts
                        ? TextButton.icon(
                            onPressed: _openShortcuts,
                            icon: const Icon(Icons.open_in_new, size: 16),
                            label: const Text('Open Shortcuts'),
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.index,
    required this.total,
    required this.finished,
    required this.onBack,
    required this.onClose,
  });

  final int index;
  final int total;
  final bool finished;
  final VoidCallback? onBack;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: onBack == null
                ? null
                : IconButton(
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                  ),
          ),
          Expanded(
            child: AnimatedOpacity(
              opacity: finished ? 0 : 1,
              duration: const Duration(milliseconds: 200),
              child: Column(
                children: [
                  Text(
                    'Step ${(index + 1).clamp(1, total)} of $total',
                    style: const TextStyle(
                        fontSize: 13,
                        color: Colors.black54,
                        fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: (index + 1) / total),
                      duration: const Duration(milliseconds: 320),
                      builder: (_, v, __) => LinearProgressIndicator(
                        value: v,
                        minHeight: 5,
                        backgroundColor: const Color(0xffEDF3F9),
                        color: _blue,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 48,
            child: IconButton(
              onPressed: onClose,
              icon: const Icon(Icons.close, size: 22),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepView extends StatelessWidget {
  const _StepView({required this.step});
  final _Step step;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          const Spacer(),
          SizedBox(height: 260, child: Center(child: step.picture)),
          const SizedBox(height: 36),
          Text(
            step.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 24, fontWeight: FontWeight.w700, height: 1.25),
          ),
          if (step.hint != null) ...[
            const SizedBox(height: 10),
            Text(
              step.hint!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, color: Colors.black54),
            ),
          ],
          const Spacer(flex: 2),
        ],
      ),
    );
  }
}

class _DoneView extends StatelessWidget {
  const _DoneView();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          const Spacer(),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Container(
              width: 120,
              height: 120,
              decoration: const BoxDecoration(
                color: Color(0xffE3F6EA),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_rounded,
                  size: 72, color: Color(0xff2E9E5B)),
            ),
          ),
          const SizedBox(height: 36),
          const Text(
            'You\'re all set',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          const Text(
            'Your next bank alert lands in BankAl by itself.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: Colors.black54),
          ),
          const Spacer(flex: 2),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Pictures: small drawings of the Shortcuts screens, with the thing to tap
// glowing. Drawn rather than screenshotted, so they stay sharp and can be
// simplified down to the one element that matters on each step.
// ---------------------------------------------------------------------------

/// A soft repeating glow around whatever the user should tap.
class _Glow extends StatefulWidget {
  const _Glow({required this.child, this.radius = 14});
  final Widget child;
  final double radius;

  @override
  State<_Glow> createState() => _GlowState();
}

class _GlowState extends State<_Glow> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          border: Border.all(color: _blue, width: 2),
          boxShadow: [
            BoxShadow(
              color: _blue.withValues(alpha: 0.15 + 0.3 * _c.value),
              blurRadius: 6 + 14 * _c.value,
              spreadRadius: 1 + 3 * _c.value,
            ),
          ],
        ),
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// The grey phone-screen card every picture sits on.
class _Screen extends StatelessWidget {
  const _Screen({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 270,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xffF2F2F7),
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 8)),
        ],
      ),
      child: child,
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, {this.icon, this.iconColor, this.trailing});
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: iconColor ?? _deepBlue),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(label,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _ShortcutsIcon extends StatelessWidget {
  const _ShortcutsIcon();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Glow(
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
      final colour = on ? _deepBlue : Colors.black38;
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
      return on ? _Glow(child: content) : content;
    }

    return _Screen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: _Glow(
              radius: 20,
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                    color: Colors.white, shape: BoxShape.circle),
                child: const Icon(Icons.add, color: _deepBlue),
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
    return const _Screen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Row('Time of Day', icon: Icons.access_time, iconColor: Colors.black38),
          SizedBox(height: 8),
          _Row('Email', icon: Icons.mail_outline, iconColor: Colors.black38),
          SizedBox(height: 8),
          _Glow(
            radius: 12,
            child: _Row('Message',
                icon: Icons.chat_bubble, iconColor: Color(0xff34C759)),
          ),
          SizedBox(height: 8),
          _Row('Wi-Fi', icon: Icons.wifi, iconColor: Colors.black38),
        ],
      ),
    );
  }
}

class _ContainsPicture extends StatelessWidget {
  const _ContainsPicture();

  @override
  Widget build(BuildContext context) {
    return const _Screen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Row('Sender', trailing: Text('Any',
              style: TextStyle(color: Colors.black38))),
          SizedBox(height: 8),
          _Glow(
            radius: 12,
            child: _Row(
              'Message Contains',
              trailing: _Typing(text: 'Acct'),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Acct" typing itself out, over and over.
class _Typing extends StatefulWidget {
  const _Typing({required this.text});
  final String text;

  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final shown = (_c.value * 1.6 * widget.text.length)
            .floor()
            .clamp(0, widget.text.length);
        return Text(
          '${widget.text.substring(0, shown)}|',
          style: const TextStyle(
              fontSize: 15, fontWeight: FontWeight.w600, color: _deepBlue),
        );
      },
    );
  }
}

class _RunImmediatelyPicture extends StatelessWidget {
  const _RunImmediatelyPicture();

  @override
  Widget build(BuildContext context) {
    return const _Screen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Row('Run After Confirmation',
              trailing: Icon(Icons.circle_outlined, color: Colors.black26)),
          SizedBox(height: 8),
          _Glow(
            radius: 12,
            child: _Row('Run Immediately',
                trailing: Icon(Icons.check_circle, color: _deepBlue)),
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
    return _Screen(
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
          _Glow(
            radius: 12,
            child: _Row(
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
    Widget chip(String label) => _Glow(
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
                    color: _deepBlue,
                    fontWeight: FontWeight.w600)),
          ),
        );

    return _Screen(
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
