import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/speed_test/models/speed_test_result.dart';
import 'package:material_ui/material_ui.dart';

/// Two lines at the top of the speed face: what this screen does, and whether
/// the reading travels through the tunnel.
class SpeedTestHeader extends StatelessWidget {
  final SpeedTestStep step;
  final bool hasResult;

  const SpeedTestHeader({
    super.key,
    required this.step,
    this.hasResult = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final testing = step != SpeedTestStep.ready;
    final subtitle = testing
        ? 'Measuring. Keep the app open.'
        : hasResult
        ? 'Last reading on this network.'
        : 'Measure ping, download and upload.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(
              'Speed test',
              style: AppTextStyles.display(
                color: s.ink,
                size: 26,
                weight: FontWeight.w800,
                tracking: -0.5,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: s.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: s.hairline),
              ),
              child: Text(
                testing ? 'LIVE' : 'OOKLA-STYLE',
                style: AppTextStyles.label(
                  color: testing ? s.connected : s.inkFaint,
                  size: 8.5,
                  tracking: 0.9,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: AppTextStyles.body(color: s.inkSoft, size: 13),
        ),
      ],
    );
  }
}
