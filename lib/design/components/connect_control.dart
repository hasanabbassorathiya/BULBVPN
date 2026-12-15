import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';
import 'package:bulbvpn/design/tokens.dart';

/// The one action on the home face: a large gradient disc that scales on
/// press and springs on connect success.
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
    with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: BulbMotion.fast,
    lowerBound: 0.92,
    upperBound: 1.0,
    value: 1.0,
  );

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final enabled = widget.onTap != null && widget.phase != AirPhase.closing;
    final gradient = widget.live
        ? const [Color(0xFF22E3A4), Color(0xFF0FA477)]
        : widget.busy
        ? const [Color(0xFF4CE6DB), Color(0xFF0A9A93)]
        : const [Color(0xFF14D6C8), Color(0xFF0A9C93)];

    return Semantics(
      button: true,
      enabled: enabled,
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
          animation: _press,
          builder: (context, child) => Transform.scale(
            scale: _press.value,
            child: child,
          ),
          child: Container(
            width: 176,
            height: 176,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradient,
              ),
              boxShadow: [
                BoxShadow(
                  color: gradient.first.withValues(alpha: 0.35),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Icon(
              widget.live
                  ? Icons.power_settings_new_rounded
                  : Icons.power_settings_new_rounded,
              size: 64,
              color: widget.live ? s.connectedInk : s.accentInk,
            ),
          ),
        ),
      ),
    );
  }
}
