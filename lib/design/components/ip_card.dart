import 'package:flutter/material.dart';

import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/design/tokens.dart';

/// Card showing the exit IP, location and ISP resolved via ipwho.is.
/// Handles loading and error states explicitly.
class IpCard extends StatelessWidget {
  const IpCard({
    super.key,
    required this.ip,
    required this.location,
    required this.isp,
    this.loading = false,
    this.error = false,
  });

  final String ip;
  final String location;
  final String isp;
  final bool loading;
  final bool error;

  static const Key cardKey = Key('ip-card');

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Container(
      key: IpCard.cardKey,
      padding: const EdgeInsets.all(BulbSpacing.md),
      decoration: BoxDecoration(
        color: s.surface,
        borderRadius: BorderRadius.circular(BulbRadii.lg),
        border: Border.all(color: s.hairline),
      ),
      child: loading
          ? Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(s.accent),
                  ),
                ),
                const SizedBox(width: BulbSpacing.sm),
                Text(
                  'Checking your IP…',
                  style: TextStyle(color: s.inkSoft, fontSize: 13),
                ),
              ],
            )
          : error || ip.isEmpty
          ? Row(
              children: [
                Icon(Icons.cloud_off_rounded, size: 18, color: s.inkFaint),
                const SizedBox(width: BulbSpacing.sm),
                Expanded(
                  child: Text(
                    'IP not available yet',
                    style: TextStyle(color: s.inkFaint, fontSize: 13),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'YOUR IP',
                  style: TextStyle(
                    color: s.inkFaint,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  ip,
                  style: TextStyle(
                    color: s.ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                  ),
                ),
                if (location.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    location,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: s.inkSoft, fontSize: 12),
                  ),
                ],
                if (isp.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    isp,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: s.inkFaint, fontSize: 11),
                  ),
                ],
              ],
            ),
    );
  }
}
