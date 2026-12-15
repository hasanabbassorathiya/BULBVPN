import 'package:flutter/material.dart';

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
  });

  final String label;
  final String flagCode;
  final bool live;
  final VoidCallback onTap;

  static const Key selectorKey = Key('server-selector');

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Semantics(
      button: true,
      label: 'Location: $label. Tap to change.',
      child: InkWell(
        key: ServerSelector.selectorKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(BulbRadii.lg),
        child: Container(
          padding: const EdgeInsets.all(BulbSpacing.md),
          decoration: BoxDecoration(
            color: s.surface,
            borderRadius: BorderRadius.circular(BulbRadii.lg),
            border: Border.all(color: s.hairline),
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
                    Text(
                      live ? 'YOUR LOCATION' : 'FASTEST LOCATION',
                      style: TextStyle(
                        color: s.inkFaint,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: s.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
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
