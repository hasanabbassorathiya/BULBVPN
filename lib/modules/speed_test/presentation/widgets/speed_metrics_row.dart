import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/core/utils/format_number.dart';
import 'package:flutter/material.dart';

/// Three reading cards in the layout the big speed apps use: a tinted icon
/// disc, a quiet label, then the figure and its unit. Dashes until measured.
class SpeedMetricsRow extends StatelessWidget {
  const SpeedMetricsRow({
    super.key,
    required this.download,
    required this.upload,
    required this.ping,
  });

  final double download;
  final double upload;
  final int ping;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _MetricCard(
            icon: Icons.keyboard_arrow_down_rounded,
            label: 'DOWNLOAD',
            value: download > 0 ? doubleFormatNumber(download) : '—',
            unit: 'Mbps',
            tint: const Color(0xFF14D6C8),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MetricCard(
            icon: Icons.keyboard_arrow_up_rounded,
            label: 'UPLOAD',
            value: upload > 0 ? doubleFormatNumber(upload) : '—',
            unit: 'Mbps',
            tint: const Color(0xFF7C8CFF),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _MetricCard(
            icon: Icons.show_chart_rounded,
            label: 'PING',
            value: ping > 0 ? '$ping' : '—',
            unit: 'ms',
            tint: const Color(0xFF22E3A4),
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.tint,
  });

  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final dashed = value == '—';
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      decoration: BoxDecoration(
        color: s.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: s.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tint.withValues(alpha: 0.16),
            ),
            child: Icon(icon, size: 16, color: tint),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
            style: AppTextStyles.label(color: s.inkFaint, size: 8.5),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: AppTextStyles.metric(
                color: dashed ? s.inkFaint : s.ink,
                size: 20,
              ),
            ),
          ),
          Text(
            unit,
            maxLines: 1,
            style: AppTextStyles.body(color: s.inkFaint, size: 10.5),
          ),
        ],
      ),
    );
  }
}
