import 'package:material_ui/material_ui.dart';

import 'motion_scope.dart';

/// Motion scales for the TITAN UI.
///
/// Keep every transition inside these values. Motion explains a state change;
/// it never decorates an idle screen. When the OS asks for reduced motion,
/// [scale] returns a zero duration and callers fall back to a cross-fade.
class TitanMotion {
  const TitanMotion._();

  static const Duration fast = Duration(milliseconds: 120);
  static const Duration base = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 420);
  static const Duration stagger = Duration(milliseconds: 40);

  static const Curve curveStandard = Curves.easeOutCubic;
  static const Curve curveEmphasized = Curves.easeOutBack;

  static Duration scale(BuildContext context, Duration duration) {
    return MotionScope.reducedOf(context) ? Duration.zero : duration;
  }

  static bool reduced(BuildContext context) {
    return MotionScope.reducedOf(context);
  }
}
