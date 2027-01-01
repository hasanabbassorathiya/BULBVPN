import 'dart:async';

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/core/vpn_controller.dart';
import 'package:bulbvpn/modules/titan/motion/motion_scope.dart';
import 'package:bulbvpn/modules/titan/motion/motion_tokens.dart';
import 'package:bulbvpn/shared/simple/pressable.dart';
import 'package:bulbvpn/shared/simple/simple_key.dart';
import 'package:bulbvpn/shared/providers/connection_state_provider.dart';
import 'package:bulbvpn/shared/widgets/staggered_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// First-run tour after the clickwrap: what the app does, why relays differ,
/// and what the one permission actually grants.
///
/// Each frame arrives with its own short entrance (seal, title, body, key) so
/// the eye is led down the page instead of shown a finished poster. A skip key
/// is always one tap away: a tour the user cannot leave is friction, not care.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const _frames = <_OnboardingFrame>[
    _OnboardingFrame(
      title: 'A faster first tap.',
      body:
          'BULBVPN tests working relays before you tap, so your first '
          'connection lands sooner.',
      action: 'Continue',
    ),
    _OnboardingFrame(
      title: 'One relay never fits every network.',
      body:
          'Some relays work on Wi-Fi and fail on mobile data. The app '
          'remembers what worked here and starts there next time.',
      action: 'Continue',
    ),
    _OnboardingFrame(
      title: 'One permission. That is all.',
      body:
          'The VPN permission lets BULBVPN carry your traffic. It cannot see '
          'your screen, your messages, or your files.',
      action: 'Turn on VPN',
      secondary: 'Later',
    ),
  ];

  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_index == _frames.length - 1) {
      _allowVpn();
      return;
    }
    _controller.nextPage(
      duration: TitanMotion.scale(
        context,
        const Duration(milliseconds: 320),
      ),
      curve: Curves.fastOutSlowIn,
    );
  }

  /// Starts the existing connect path so the OS permission sheet is the first
  /// thing the user answers, then lands on the connect surface.
  void _allowVpn() {
    final status = ref.read(connectionStateProvider).status;
    if (status == ConnectionStatus.disconnected ||
        status == ConnectionStatus.error ||
        status == ConnectionStatus.noInternet) {
      unawaited(VpnController().handleConnectionButton());
    }
    context.go('/main');
  }

  void _skip() {
    HapticFeedback.selectionClick();
    context.go('/main');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final last = _index == _frames.length - 1;
    return Scaffold(
      backgroundColor: s.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Progress(
              fraction: (_index + 1) / _frames.length,
              color: s.connected,
              track: s.hairline,
            ),
            SizedBox(
              height: 44,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: AnimatedOpacity(
                  duration: TitanMotion.scale(
                    context,
                    TitanMotion.fast,
                  ),
                  opacity: last ? 0 : 1,
                  child: IgnorePointer(
                    ignoring: last,
                    child: Pressable(
                      onTap: _skip,
                      haptic: PressHaptic.selection,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 10,
                        ),
                        child: Text(
                          'Skip',
                          style: AppTextStyles.body(
                            color: s.inkSoft,
                            size: 14,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _frames.length,
                onPageChanged: (page) {
                  HapticFeedback.selectionClick();
                  setState(() => _index = page);
                },
                itemBuilder: (context, page) {
                  final frame = _frames[page];
                  final isLast = page == _frames.length - 1;
                  return _Frame(
                    frame: frame,
                    onPrimary: isLast ? _allowVpn : _next,
                    onSecondary: isLast ? () => context.go('/main') : null,
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Text(
                'Community relays are not private. You can import your own '
                'server later.',
                textAlign: TextAlign.center,
                style: AppTextStyles.label(
                  color: s.inkFaint,
                  size: 11,
                  tracking: 0.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingFrame {
  final String title;
  final String body;
  final String action;
  final String? secondary;

  const _OnboardingFrame({
    required this.title,
    required this.body,
    required this.action,
    this.secondary,
  });
}

class _Frame extends StatelessWidget {
  const _Frame({
    required this.frame,
    required this.onPrimary,
    this.onSecondary,
  });

  final _OnboardingFrame frame;
  final VoidCallback onPrimary;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StaggeredIn(
                    delayMs: 0,
                    offset: 10,
                    child: ExcludeSemantics(
                      child: _Seal(color: s.accent, surface: s.surface),
                    ),
                  ),
                  const SizedBox(height: 26),
                  StaggeredIn(
                    delayMs: 60,
                    child: Text(
                      frame.title,
                      style: AppTextStyles.display(
                        color: s.ink,
                        size: 30,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  StaggeredIn(
                    delayMs: 110,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Text(
                        frame.body,
                        style: AppTextStyles.body(
                          color: s.inkSoft,
                          size: 15,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  StaggeredIn(
                    delayMs: 160,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SimpleKey(
                            emphasis: true,
                            label: frame.action,
                            onTap: onPrimary,
                          ),
                          if (onSecondary != null) ...[
                            const SizedBox(height: 8),
                            SimpleKey(
                              label: frame.secondary!,
                              onTap: onSecondary,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The one mark on a tour frame: a bulb cut into a ring that breathes slowly.
/// It is the same shape the home orb uses, so the first screen already teaches
/// the object the user will press.
class _Seal extends StatefulWidget {
  const _Seal({required this.color, required this.surface});

  final Color color;
  final Color surface;

  @override
  State<_Seal> createState() => _SealState();
}

class _SealState extends State<_Seal> with SingleTickerProviderStateMixin {
  late final AnimationController _breathe = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _breathe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MotionScope.reducedOf(context);
    return AnimatedBuilder(
      animation: _breathe,
      builder: (context, _) {
        final t = reduce ? 0.0 : Curves.easeInOut.transform(_breathe.value);
        return SizedBox(
          width: 84,
          height: 84,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.color.withValues(alpha: 0.10 + 0.16 * t),
                    width: 2,
                  ),
                ),
              ),
              Transform.scale(
                scale: 0.96 + 0.04 * t,
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color,
                  ),
                  child: Icon(
                    Icons.power_settings_new_rounded,
                    size: 30,
                    // The power glyph sits on the accent disc, so it takes the
                    // accent's own ink — never a hardcoded hue.
                    color: context.simple.accentInk,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({
    required this.fraction,
    required this.color,
    required this.track,
  });

  final double fraction;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: fraction.clamp(0.0, 1.0)),
      duration: TitanMotion.scale(
        context,
        const Duration(milliseconds: 260),
      ),
      curve: Curves.easeOut,
      builder: (context, value, _) => SizedBox(
        height: 2,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: track)),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: value,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: color),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
