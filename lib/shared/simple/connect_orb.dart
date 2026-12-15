import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/titan/motion/motion_scope.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';

/// The one action on the home face.
///
/// A single glossy disc on the navy ground: a soft halo, a teal-to-green body
/// with a light sheen, and one glyph. Idle is teal with a power mark, live is
/// mint with a stop mark, and a handshake breathes the halo while a ring turns.
/// No tick dial, no cream ring — the shape reads in one glance, the way the
/// large consumer VPNs read.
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
    with TickerProviderStateMixin {
  late final AnimationController _breathe = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    lowerBound: 0.92,
    upperBound: 1.0,
    value: 1.0,
  );
  late final AnimationController _success = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant ConnectOrb old) {
    super.didUpdateWidget(old);
    _sync();
    if (widget.phase == AirPhase.connected &&
        old.phase != AirPhase.connected) {
      _success.forward(from: 0);
    }
  }

  void _sync() {
    if (widget.busy) {
      if (!_breathe.isAnimating) _breathe.repeat(reverse: true);
      if (!_spin.isAnimating) _spin.repeat();
    } else {
      _breathe.stop();
      _breathe.value = 0;
      _spin.stop();
      _spin.value = 0;
    }
  }

  @override
  void dispose() {
    _breathe.dispose();
    _spin.dispose();
    _press.dispose();
    _success.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final reduceMotion = MotionScope.reducedOf(context);
    final enabled = widget.onTap != null && widget.phase != AirPhase.closing;

    final body = widget.live
        ? <Color>[
            const Color(0xFF63F2C4),
            const Color(0xFF1FD69C),
            const Color(0xFF0FA477),
          ]
        : widget.busy
        ? <Color>[
            const Color(0xFF4CE6DB),
            const Color(0xFF14C9BF),
            const Color(0xFF0A9A93),
          ]
        : <Color>[
            const Color(0xFF3FE7DC),
            const Color(0xFF14D6C8),
            const Color(0xFF0A9C93),
          ];

    final halo = widget.live
        ? const Color(0xFF22E3A4)
        : const Color(0xFF14D6C8);

    final Widget glyph = widget.live
        ? Icon(
            Icons.power_settings_new_rounded,
            size: 66,
            color: s.connectedInk,
            semanticLabel: 'Stop',
          )
        : widget.busy
        ? SizedBox(
            width: 46,
            height: 46,
            child: CircularProgressIndicator(
              strokeWidth: 3.4,
              strokeCap: StrokeCap.round,
              valueColor: AlwaysStoppedAnimation<Color>(
                s.accentInk.withValues(alpha: 0.85),
              ),
            ),
          )
        : Icon(
            Icons.power_settings_new_rounded,
            size: 66,
            color: s.accentInk,
            semanticLabel: 'Connect',
          );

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
          animation: Listenable.merge([_breathe, _spin, _press, _success]),
          builder: (context, child) {
            final pulse = widget.busy ? _breathe.value : 0.0;
            final successScale = 1.0 +
                Curves.elasticOut.transform(_success.value) * 0.08;
            return Transform.scale(
              scale: _press.value * successScale,
              child: SizedBox(
                width: 268,
                height: 268,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Halo: a wide radial wash that grows while a dial runs.
                  IgnorePointer(
                    child: Container(
                      width: 268 + pulse * 10,
                      height: 268 + pulse * 10,
                      decoration: BoxDecoration(
                        // A circle, not a square: the radial wash stopped short
                        // of its corners and left a square edge around the
                        // disc.
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            halo.withValues(alpha: 0.30 + 0.16 * pulse),
                            halo.withValues(alpha: 0.14 + 0.08 * pulse),
                            Colors.transparent,
                          ],
                          stops: const [0.36, 0.60, 1.0],
                        ),
                      ),
                    ),
                  ),
                  // Turning ring: the only moving line during a handshake.
                  if (widget.busy && !reduceMotion)
                    Transform.rotate(
                      angle: _spin.value * 2 * math.pi,
                      child: CustomPaint(
                        size: const Size(232, 232),
                        painter: _ArcPainter(color: halo),
                      ),
                    ),
                  Material(
                    color: Colors.transparent,
                    shape: const CircleBorder(),
                    child: Ink(
                      width: 196,
                      height: 196,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(
                          startAngle: -math.pi / 2,
                          endAngle: 1.5 * math.pi,
                          colors: [
                            body[0],
                            body[1],
                            body[2],
                            body[1],
                            body[0],
                          ],
                          stops: const [0.0, 0.25, 0.55, 0.8, 1.0],
                        ),
                        // No boxShadow here: a blur wider than the ink's own
                        // bounds is clipped to that square, which drew a soft
                        // square edge around the disc. The halo behind it
                        // carries the glow instead.
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Sheen: a soft highlight in the upper half.
                          IgnorePointer(
                            child: Container(
                              width: 196,
                              height: 196,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.white.withValues(alpha: 0.20),
                                    Colors.transparent,
                                  ],
                                  stops: const [0.0, 0.55],
                                ),
                              ),
                            ),
                          ),
                          glyph,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
          },
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: size.width / 2 - 2,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [
          color.withValues(alpha: 0.0),
          color.withValues(alpha: 0.9),
        ],
      ).createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, math.pi * 1.45, false, paint);
  }

  @override
  bool shouldRepaint(covariant _ArcPainter old) => old.color != color;
}
