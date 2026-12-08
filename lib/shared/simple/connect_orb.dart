import 'package:flutter/material.dart';

import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';

/// The one action on the home face. Flat Sui-style circle: solid teal when the
/// line is down, teal with a slow breathing ring while a handshake runs, solid
/// red with a stop mark once bytes are crossing. No gradients, no glow.
class ConnectOrb extends StatefulWidget {
  const ConnectOrb({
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

  @override
  State<ConnectOrb> createState() => _ConnectOrbState();
}

class _ConnectOrbState extends State<ConnectOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    if (widget.busy) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant ConnectOrb old) {
    super.didUpdateWidget(old);
    if (widget.busy) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.onTap != null && widget.phase != AirPhase.closing;

    final Color fill = widget.live
        ? const Color(0xFFE5484D)
        : s.accent; // idle + busy share the brand teal

    final Widget glyph = widget.live
        ? const Icon(Icons.stop_rounded, size: 52, color: Color(0xFF1A0B0B))
        : widget.busy
            ? SizedBox(
                width: 44,
                height: 44,
                child: CircularProgressIndicator(
                  strokeWidth: 5,
                  strokeCap: StrokeCap.round,
                  backgroundColor: const Color(0x331A2E35),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF032B2B),
                  ),
                ),
              )
            : const Icon(Icons.power_settings_new_rounded,
                size: 56, color: Color(0xFF032B2B));

    return Semantics(
      button: true,
      enabled: enabled,
      label: switch (widget.phase) {
        AirPhase.connected => 'Disconnect',
        AirPhase.connecting ||
        AirPhase.preparing ||
        AirPhase.verifying =>
          'Cancel connection',
        AirPhase.closing => 'Disconnecting',
        _ => 'Connect',
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? widget.onTap : null,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) {
            final breathe = (widget.busy && !reduceMotion) ? _pulse.value : 0.0;
            return Container(
              width: 184,
              height: 184,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: s.accent.withValues(alpha: 0.16 + 0.14 * breathe),
                  width: 10 + 6 * breathe,
                ),
              ),
              child: Center(
                child: Container(
                  width: 148,
                  height: 148,
                  decoration:
                      BoxDecoration(shape: BoxShape.circle, color: fill),
                  child: Center(child: glyph),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
