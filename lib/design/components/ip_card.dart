import 'package:flutter/material.dart';

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/design/components/screenshot_mask.dart';
import 'package:bulbvpn/design/tokens.dart';

/// Card showing the exit IP, location and ISP resolved via ipwho.is.
/// Handles loading and error states explicitly, and cross-fades between them.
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
    final reduce = MediaQuery.disableAnimationsOf(context);
    // Capture builds redact the real address so no screenshot or site image
    // ever ships a user's IP or location. Normal builds are unaffected.
    final shownIp = ScreenshotMask.maskIp(ip);
    final shownLocation = ScreenshotMask.maskLocation(location);
    return Container(
      key: IpCard.cardKey,
      // A short exit line (just the country code) must not shrink the card
      // into a small pill in the middle of the column.
      width: double.infinity,
      padding: const EdgeInsets.all(BulbSpacing.md),
      decoration: BoxDecoration(
        color: s.surface,
        borderRadius: BorderRadius.circular(BulbRadii.lg),
        border: Border.all(color: s.hairline),
      ),
      child: AnimatedSwitcher(
        duration: reduce ? Duration.zero : BulbMotion.normal,
        switchInCurve: BulbMotion.ease,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.centerLeft,
          clipBehavior: Clip.none,
          children: [...previous, if (current != null) current],
        ),
        child: loading
            ? Row(
                key: const ValueKey('ip-loading'),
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
                    style: AppTextStyles.body(color: s.inkSoft, size: 13),
                  ),
                ],
              )
            : error || ip.isEmpty
            ? Row(
                key: const ValueKey('ip-empty'),
                children: [
                  Icon(Icons.cloud_off_rounded, size: 18, color: s.inkFaint),
                  const SizedBox(width: BulbSpacing.sm),
                  Expanded(
                    child: Text(
                      'IP not available yet',
                      style: AppTextStyles.body(color: s.inkFaint, size: 13),
                    ),
                  ),
                ],
              )
            : Column(
                key: ValueKey('ip-$shownIp'),
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'YOUR IP',
                    style: AppTextStyles.label(
                      color: s.inkFaint,
                      size: 10,
                      tracking: 1.1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  // IPv6 addresses are 39 characters at the longest. Scale a
                  // long address down instead of wrapping it onto a second
                  // line that pushes the rest of the card around.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      shownIp,
                      maxLines: 1,
                      style: AppTextStyles.monoValue(
                        color: s.ink,
                        size: 18,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (shownLocation.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      shownLocation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.body(color: s.inkSoft, size: 12),
                    ),
                  ],
                  if (isp.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      isp,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.body(color: s.inkFaint, size: 11),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
