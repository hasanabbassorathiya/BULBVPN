import 'package:material_ui/material_ui.dart';

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/shared/simple/pressable.dart';

/// The one key a face has left: a single action button.
///
/// The key is its own material, not a themed Material button, so the press
/// reads the same on every platform: the plate shrinks slightly and a light
/// haptic confirms the tap before the screen changes.
class SimpleKey extends StatelessWidget {
  const SimpleKey({
    super.key,
    required this.label,
    this.busy = false,
    this.emphasis = false,
    this.onTap,
  });

  final String label;
  final bool busy;
  final bool emphasis;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final enabled = onTap != null;
    // A disabled key must still be readable: the label sits *on* the fill, so
    // painting text and fill the same faint color made the button look empty
    // (the legal screen's Accept key had no visible label at all).
    final color = !enabled
        ? s.surfaceVariant
        : (emphasis ? s.connected : s.primary);
    final textColor = !enabled
        ? s.inkFaint
        : (emphasis ? s.connectedInk : s.accentInk);

    return Pressable(
      onTap: onTap,
      haptic: PressHaptic.light,
      pressedScale: 0.96,
      child: SizedBox(
        height: 48,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy) ...[
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(textColor),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Text(
                  label,
                  style: AppTextStyles.body(
                    color: textColor,
                    size: 15,
                    weight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
