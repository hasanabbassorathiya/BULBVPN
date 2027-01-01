import 'package:material_ui/material_ui.dart';

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/core/trust_tier.dart';

/// Text badge that states whether a relay is private.
///
/// The badge is text, not color alone, so a screen reader or a color-blind
/// user still knows the trust level. Community and bootstrap relays always
/// read "NOT PRIVATE".
class TrustBadge extends StatelessWidget {
  const TrustBadge({super.key, required this.tier});

  final TrustTier tier;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final private = tier.isPrivate;
    final color = private ? s.connected : s.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        private ? 'PRIVATE' : 'NOT PRIVATE',
        style: AppTextStyles.label(color: color, size: 10),
      ),
    );
  }
}
