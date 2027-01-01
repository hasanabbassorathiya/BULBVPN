import 'package:material_ui/material_ui.dart';

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/core/trust_tier.dart';
import 'package:bulbvpn/modules/titan/presentation/widgets/trust_badge.dart';

/// One row in the source-aware server list.
///
/// Shows the country code, title, subtitle, trust badge and an optional
/// measured ping. Fastest-first ordering is the caller's responsibility.
class ServerRow extends StatelessWidget {
  const ServerRow({
    super.key,
    required this.code,
    required this.title,
    required this.subtitle,
    required this.trustTier,
    this.pingLabel,
    this.selected = false,
    this.onTap,
  });

  final String code;
  final String title;
  final String subtitle;
  final TrustTier trustTier;
  final String? pingLabel;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Semantics(
      button: onTap != null,
      label: '$title, $subtitle',
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? s.surfaceVariant : Colors.transparent,
            border: Border(
              left: selected
                  ? BorderSide(color: s.accent, width: 3)
                  : BorderSide.none,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: s.surfaceVariant,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  code.toUpperCase(),
                  style: AppTextStyles.label(color: s.ink, size: 12),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.body(
                        color: s.ink,
                        size: 15,
                        weight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTextStyles.body(color: s.inkSoft, size: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TrustBadge(tier: trustTier),
              if (pingLabel != null) ...[
                const SizedBox(width: 8),
                Text(
                  pingLabel!,
                  style: AppTextStyles.monoValue(color: s.inkSoft, size: 12),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
