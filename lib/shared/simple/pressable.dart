import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:bulbvpn/modules/titan/motion/motion_scope.dart';

/// How strong the tap acknowledgement is.
///
/// A light tap is a navigation or a toggle; a medium one confirms that
/// something happened to the tunnel. Nothing fires on a disabled target.
enum PressHaptic { none, light, medium, selection }

/// A tap target that reacts under the finger.
///
/// The row or key shrinks a little while it is held and settles back on
/// release, so the tap is acknowledged before the screen changes. The
/// acknowledgement is haptic as well as visual, and both disappear when the
/// OS asks for reduced motion.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.haptic = PressHaptic.light,
    this.pressedScale = 0.97,
    this.duration = const Duration(milliseconds: 110),
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final PressHaptic haptic;
  final double pressedScale;
  final Duration duration;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  bool get _enabled => widget.onTap != null || widget.onLongPress != null;

  void _setDown(bool down) {
    if (!_enabled || _down == down) return;
    setState(() => _down = down);
  }

  void _fireHaptic() {
    switch (widget.haptic) {
      case PressHaptic.none:
        return;
      case PressHaptic.light:
        HapticFeedback.lightImpact();
      case PressHaptic.medium:
        HapticFeedback.mediumImpact();
      case PressHaptic.selection:
        HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MotionScope.reducedOf(context);
    return Semantics(
      button: _enabled,
      enabled: _enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setDown(true),
        onTapCancel: () => _setDown(false),
        onTapUp: (_) => _setDown(false),
        onTap: _enabled
            ? () {
                _fireHaptic();
                widget.onTap?.call();
              }
            : null,
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                _fireHaptic();
                widget.onLongPress?.call();
              },
        child: AnimatedScale(
          scale: _down && !reduce ? widget.pressedScale : 1,
          duration: reduce ? Duration.zero : widget.duration,
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}
