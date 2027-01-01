import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';
import 'package:bulbvpn/design/tokens.dart';

/// The one action on the home face: a large disc that scales on press, springs
/// when the tunnel comes up, and breathes softly while a dial is in flight.
class ConnectControl extends StatefulWidget {
  const ConnectControl({
    super.key,
    required this.phase,
    required this.live,
    required this.busy,
    this.onTap,
  });

  final AirPhase phase;
  final bool live;
  final bool busy;
  final VoidCallback? onTap;

  /// Stable key used by tests and semantics.
  static const Key controlKey = Key('connect-control');

  @override
  State<ConnectControl> createState() => _ConnectControlState();
}

class _ConnectControlState extends State<ConnectControl>
    with TickerProviderStateMixin {
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: BulbMotion.fast,
    lowerBound: 0.92,
    upperBound: 1.0,
    value: 1.0,
  );

  /// Drives the spring that lands when the tunnel comes up. Value 0 is the
  /// resting scale, 1 is the settled scale; the curve overshoots slightly.
  late final AnimationController _settle = AnimationController(
    vsync: this,
    duration: BulbMotion.slow,
    value: 1.0,
  );

  /// Drives the soft breathing ring while a dial is in flight.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: BulbMotion.normal * 3,
  );

  bool get _reduceMotion =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant ConnectControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.live != widget.live && !_reduceMotion) {
      _settle.forward(from: 0.0);
    }
    _syncPulse();
  }

  void _syncPulse() {
    if (widget.busy && !_reduceMotion) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else if (_pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _press.dispose();
    _settle.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final enabled = widget.onTap != null && widget.phase != AirPhase.closing;
    final fill = widget.live ? s.connected : s.surface;
    final ring = widget.live ? s.connected : s.accent;
    final iconColor = widget.live ? s.connectedInk : s.accent;

    return Semantics(
      button: true,
      enabled: enabled,
      toggled: widget.live,
      label: widget.live ? 'Disconnect' : 'Connect',
      child: GestureDetector(
        key: ConnectControl.controlKey,
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _press.reverse() : null,
        onTapUp: enabled ? (_) => _press.forward() : null,
        onTapCancel: enabled ? () => _press.forward() : null,
        onTap: enabled
            ? () {
                HapticFeedback.lightImpact();
                widget.onTap?.call();
              }
            : null,
        child: AnimatedBuilder(
          animation: Listenable.merge([_press, _settle, _pulse]),
          builder: (context, child) {
            final settle =
                0.9 + 0.1 * BulbMotion.spring.transform(_settle.value);
            final scale = _press.value * settle;
            final pulse = _pulse.value;
            return Transform.scale(
              scale: scale,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  if (widget.busy && pulse > 0)
                    Container(
                      width: 96 + 20 * pulse,
                      height: 96 + 20 * pulse,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: s.accent.withValues(
                            alpha: 0.30 * (1 - pulse) + 0.04,
                          ),
                          width: 2,
                        ),
                      ),
                    ),
                  child!,
                ],
              ),
            );
          },
          child: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill,
              border: Border.all(color: ring, width: 2),
              // A soft accent glow gives the one action real presence on the
              // dark ground; it intensifies when the tunnel is live.
              boxShadow: [
                BoxShadow(
                  color: ring.withValues(
                    alpha: widget.live ? 0.42 : 0.26,
                  ),
                  blurRadius: widget.live ? 44 : 32,
                  spreadRadius: widget.live ? 4 : 0,
                ),
              ],
            ),
            alignment: Alignment.center,
            child: AnimatedSwitcher(
              duration: BulbMotion.normal,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: ScaleTransition(scale: animation, child: child),
              ),
              child: Icon(
                Icons.power_settings_new_rounded,
                key: ValueKey(widget.live),
                size: 34,
                color: iconColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
