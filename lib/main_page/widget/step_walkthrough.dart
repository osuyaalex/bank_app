import 'package:flutter/material.dart';

/// A one-step-per-screen walkthrough: a picture of what to tap, a short title,
/// at most one hint, a step counter, and a "Done, next" button.
///
/// For anything the user has to do outside the app -- setting up a Shortcuts
/// automation, adding a widget -- where a page of instructions goes unread.
/// The user leaves between steps; the step they were on is still here when
/// they come back.

const walkBlue = Color(0xff5AA5E2);
const walkDeepBlue = Color(0xff2F7CC0);

class WalkStep {
  const WalkStep(this.title, this.hint, this.picture, {this.link});
  final String title;
  final String? hint;
  final Widget picture;

  /// A small secondary action under the main button, such as opening another
  /// app. Kept visibly secondary so it is never mistaken for "continue".
  final ({String label, VoidCallback onTap})? link;
}

class StepWalkthrough extends StatefulWidget {
  const StepWalkthrough({
    super.key,
    required this.steps,
    required this.doneTitle,
    required this.doneText,
  });

  final List<WalkStep> steps;
  final String doneTitle;
  final String doneText;

  @override
  State<StepWalkthrough> createState() => _StepWalkthroughState();
}

class _StepWalkthroughState extends State<StepWalkthrough> {
  final _pages = PageController();
  int _index = 0;

  List<WalkStep> get _steps => widget.steps;
  bool get _onLastStep => _index == _steps.length - 1;
  bool get _finished => _index == _steps.length;

  void _go(int to) => _pages.animateToPage(
        to,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final step = _finished ? null : _steps[_index];
    final link = step?.link;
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
                  _DoneView(title: widget.doneTitle, text: widget.doneText),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Column(
                children: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: walkBlue,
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
                    child: link == null
                        ? null
                        : TextButton.icon(
                            onPressed: link.onTap,
                            icon: const Icon(Icons.open_in_new, size: 16),
                            label: Text(link.label),
                          ),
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
                        color: walkBlue,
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
  final WalkStep step;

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
  const _DoneView({required this.title, required this.text});
  final String title;
  final String text;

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
          Text(
            title,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, color: Colors.black54),
          ),
          const Spacer(flex: 2),
        ],
      ),
    );
  }
}


// Drawing helpers for the pictures each walkthrough supplies.

/// A soft repeating glow around whatever the user should tap.
class Glow extends StatefulWidget {
  const Glow({super.key, required this.child, this.radius = 14});
  final Widget child;
  final double radius;

  @override
  State<Glow> createState() => _GlowState();
}

class _GlowState extends State<Glow> with SingleTickerProviderStateMixin {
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
          border: Border.all(color: walkBlue, width: 2),
          boxShadow: [
            BoxShadow(
              color: walkBlue.withValues(alpha: 0.15 + 0.3 * _c.value),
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
class MockScreen extends StatelessWidget {
  const MockScreen({super.key, required this.child});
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

class MockRow extends StatelessWidget {
  const MockRow(this.label, {super.key, this.icon, this.iconColor, this.trailing});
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
            Icon(icon, size: 20, color: iconColor ?? walkDeepBlue),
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

/// Text typing itself out, over and over.
class TypingText extends StatefulWidget {
  const TypingText({super.key, required this.text});
  final String text;

  @override
  State<TypingText> createState() => _TypingTextState();
}

class _TypingTextState extends State<TypingText> with SingleTickerProviderStateMixin {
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
              fontSize: 15, fontWeight: FontWeight.w600, color: walkDeepBlue),
        );
      },
    );
  }
}

