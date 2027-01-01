import 'package:material_ui/material_ui.dart';

import 'package:bulbvpn/core/theme/simple_colors.dart';

/// The surface card that holds one face of the app.
///
/// Borderless by design: the surface tone lifts off the ground, and the one
/// radius scale (cards = 20) gives every card the same silhouette.
class SimpleCard extends StatelessWidget {
  const SimpleCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: s.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
  }
}
