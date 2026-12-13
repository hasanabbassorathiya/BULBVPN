import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/speed_test/application/speed_test_provider.dart';
import 'package:bulbvpn/modules/speed_test/models/speed_test_result.dart';
import 'package:bulbvpn/modules/speed_test/presentation/widgets/speed_gauge.dart';
import 'package:bulbvpn/modules/speed_test/presentation/widgets/speed_metrics_row.dart';
import 'package:flutter/material.dart';

/// The measurement surface: one dial, three readings, one key. Nothing else
/// earns a pixel while a test runs.
class SpeedTestView extends StatelessWidget {
  const SpeedTestView({
    super.key,
    required this.state,
    required this.samples,
    required this.tunnelLive,
    required this.onStart,
  });

  final SpeedTestState state;
  final List<double> samples;
  final bool tunnelLive;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final step = state.step;
    final running =
        step == SpeedTestStep.download || step == SpeedTestStep.upload;
    final waiting = step == SpeedTestStep.loading;

    final download = step == SpeedTestStep.download && state.currentSpeed > 0
        ? state.currentSpeed
        : state.result.downloadSpeed;
    final upload = step == SpeedTestStep.upload && state.currentSpeed > 0
        ? state.currentSpeed
        : state.result.uploadSpeed;
    final live = running || step == SpeedTestStep.loading
        ? state.currentSpeed
        : download;

    final gaugeState = switch (step) {
      SpeedTestStep.download ||
      SpeedTestStep.upload ||
      SpeedTestStep.loading => GaugeState.running,
      SpeedTestStep.ready =>
        state.errorMessage != null || state.hadError
            ? GaugeState.error
            : state.testCompleted
            ? GaugeState.done
            : GaugeState.idle,
    };

    final caption = switch (step) {
      SpeedTestStep.loading => 'Finding a nearby server',
      SpeedTestStep.download => 'Download',
      SpeedTestStep.upload => 'Upload',
      SpeedTestStep.ready => state.testCompleted
          ? (tunnelLive ? 'Through the tunnel' : 'Direct, tunnel off')
          : (tunnelLive ? 'Through the tunnel' : 'Direct, tunnel off'),
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: SpeedGauge(
              value: live,
              state: gaugeState,
              onStart: running || waiting ? null : onStart,
              caption: caption,
              centreLabel: running || waiting
                  ? '…'
                  : state.testCompleted
                  ? 'AGAIN'
                  : 'GO',
              busy: waiting,
            ),
          ),
          const SizedBox(height: 6),
          SpeedMetricsRow(
            download: download,
            upload: upload,
            ping: state.result.ping,
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: s.surface.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: s.hairline),
            ),
            child: Row(
              children: [
                Icon(
                  tunnelLive
                      ? Icons.shield_rounded
                      : Icons.shield_outlined,
                  size: 16,
                  color: tunnelLive ? s.connected : s.inkFaint,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tunnelLive
                        ? 'This reading crosses the VPN tunnel. It shows the '
                              'speed your apps get.'
                        : 'The tunnel is off. This reading shows the raw '
                              'network speed.',
                    style: AppTextStyles.body(
                      color: s.inkSoft,
                      size: 11.5,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (waiting) ...[
            const SizedBox(height: 10),
            Text(
              'Waiting for a usable network before measuring.',
              textAlign: TextAlign.center,
              style: AppTextStyles.body(color: s.inkFaint, size: 11),
            ),
          ],
        ],
      ),
    );
  }
}
