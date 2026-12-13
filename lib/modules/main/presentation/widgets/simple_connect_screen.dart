import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/core/trust_tier.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_composition.dart';
import 'package:bulbvpn/modules/titan/motion/motion_tokens.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';
import 'package:bulbvpn/shared/simple/connect_orb.dart';
import 'package:bulbvpn/shared/simple/pressable.dart';

/// The home face.
///
/// Grammar borrowed from the large consumer VPNs: a navy ground with a light
/// wash at the top, the product wordmark and one account button, a single big
/// disc for the only action that matters, and below it the location card the
/// user changes most often. Live figures appear only while a session carries
/// traffic, so the idle face has nothing on it that could be stale.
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
    final busy =
        state.phase == AirPhase.preparing ||
        state.phase == AirPhase.connecting ||
        state.phase == AirPhase.verifying;

    final title = switch (state.phase) {
      AirPhase.connected => 'Connected',
      AirPhase.preparing => 'Getting ready',
      AirPhase.connecting => 'Connecting',
      AirPhase.verifying => 'Checking the tunnel',
      AirPhase.closing => 'Disconnecting',
      AirPhase.failed => 'Not connected',
      AirPhase.offline => 'You are offline',
      AirPhase.idle => 'Not connected',
    };

    final action = switch (state.phase) {
      AirPhase.connected => 'Tap to disconnect',
      AirPhase.closing => 'Please wait…',
      AirPhase.preparing ||
      AirPhase.connecting ||
      AirPhase.verifying => 'Tap to cancel',
      _ => 'Tap to connect',
    };

    return Scaffold(
      backgroundColor: s.background,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [s.backgroundTop, s.background],
            stops: const [0.0, 0.55],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(simple: s, live: live),
              Expanded(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    children: [
                      const SizedBox(height: 12),
                      _StatusPill(live: live, busy: busy, phase: state.phase),
                      const SizedBox(height: 6),
                      ConnectOrb(
                        phase: state.phase,
                        live: live,
                        busy: busy,
                        onTap: state.phase != AirPhase.closing
                            ? onConnect
                            : null,
                      ),
                      const SizedBox(height: 4),
                      AnimatedSwitcher(
                        duration: TitanMotion.scale(
                          context,
                          const Duration(milliseconds: 240),
                        ),
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.96, end: 1)
                                .animate(anim),
                            child: child,
                          ),
                        ),
                        child: Text(
                          title,
                          key: ValueKey(title),
                          style: AppTextStyles.display(
                            color: live ? s.connected : s.ink,
                            size: 34,
                            weight: FontWeight.w800,
                            tracking: -0.8,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 38),
                        child: Text(
                          state.statusDetail,
                          style: AppTextStyles.body(
                            color: state.phase.isFault && !live
                                ? s.error
                                : s.inkSoft,
                            size: 14,
                            height: 1.35,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        action,
                        style: AppTextStyles.label(
                          color: s.inkFaint,
                          size: 10.5,
                        ),
                      ),
                      if (state.phase == AirPhase.failed) ...[
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: onConnect,
                          child: Text(
                            'Try again',
                            style: AppTextStyles.body(
                              color: s.accent,
                              size: 14,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      _LocationCard(
                        label: state.relayLabel,
                        flagCode: state.flagCode,
                        live: live,
                        onTap: onOpenRelays,
                      ),
                      const SizedBox(height: 12),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: live
                            ? _LiveCard(state: state)
                            : const SizedBox(width: double.infinity),
                      ),
                      if (onOpenVpnGate != null && !live) ...[
                        const SizedBox(height: 12),
                        _GateRow(onTap: onOpenVpnGate!),
                      ],
                    ],
                  ),
                ),
              ),
              if (banner != null) banner!,
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.simple, required this.live});

  final SimpleColors simple;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final s = simple;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 16, 0),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: s.accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.bolt_rounded, size: 20, color: s.accent),
          ),
          const SizedBox(width: 10),
          Text(
            'BULB',
            style: AppTextStyles.display(
              color: s.ink,
              size: 18,
              weight: FontWeight.w800,
              tracking: 1.4,
            ),
          ),
          Text(
            'VPN',
            style: AppTextStyles.display(
              color: s.accent,
              size: 18,
              weight: FontWeight.w800,
              tracking: 1.4,
            ),
          ),
          const Spacer(),
          // One status line only. A pill here repeated the word under it.
          Icon(
            live ? Icons.shield_rounded : Icons.shield_outlined,
            size: 22,
            color: live ? s.connected : s.inkFaint,
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.live,
    required this.busy,
    required this.phase,
  });

  final bool live;
  final bool busy;
  final AirPhase phase;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final color = live ? s.connected : (busy ? s.accent : s.inkFaint);
    final text = live
        ? 'SECURE CONNECTION'
        : busy
        ? 'NEGOTIATING'
        : phase == AirPhase.offline
        ? 'NO NETWORK'
        : 'NOT PROTECTED';
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: AppTextStyles.label(color: color, size: 10, tracking: 1.2),
        ),
      ],
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({
    required this.label,
    required this.flagCode,
    required this.live,
    required this.onTap,
  });

  final String label;
  final String flagCode;
  final bool live;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Semantics(
        button: true,
        label: 'Location: $label. Tap to change.',
        child: Pressable(
          onTap: onTap,
          haptic: PressHaptic.selection,
          child: Container(
            constraints: const BoxConstraints(minHeight: 68),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: s.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: s.hairline),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: s.surfaceVariant,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: flagCode.length == 2
                      ? Text(
                          _flagEmoji(flagCode),
                          style: const TextStyle(fontSize: 22),
                        )
                      : Icon(
                          Icons.bolt_rounded,
                          size: 22,
                          color: s.accent,
                        ),
                ),
                const SizedBox(width: 12),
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
                              size: 9,
                              tracking: 1.1,
                            ),
                          ),
                          if (live) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.lock_rounded,
                              size: 10,
                              color: s.connected,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.body(
                          color: s.ink,
                          size: 15.5,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.unfold_more_rounded,
                  size: 20,
                  color: s.inkFaint,
                ),
              ],
            ),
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

class _LiveCard extends StatelessWidget {
  const _LiveCard({required this.state});

  final HomeViewState state;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final notPrivate = state.trustTier == null || !state.trustTier!.isPrivate;
    final connection = state.exitLocation.isEmpty
        ? state.protocolLabel
        : state.exitLocation;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        decoration: BoxDecoration(
          color: s.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: s.hairline),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'YOUR IP',
                        style: AppTextStyles.label(
                          color: s.inkFaint,
                          size: 9,
                          tracking: 1.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        state.exitIp.isEmpty ? '—' : state.exitIp,
                        style: AppTextStyles.monoValue(
                          color: s.ink,
                          size: 16,
                          weight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        connection,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.body(
                          color: s.inkSoft,
                          size: 12,
                        ),
                      ),
                      if (state.exitIsp.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          state.exitIsp,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.body(
                            color: s.inkFaint,
                            size: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  onPressed: state.exitIp.isEmpty
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          Clipboard.setData(ClipboardData(text: state.exitIp));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Address copied')),
                          );
                        },
                  tooltip: 'Copy IP',
                  icon: Icon(
                    Icons.content_copy_rounded,
                    size: 17,
                    color: s.inkSoft,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: s.hairline),
            const SizedBox(height: 10),
            Row(
              children: [
                _Stat(label: 'PING', value: state.pingLabel, unit: 'ms'),
                // The rate label already carries its unit ("3.2 Mbps"), so
                // no second unit line here.
                _Stat(
                  label: 'DOWN',
                  value: state.downLabel,
                  unit: '',
                  color: s.connected,
                ),
                _Stat(
                  label: 'UP',
                  value: state.upLabel,
                  unit: '',
                  color: s.accent,
                ),
                _Stat(label: 'TIME', value: state.clockLabel, unit: ''),
              ],
            ),
            if (notPrivate) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 13, color: s.error),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Community relay. Traffic is encrypted but this exit is '
                      'operated by a volunteer.',
                      style: AppTextStyles.body(color: s.inkSoft, size: 11.5),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.unit,
    this.color,
  });

  final String label;
  final String value;
  final String unit;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: AppTextStyles.label(color: s.inkFaint, size: 8.5),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: AppTextStyles.monoValue(
                color: color ?? s.ink,
                size: 14,
                weight: FontWeight.w600,
              ),
            ),
          ),
          // The unit sits on its own line: "39 KB/s" inside a quarter of the
          // card ran into the next figure and the four readings collided.
          Text(
            unit,
            maxLines: 1,
            style: AppTextStyles.body(color: s.inkFaint, size: 9.5),
          ),
        ],
      ),
    );
  }
}

class _GateRow extends StatelessWidget {
  const _GateRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Pressable(
        onTap: onTap,
        haptic: PressHaptic.selection,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: s.hairline),
          ),
          child: Row(
            children: [
              Icon(Icons.public_rounded, size: 18, color: s.inkSoft),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'VPN Gate · Japan',
                      style: AppTextStyles.body(
                        color: s.inkSoft,
                        size: 13.5,
                        weight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Community relays · SoftEther',
                      style: AppTextStyles.body(
                        color: s.inkFaint,
                        size: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 20, color: s.inkFaint),
            ],
          ),
        ),
      ),
    );
  }
}
