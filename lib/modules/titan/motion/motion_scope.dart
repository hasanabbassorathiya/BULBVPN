import 'package:material_ui/material_ui.dart';

/// Reduced-motion switch for the TITAN UI.
///
/// Motion explains a state change; it never decorates an idle screen. Every
/// animation respects the OS setting, and [MotionScope] lets a subtree (or a
/// test) force reduced motion on or off without changing the system setting.
class MotionScope extends InheritedWidget {
  const MotionScope({
    super.key,
    required this.forceReduced,
    required super.child,
  });

  /// `true` forces reduced motion, `false` forces full motion, `null` defers
  /// to the OS (`MediaQuery.disableAnimations`).
  final bool? forceReduced;

  /// Whether motion should be reduced at [context], honouring the nearest
  /// [MotionScope] override and falling back to the OS setting.
  static bool reducedOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MotionScope>();
    if (scope?.forceReduced != null) return scope!.forceReduced!;
    return MediaQuery.disableAnimationsOf(context);
  }

  @override
  bool updateShouldNotify(MotionScope oldWidget) {
    return oldWidget.forceReduced != forceReduced;
  }
}
