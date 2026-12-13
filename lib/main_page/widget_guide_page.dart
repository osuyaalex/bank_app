import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/spend_repository.dart';
import '../data/widget_bridge.dart';
import 'widget/step_walkthrough.dart';

/// Suggesting the home-screen widget, once, at a moment it is welcome.
///
/// On Android the app can ask the launcher to place it: the system shows its
/// own "Add to home screen?" dialog and one tap does it. iOS lets no app place
/// a widget -- only the user can, from the home screen -- so there the most
/// the app can do is ask at the right time and show how.
/// "The right time" is after two payments have been tracked: someone who has
/// seen the app do its job once already, rather than someone still finding
/// their feet. Asked once; after that it lives in the menu.
class WidgetPrompt {
  WidgetPrompt._();

  static const _askedKey = 'widgetPromptAsked';
  static const trackedBeforeAsking = 2;
  static bool _checking = false;

  static Future<void> maybeShow(BuildContext context) async {
    if (!(Platform.isIOS || Platform.isAndroid) || _checking) return;
    _checking = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_askedKey) ?? false) return;
      // Someone who added it on their own is never asked.
      if (await WidgetBridge.isInstalled()) {
        await prefs.setBool(_askedKey, true);
        return;
      }
      final repo = SpendRepository();
      if (await repo.trackedCount() < trackedBeforeAsking) return;

      final figures = await repo.monthFigures();
      final currency = await repo.currencySymbol();
      await prefs.setBool(_askedKey, true);
      if (!context.mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.white,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => _PromptSheet(
          spent: figures.spent,
          budget: figures.budget,
          currency: currency,
        ),
      );
    } catch (e) {
      // A suggestion that fails to appear costs nothing.
      // ignore: avoid_print
      print('Widget prompt skipped: $e');
    } finally {
      _checking = false;
    }
  }
}

/// Puts the widget on the home screen the best way the phone allows: the
/// system's one-tap dialog on Android, the step-by-step guide otherwise
/// (iPhone, and Android launchers that cannot pin).
Future<void> addWidget(BuildContext context) async {
  if (await WidgetBridge.requestPin()) return;
  if (!context.mounted) return;
  await Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const WidgetGuidePage()));
}

class _PromptSheet extends StatelessWidget {
  const _PromptSheet({
    required this.spent,
    required this.budget,
    required this.currency,
  });

  final double spent;
  final double budget;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _WidgetPreview(spent: spent, budget: budget, currency: currency),
            const SizedBox(height: 24),
            const Text(
              'Your month, one glance away',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'Add BankAl to your home screen?',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: Colors.black54),
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: walkBlue,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: () {
                // The sheet's own context dies with the pop; use the page's.
                final page = Navigator.of(context).context;
                Navigator.of(context).pop();
                addWidget(page);
              },
              child: Text(
                Platform.isAndroid ? 'Add to home screen' : 'Show me how',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Not now'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The user's own widget, drawn with their real figures -- what they would
/// be adding, rather than a description of it.
class _WidgetPreview extends StatelessWidget {
  const _WidgetPreview({
    required this.spent,
    required this.budget,
    required this.currency,
    this.size = 150,
  });

  final double spent;
  final double budget;
  final String currency;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fraction = budget > 0 ? (spent / budget).clamp(0.0, 1.0) : 0.0;
    final over = budget > 0 && spent > budget;
    final money = NumberFormat.decimalPattern();
    String fmt(double v) => '$currency${money.format(v.abs().round())}';

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.1),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            DateFormat.MMMM().format(DateTime.now()).toUpperCase(),
            style: TextStyle(
              fontSize: size * 0.07,
              fontWeight: FontWeight.w600,
              color: Colors.black45,
            ),
          ),
          Expanded(
            child: Center(
              child: SizedBox.square(
                dimension: size * 0.36,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: fraction,
                      strokeWidth: size * 0.055,
                      strokeCap: StrokeCap.round,
                      backgroundColor: walkBlue.withValues(alpha: 0.18),
                      color: over ? const Color(0xffDB4D45) : walkBlue,
                    ),
                    Text(
                      '${(fraction * 100).round()}%',
                      style: TextStyle(
                        fontSize: size * 0.085,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Text(
            fmt(spent),
            style: TextStyle(
              fontSize: size * 0.11,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            budget <= 0
                ? 'No budget set'
                : over
                ? '${fmt(budget - spent)} over'
                : '${fmt(budget - spent)} left',
            style: TextStyle(fontSize: size * 0.075, color: Colors.black45),
          ),
        ],
      ),
    );
  }
}

/// How to put the widget on the home screen, one step at a time.
class WidgetGuidePage extends StatelessWidget {
  const WidgetGuidePage({super.key});

  @override
  Widget build(BuildContext context) {
    if (Platform.isAndroid) {
      // Only reached on launchers that cannot place the widget themselves.
      return const StepWalkthrough(
        doneTitle: 'That\'s it',
        doneText: 'Your month is now one glance away.',
        steps: [
          WalkStep(
            'Press and hold your home screen',
            'On an empty spot, until a menu appears.',
            _HoldPicture(),
          ),
          WalkStep('Tap Widgets', null, _EditPicture(android: true)),
          WalkStep(
            'Find BankAl, then hold and drag it',
            'Let go where you want it.',
            _AddPicture(android: true),
          ),
        ],
      );
    }
    return const StepWalkthrough(
      doneTitle: 'That\'s it',
      doneText: 'Your month is now one glance away.',
      steps: [
        WalkStep(
          'Press and hold your home screen',
          'On an empty spot, until the apps jiggle.',
          _HoldPicture(),
        ),
        WalkStep('Tap Edit, then Add Widget', null, _EditPicture()),
        WalkStep(
          'Find BankAl and tap Add Widget',
          'Pick the size you like first.',
          _AddPicture(),
        ),
      ],
    );
  }
}

class _HoldPicture extends StatelessWidget {
  const _HoldPicture();

  @override
  Widget build(BuildContext context) {
    Widget app(Color c) => Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(11),
      ),
    );
    const greys = [Color(0xffD7DCE3), Color(0xffC9D3DF), Color(0xffDCD6E6)];
    return MockScreen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var r = 0; r < 2; r++) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [for (var c = 0; c < 4; c++) app(greys[(r + c) % 3])],
            ),
            const SizedBox(height: 16),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              app(greys[0]),
              app(greys[1]),
              // The empty spot to press.
              const Glow(
                radius: 22,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(Icons.touch_app_rounded, color: walkDeepBlue),
                ),
              ),
              const SizedBox(width: 44),
            ],
          ),
        ],
      ),
    );
  }
}

class _EditPicture extends StatelessWidget {
  const _EditPicture({this.android = false});

  /// Android's long-press menu instead of the iPhone's Edit button.
  final bool android;

  @override
  Widget build(BuildContext context) {
    Widget item(String label, IconData icon, {bool lit = false}) {
      final row = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: lit ? null : const TextStyle(color: Colors.black38),
              ),
            ),
            Icon(icon, size: 18, color: lit ? null : Colors.black26),
          ],
        ),
      );
      return lit ? Glow(radius: 10, child: row) : row;
    }

    final menu = Container(
      width: 190,
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: android
            ? [
                item('Wallpaper & style', Icons.palette_outlined),
                item('Widgets', Icons.widgets_outlined, lit: true),
                item('Home settings', Icons.settings_outlined),
              ]
            : [
                item('Add Widget', Icons.add_box_outlined, lit: true),
                item('Customize', Icons.brush_outlined),
              ],
      ),
    );

    return MockScreen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!android) ...[
            Glow(
              radius: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  'Edit',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          menu,
        ],
      ),
    );
  }
}

class _AddPicture extends StatelessWidget {
  const _AddPicture({this.android = false});

  /// On Android the widget itself is held and dragged; there is no button.
  final bool android;

  @override
  Widget build(BuildContext context) {
    const preview = _WidgetPreview(
      spent: 84500,
      budget: 120000,
      currency: '₦',
      size: 96,
    );
    return MockScreen(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xffE4E4EA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(Icons.search, size: 18, color: Colors.black45),
                SizedBox(width: 8),
                Text('BankAl', style: TextStyle(fontSize: 15)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (android)
            const Glow(
              radius: 22,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  preview,
                  Positioned(
                    right: -10,
                    bottom: -10,
                    child: Icon(
                      Icons.pan_tool_alt_rounded,
                      color: walkDeepBlue,
                      size: 30,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            preview,
            const SizedBox(height: 14),
            Glow(
              radius: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: walkBlue,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  '+ Add Widget',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
