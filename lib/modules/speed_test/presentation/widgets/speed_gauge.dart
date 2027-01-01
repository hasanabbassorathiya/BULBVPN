import 'dart:math' as math;

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/core/utils/format_number.dart';
import 'package:material_ui/material_ui.dart';

enum GaugeState { idle, running, done, error }

/// The speed face's instrument: a wide three-quarter dial in the shape the
/// big measurement apps use — a scale of decades, a thick arc that fills as
/// throughput rises, a needle at the reading, and the live number in the
/// middle over a round start key.
class SpeedGauge extends StatelessWidget {
  const SpeedGauge({
    super.key,
    required this.value,
    required this.state,
    required this.onStart,
    this.unit = 'Mbps',
    this.caption,
    this.centreLabel,
    this.busy = false,
  });

  /// Current reading in Mbps.
  final double value;
  final GaugeState state;
  final VoidCallback? onStart;
  final String unit;
  final String? caption;

  /// Text on the centre key, e.g. GO or STOP.
  final String? centreLabel;
  final bool busy;

  static const double _size = 292;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final color = switch (state) {
      GaugeState.idle => s.accent,
      GaugeState.running => s.accent,
      GaugeState.done => s.connected,
      GaugeState.error => s.error,
    };
    final shown = value > 0 ? doubleFormatNumber(value) : '0';
    final running = state == GaugeState.running;

    return SizedBox(
      width: _size,
      height: _size * 0.86,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: _GaugePainter(
                  fraction: _fractionOf(value),
                  color: color,
                  track: s.surfaceVariant,
                  tick: s.inkFaint.withValues(alpha: 0.55),
                  needle: state == GaugeState.idle ? s.inkFaint : color,
                  glow: color,
                  ground: s.background,
                  active: running || state == GaugeState.done,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 34),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      shown,
                      // Sans, not the mono face: Geist Mono's slashed zero
                      // read as a bar with a gap at 46 px.
                      style: AppTextStyles.display(
                        color: s.ink,
                        size: 48,
                        weight: FontWeight.w800,
                        tracking: -1.4,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      unit,
                      style: AppTextStyles.body(
                        color: s.inkSoft,
                        size: 13,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _CentreKey(
                  label: centreLabel ?? (running ? 'STOP' : 'GO'),
                  color: color,
                  busy: busy,
                  onTap: onStart,
                ),
                if (caption != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: 168,
                    child: Text(
                      caption!,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: AppTextStyles.body(
                        color: s.inkFaint,
                        size: 11.5,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The dial spans 0–1000 Mbps on a log scale so 1 Mbps is visible beside
  /// 500 Mbps. Empty at zero, full at the top of the scale.
  static double _fractionOf(double mbps) {
    const max = 1000.0;
    final clamped = mbps.clamp(0.0, max);
    return math.log(clamped + 1) / math.log(max + 1);
  }
}

class _CentreKey extends StatelessWidget {
  const _CentreKey({
    required this.label,
    required this.color,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          width: 66,
          height: 66,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.4),
                blurRadius: 22,
                spreadRadius: 1,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: busy
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    valueColor: AlwaysStoppedAnimation<Color>(s.accentInk),
                  ),
                )
              : Text(
                  label,
                  style: AppTextStyles.title(
                    color: s.accentInk,
                    size: 15,
                    weight: FontWeight.w800,
                    tracking: 0.6,
                  ),
                ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.fraction,
    required this.color,
    required this.track,
    required this.tick,
    required this.needle,
    required this.glow,
    required this.ground,
    required this.active,
  });

  final double fraction;
  final Color color;
  final Color track;
  final Color tick;
  final Color needle;
  final Color glow;
  final Color ground;
  final bool active;

  static const double _start = math.pi * 0.78;
  static const double _sweep = math.pi * 1.44;
  static const List<String> _labels = ['0', '1', '5', '10', '50', '100', '500', '1000'];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.62);
    final radius = math.min(size.width, size.height) * 0.46;
    final stroke = radius * 0.16;

    final rect = Rect.fromCircle(center: center, radius: radius);

    // Track.
    canvas.drawArc(
      rect,
      _start,
      _sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = track,
    );

    // Scale ticks around the outside of the track.
    final tickPaint = Paint()
      ..color = tick
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < _labels.length; i++) {
      final t = i / (_labels.length - 1);
      final angle = _start + _sweep * t;
      final inner = radius + stroke * 0.62;
      final outer = inner + (i.isEven ? 8 : 5);
      canvas.drawLine(
        Offset(center.dx + inner * math.cos(angle), center.dy + inner * math.sin(angle)),
        Offset(center.dx + outer * math.cos(angle), center.dy + outer * math.sin(angle)),
        tickPaint,
      );
      final painter = TextPainter(
        text: TextSpan(
          text: _labels[i],
          style: AppTextStyles.label(color: tick, size: 9, tracking: 0),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      // Clear of the stroke: at +9 the 500 label sat on the ring.
      final labelRadius = outer + 15;
      final at = Offset(
        center.dx + labelRadius * math.cos(angle) - painter.width / 2,
        center.dy + labelRadius * math.sin(angle) - painter.height / 2,
      );
      painter.paint(canvas, at);
    }

    // Filled arc.
    if (fraction > 0) {
      final arcRect = Rect.fromCircle(center: center, radius: radius);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: _start,
          endAngle: _start + _sweep,
          colors: [color.withValues(alpha: 0.55), color],
          transform: GradientRotation(_start),
        ).createShader(arcRect);
      if (active) {
        canvas.drawArc(
          arcRect,
          _start,
          _sweep * fraction,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke + 6
            ..strokeCap = StrokeCap.round
            ..color = glow.withValues(alpha: 0.18)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
        );
      }
      canvas.drawArc(arcRect, _start, _sweep * fraction, false, paint);
    }

    // Needle at the reading.
    final angle = _start + _sweep * fraction;
    final tip = Offset(
      center.dx + (radius - stroke * 0.55) * math.cos(angle),
      center.dy + (radius - stroke * 0.55) * math.sin(angle),
    );
    canvas.drawCircle(tip, 6.5, Paint()..color = color);
    canvas.drawCircle(
      tip,
      3,
      Paint()..color = ground,
    );
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) =>
      old.fraction != fraction ||
      old.color != color ||
      old.track != track ||
      old.active != active;
}
