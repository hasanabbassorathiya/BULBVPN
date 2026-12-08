import 'package:flutter/material.dart';

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_composition.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';
import 'package:bulbvpn/shared/simple/connect_orb.dart';

/// Surfshark grammar: one word, one orb, one location. Nothing else earns
/// its pixels on the home face.
class SimpleConnectScreen extends StatelessWidget {
  const SimpleConnectScreen({
    super.key,
    required this.state,
    required this.onConnect,
    required this.onOpenRelays,
    this.banner,
  });

  final HomeViewState state;
  final VoidCallback onConnect;
  final VoidCallback onOpenRelays;
  final Widget? banner;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final live = state.live;

    final title = switch (state.phase) {
      AirPhase.idle => 'Not Connected',
      AirPhase.preparing || AirPhase.connecting || AirPhase.verifying =>
        'Connecting',
      AirPhase.connected => 'Protected',
      AirPhase.closing => 'Disconnecting',
      AirPhase.failed => "Can't Connect",
      AirPhase.offline => "You're Offline",
    };
    final action = switch (state.phase) {
      AirPhase.connected => 'Disconnect',
      AirPhase.closing => 'Disconnecting',
      AirPhase.preparing || AirPhase.connecting || AirPhase.verifying =>
        'Cancel',
      _ => 'Quick Connect',
    };

    return Scaffold(
      backgroundColor: s.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(simple: s),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.display(
                      color: live ? s.connected : s.ink,
                      size: 40,
                      weight: FontWeight.w800,
                      tracking: -0.8,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Text(
                      state.statusDetail,
                      style: AppTextStyles.body(
                        color: !live && state.phase.isFault
                            ? s.error
                            : s.inkSoft,
                        size: 15,
                        height: 1.35,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 34),
                  ConnectOrb(
                    phase: state.phase,
                    live: live,
                    busy: state.connectStage != null,
                    onTap: state.phase != AirPhase.closing ? onConnect : null,
                  ),
                  const SizedBox(height: 26),
                  Text(
                    action,
                    style: AppTextStyles.title(
                      color: s.ink,
                      size: 17,
                      weight: FontWeight.w600,
                      tracking: 0.1,
                    ),
                  ),
                  const SizedBox(height: 26),
                  _LocationPill(
                    label: state.relayLabel,
                    flagCode: state.flagCode,
                    onTap: onOpenRelays,
                  ),
                ],
              ),
            ),
            if (live)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.timer_outlined, size: 15, color: s.inkFaint),
                    const SizedBox(width: 6),
                    Text(
                      state.clockLabel,
                      style: AppTextStyles.monoValue(
                        color: s.inkSoft,
                        size: 15,
                      ),
                    ),
                  ],
                ),
              ),
            if (banner != null) banner!,
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.simple});

  final SimpleColors simple;

  @override
  Widget build(BuildContext context) {
    final s = simple;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
      child: Row(
        children: [
          Text(
            'BULB',
            style: AppTextStyles.display(
              color: s.ink,
              size: 17,
              weight: FontWeight.w800,
              tracking: 3.2,
            ),
          ),
          Text(
            'VPN',
            style: AppTextStyles.display(
              color: s.accent,
              size: 17,
              weight: FontWeight.w800,
              tracking: 3.2,
            ),
          ),
          const Spacer(),
          Icon(Icons.shield_outlined, size: 20, color: s.inkFaint),
        ],
      ),
    );
  }
}
/// The one interactive element below the orb: where you come out.
/// Full available width, filled surface, flag + location + clear affordance.
class _LocationPill extends StatelessWidget {
  const _LocationPill({
    required this.label,
    required this.flagCode,
    required this.onTap,
  });

  final String label;
  final String flagCode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Semantics(
      button: true,
      label: 'Location: $label. Tap to change.',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 64),
          margin: const EdgeInsets.symmetric(horizontal: 28),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: s.surface,
            borderRadius: BorderRadius.circular(16),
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
                child: flagCode.length == 2
                    ? Text(
                        _flagEmoji(flagCode),
                        style: const TextStyle(fontSize: 20),
                      )
                    : Icon(
                        Icons.public_rounded,
                        size: 20,
                        color: s.inkSoft,
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: AppTextStyles.body(
                        color: s.ink,
                        size: 16,
                        weight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Tap to change location',
                      style: AppTextStyles.body(
                        color: s.inkFaint,
                        size: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: s.inkSoft,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _flagEmoji(String code) {
    final base = 0x1F1E6;
    final a = code.toUpperCase().codeUnitAt(0) - 65;
    final b = code.toUpperCase().codeUnitAt(1) - 65;
    if (a < 0 || a > 25 || b < 0 || b > 25) return '';
    return String.fromCharCodes([base + a, base + b]);
  }
}
