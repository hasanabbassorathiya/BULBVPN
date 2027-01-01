import 'package:material_ui/material_ui.dart';

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/design/tokens.dart';

/// Tappable card summarising the currently selected server/location. Opens the
/// server picker sheet.
class ServerSelector extends StatelessWidget {
  const ServerSelector({
    super.key,
    required this.label,
    required this.flagCode,
    required this.live,
    required this.onTap,
    this.notPrivate = false,
  });

  final String label;
  final String flagCode;
  final bool live;
  final VoidCallback onTap;

  /// Public (community/bootstrap) relays are shown with a visible NOT PRIVATE
  /// badge; private relays (owned / your own server) never carry it.
  final bool notPrivate;

  static const Key selectorKey = Key('server-selector');

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label:
          'Location: $label${notPrivate ? ', not private' : ''}. Tap to change.',
      child: InkWell(
        key: ServerSelector.selectorKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(BulbRadii.lg),
          child: AnimatedContainer(
            duration: reduce ? Duration.zero : BulbMotion.normal,
            curve: BulbMotion.ease,
            padding: const EdgeInsets.all(BulbSpacing.md),
            decoration: BoxDecoration(
              color: s.surface,
              borderRadius: BorderRadius.circular(BulbRadii.lg),
              // Live gets a mint tint on the surface, not a border; the
              // borderless rule holds across every card on the face.
              boxShadow: live
                  ? [
                      BoxShadow(
                        color: s.connected.withValues(alpha: 0.10),
                        blurRadius: 24,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: s.surfaceVariant,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  _flag(flagCode),
                  style: const TextStyle(fontSize: 20),
                ),
              ),
              const SizedBox(width: BulbSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          live ? 'YOUR LOCATION' : 'FASTEST LOCATION',
                          style: AppTextStyles.label(
                            color: s.inkFaint,
                            size: 10,
                            tracking: 1.1,
                          ),
                        ),
                        if (notPrivate) ...[
                          const SizedBox(width: BulbSpacing.xs),
                          _NotPrivateBadge(s: s),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    AnimatedSwitcher(
                      duration: reduce ? Duration.zero : BulbMotion.normal,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.centerLeft,
                        clipBehavior: Clip.none,
                        children: [...previous, if (current != null) current],
                      ),
                      child: Text(
                        label,
                        key: ValueKey(label),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.title(
                          color: s.ink,
                          size: 15,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.unfold_more_rounded, size: 20, color: s.inkFaint),
            ],
          ),
        ),
      ),
    );
  }

  static String _flag(String code) {
    if (code.length != 2) return '';
    final base = 0x1F1E6;
    final a = code.toUpperCase().codeUnitAt(0) - 65;
    final b = code.toUpperCase().codeUnitAt(1) - 65;
    if (a < 0 || a > 25 || b < 0 || b > 25) return '';
    return String.fromCharCodes([base + a, base + b]);
  }
}

class _NotPrivateBadge extends StatelessWidget {
  const _NotPrivateBadge({required this.s});

  final SimpleColors s;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: s.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(BulbRadii.pill),
        border: Border.all(color: s.error.withValues(alpha: 0.25)),
      ),
      child: Text(
        'NOT PRIVATE',
        style: AppTextStyles.label(color: s.error, size: 8, tracking: 0.7),
      ),
    );
  }
}
