import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/core/trust_tier.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_composition.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';
import 'package:bulbvpn/shared/simple/connect_orb.dart';
import 'package:bulbvpn/shared/simple/pressable.dart';
import 'package:bulbvpn/shared/widgets/staggered_in.dart';
import 'package:bulbvpn/modules/titan/motion/motion_tokens.dart';
import 'package:bulbvpn/modules/titan/presentation/widgets/server_row.dart';
import 'package:bulbvpn/modules/titan/titan_phase.dart';

TitanPhase _titanPhase(AirPhase phase) => switch (phase) {
  AirPhase.idle => TitanPhase.idle,
  AirPhase.preparing => TitanPhase.preparing,
  AirPhase.connecting => TitanPhase.dialing,
  AirPhase.verifying => TitanPhase.verifying,
  AirPhase.connected => TitanPhase.connected,
  AirPhase.closing => TitanPhase.degraded,
  AirPhase.failed => TitanPhase.error,
  AirPhase.offline => TitanPhase.offline,
};

/// Surfshark grammar: one word, one orb, one location. Nothing else earns
/// its pixels on the home face. The metrics, exit and protocol rows below the
/// orb are the proof that the tunnel is carrying traffic, animated in only
/// while a session is live so the idle face stays quiet.
class SimpleConnectScreen extends StatelessWidget {
  const SimpleConnectScreen({
    super.key,
    required this.state,
    required this.onConnect,
    required this.onOpenRelays,
    this.onOpenVpnGate,
    this.banner,
  });

  final HomeViewState state;
  final VoidCallback onConnect;
  final VoidCallback onOpenRelays;
  final VoidCallback? onOpenVpnGate;
  final Widget? banner;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final live = state.live;

    final title = _titanPhase(state.phase).word;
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
                  AnimatedSwitcher(
                    duration: TitanMotion.scale(
                      context,
                      const Duration(milliseconds: 260),
                    ),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.06),
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    ),
                    child: Text(
                      title,
                      key: ValueKey(title),
                      style: AppTextStyles.display(
                        color: live ? s.connected : s.ink,
                        size: 40,
                        weight: FontWeight.w800,
                        tracking: -0.8,
                      ),
                      textAlign: TextAlign.center,
                    ),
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
                  StaggeredIn(
                    delayMs: 60,
                    child: _LocationPill(
                      label: state.relayLabel,
                      flagCode: state.flagCode,
                      onTap: onOpenRelays,
                    ),
                  ),
                  if (onOpenVpnGate != null) ...[
                    const SizedBox(height: 10),
                    ServerRow(
                      code: 'JP',
                      title: 'VPN Gate · Japan',
                      subtitle:
                          'Community relay — L2TP setup & SoftEther connect',
                      trustTier: TrustTier.bootstrap,
                      onTap: onOpenVpnGate,
                    ),
                  ],
                  const SizedBox(height: 18),
                  AnimatedSwitcher(
                    duration: TitanMotion.scale(
                      context,
                      const Duration(milliseconds: 320),
                    ),
                    child: live
                        ? _LiveDetails(state: state)
                        : const SizedBox.shrink(key: ValueKey('idle')),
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
                    Icon(Icons.timer_rounded, size: 15, color: s.inkFaint),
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

class _LiveDetails extends StatelessWidget {
  const _LiveDetails({required this.state});

  final HomeViewState state;

  @override
  Widget build(BuildContext context) {
    final notPrivate = state.trustTier == null || !state.trustTier!.isPrivate;
    return Padding(
      key: const ValueKey('live'),
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          _MetricsRow(
            ping: state.pingLabel,
            down: state.downLabel,
            up: state.upLabel,
          ),
          const SizedBox(height: 12),
          _ProtocolRow(protocol: state.protocolLabel, notPrivate: notPrivate),
          const SizedBox(height: 12),
          _ExitRow(
            ip: state.exitIp,
            location: state.exitLocation,
            proven: state.proven,
          ),
        ],
      ),
    );
  }
}

class _MetricsRow extends StatelessWidget {
  const _MetricsRow({
    required this.ping,
    required this.down,
    required this.up,
  });

  final String ping;
  final String down;
  final String up;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: s.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _MetricCell(label: 'PING', value: ping, unit: 'ms', color: s.ink),
          _divider(s),
          _MetricCell(
            label: 'DOWN',
            value: down,
            unit: 'KB/s',
            color: s.connected,
          ),
          _divider(s),
          _MetricCell(label: 'UP', value: up, unit: 'KB/s', color: s.accent),
        ],
      ),
    );
  }

  Widget _divider(SimpleColors s) => Container(
        width: 1,
        height: 36,
        color: s.hairline,
        margin: const EdgeInsets.symmetric(horizontal: 4),
      );
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  final String label;
  final String value;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppTextStyles.label(color: s.inkFaint, size: 10),
          ),
          const SizedBox(height: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              value,
              key: ValueKey(value),
              style: AppTextStyles.display(
                color: color,
                size: 22,
                weight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            unit,
            style: AppTextStyles.body(color: s.inkFaint, size: 11),
          ),
        ],
      ),
    );
  }
}

class _ProtocolRow extends StatelessWidget {
  const _ProtocolRow({required this.protocol, required this.notPrivate});

  final String protocol;
  final bool notPrivate;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Row(
      children: [
        Text(
          protocol,
          style: AppTextStyles.body(
            color: s.ink,
            size: 14,
            weight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        if (notPrivate)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: s.error.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'NOT PRIVATE',
              style: AppTextStyles.label(color: s.error, size: 10),
            ),
          ),
      ],
    );
  }
}

class _ExitRow extends StatelessWidget {
  const _ExitRow({
    required this.ip,
    required this.location,
    required this.proven,
  });

  final String ip;
  final String location;
  final bool proven;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: s.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ip.isEmpty ? '—' : ip,
                  style: AppTextStyles.monoValue(color: s.ink, size: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  location.isEmpty
                      ? (proven ? 'Exit verified' : 'checking exit…')
                      : location,
                  style: AppTextStyles.body(color: s.inkSoft, size: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.copy_rounded, size: 18, color: s.inkSoft),
            onPressed: ip.isEmpty
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    Clipboard.setData(ClipboardData(text: ip));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Address copied')),
                    );
                  },
            tooltip: 'Copy IP',
          ),
          Icon(Icons.refresh_rounded, size: 18, color: s.inkFaint),
        ],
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
          Icon(Icons.shield_rounded, size: 20, color: s.inkFaint),
        ],
      ),
    );
  }
}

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
      child: Pressable(
        onTap: onTap,
        haptic: PressHaptic.selection,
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
