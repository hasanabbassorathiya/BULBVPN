import 'package:flutter/material.dart';

import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_composition.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';
import 'package:bulbvpn/design/components/connect_control.dart';
import 'package:bulbvpn/design/components/ip_card.dart';
import 'package:bulbvpn/design/components/server_selector.dart';
import 'package:bulbvpn/design/tokens.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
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
    final busy = state.phase == AirPhase.preparing ||
        state.phase == AirPhase.connecting ||
        state.phase == AirPhase.verifying;

    return Scaffold(
      backgroundColor: s.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                BulbSpacing.lg,
                BulbSpacing.sm,
                BulbSpacing.lg,
                BulbSpacing.sm,
              ),
              child: Row(
                children: [
                  Text(
                    'BULB',
                    style: TextStyle(
                      color: s.ink,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                  Text(
                    'VPN',
                    style: TextStyle(
                      color: s.accent,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    live ? Icons.shield_rounded : Icons.shield_outlined,
                    size: 22,
                    color: live ? s.connected : s.inkFaint,
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.only(bottom: BulbSpacing.lg),
                child: Column(
                  children: [
                    const SizedBox(height: BulbSpacing.md),
                    _statusPill(s, live, busy, state.phase),
                    const SizedBox(height: BulbSpacing.lg),
                    _PulsingRing(
                      busy: busy,
                      live: live,
                      child: ConnectControl(
                        phase: state.phase,
                        live: live,
                        busy: busy,
                        onTap: state.phase != AirPhase.closing ? onConnect : null,
                      ),
                    ),
                    const SizedBox(height: BulbSpacing.md),
                    AnimatedSwitcher(
                      duration: BulbMotion.normal,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.15),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      ),
                      child: Text(
                        _title(state.phase),
                        key: ValueKey(state.phase),
                        style: TextStyle(
                          color: live ? s.connected : s.ink,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: BulbSpacing.xs),
                    AnimatedSwitcher(
                      duration: BulbMotion.normal,
                      child: Padding(
                        key: ValueKey(state.statusDetail),
                        padding: const EdgeInsets.symmetric(
                          horizontal: BulbSpacing.xl,
                        ),
                        child: Text(
                          state.statusDetail,
                          style: TextStyle(
                            color: state.phase.isFault && !live
                                ? s.error
                                : s.inkSoft,
                            fontSize: 14,
                            height: 1.35,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    if (state.phase == AirPhase.failed) ...[
                      const SizedBox(height: BulbSpacing.md),
                      _blockedBanner(s),
                      const SizedBox(height: BulbSpacing.sm),
                      Center(
                        child: _tryAgainKey(s, onConnect),
                      ),
                    ],
                    const SizedBox(height: BulbSpacing.lg),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BulbSpacing.md,
                      ),
                      child: ServerSelector(
                        label: state.relayLabel,
                        flagCode: state.flagCode,
                        live: live,
                        onTap: onOpenRelays,
                      ),
                    ),
                    const SizedBox(height: BulbSpacing.sm),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BulbSpacing.md,
                      ),
                      child: IpCard(
                        ip: state.exitIp,
                        location: state.exitLocation,
                        isp: state.exitIsp,
                        loading: live && state.exitIp.isEmpty,
                        error: false,
                      ),
                    ),
                    if (live) ...[
                      const SizedBox(height: BulbSpacing.sm),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: BulbSpacing.md,
                        ),
                        child: _liveStats(s, state),
                      ),
                    ],
                    if (onOpenVpnGate != null && !live) ...[
                      const SizedBox(height: BulbSpacing.sm),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: BulbSpacing.md,
                        ),
                        child: _gateRow(s, onOpenVpnGate!),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (banner != null) banner!,
          ],
        ),
      ),
    );
  }

  Widget _statusPill(
    SimpleColors s,
    bool live,
    bool busy,
    AirPhase phase,
  ) {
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
        const SizedBox(width: BulbSpacing.xs),
        Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }

  String _title(AirPhase phase) {
    switch (phase) {
      case AirPhase.connected:
        return 'Connected';
      case AirPhase.preparing:
        return 'Getting ready';
      case AirPhase.connecting:
        return 'Connecting';
      case AirPhase.verifying:
        return 'Checking the tunnel';
      case AirPhase.closing:
        return 'Disconnecting';
      case AirPhase.failed:
        return 'Not connected';
      case AirPhase.offline:
        return 'You are offline';
      case AirPhase.idle:
        return 'Not connected';
    }
  }

  Widget _blockedBanner(SimpleColors s) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: BulbSpacing.xl),
      padding: const EdgeInsets.all(BulbSpacing.sm + 2),
      decoration: BoxDecoration(
        color: s.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(BulbRadii.md),
        border: Border.all(color: s.error.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.block_rounded, size: 20, color: s.error),
          const SizedBox(width: BulbSpacing.xs),
          Expanded(
            child: Text(
              'No working path on this network yet.',
              style: TextStyle(color: s.inkSoft, fontSize: 13, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tryAgainKey(SimpleColors s, VoidCallback onConnect) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: BulbSpacing.lg),
      decoration: BoxDecoration(
        color: s.connected,
        borderRadius: BorderRadius.circular(BulbRadii.pill),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onConnect,
          borderRadius: BorderRadius.circular(BulbRadii.pill),
          child: Center(
            child: Text(
              'Try again',
              style: TextStyle(
                color: s.connectedInk,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _liveStats(SimpleColors s, HomeViewState state) {
    return Container(
      padding: const EdgeInsets.all(BulbSpacing.md),
      decoration: BoxDecoration(
        color: s.surface,
        borderRadius: BorderRadius.circular(BulbRadii.lg),
        border: Border.all(color: s.hairline),
      ),
      child: Row(
        children: [
          _stat(s, 'PING', state.pingLabel, 'ms'),
          _stat(s, 'DOWN', state.downLabel, ''),
          _stat(s, 'UP', state.upLabel, ''),
          _stat(s, 'TIME', state.clockLabel, ''),
        ],
      ),
    );
  }

  Widget _stat(SimpleColors s, String label, String value, String unit) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: s.inkFaint,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              color: s.ink,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              fontFamily: 'monospace',
            ),
          ),
          if (unit.isNotEmpty)
            Text(
              unit,
              style: TextStyle(color: s.inkFaint, fontSize: 9),
            ),
        ],
      ),
    );
  }

  Widget _gateRow(SimpleColors s, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(BulbRadii.lg),
      child: Container(
        padding: const EdgeInsets.all(BulbSpacing.md),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(BulbRadii.lg),
          border: Border.all(color: s.hairline),
        ),
        child: Row(
          children: [
            Icon(Icons.public_rounded, size: 18, color: s.inkSoft),
            const SizedBox(width: BulbSpacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'VPN Gate',
                    style: TextStyle(
                      color: s.inkSoft,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Community relays',
                    style: TextStyle(color: s.inkFaint, fontSize: 11),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 20, color: s.inkFaint),
          ],
        ),
      ),
    );
  }
}

/// Subtle pulsing ring around the connect control while a dial is in flight.
/// Idle and connected states render no ring so the control stays calm.
class _PulsingRing extends StatefulWidget {
  const _PulsingRing({
    required this.busy,
    required this.live,
    required this.child,
  });

  final bool busy;
  final bool live;
  final Widget child;

  @override
  State<_PulsingRing> createState() => _PulsingRingState();
}

class _PulsingRingState extends State<_PulsingRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    if (widget.busy) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant _PulsingRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.busy && !oldWidget.busy) {
      _ctrl.repeat();
    } else if (!widget.busy && oldWidget.busy) {
      _ctrl.stop();
      _ctrl.reset();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.busy) return widget.child;
    final s = context.simple;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final t = _ctrl.value;
        final scale = 1.0 + 0.12 * t;
        final opacity = (1.0 - t).clamp(0.0, 1.0) * 0.45;
        return Stack(
          alignment: Alignment.center,
          children: [
            Transform.scale(
              scale: scale,
              child: Container(
                width: 176,
                height: 176,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: s.accent.withValues(alpha: opacity),
                    width: 2,
                  ),
                ),
              ),
            ),
            child!,
          ],
        );
      },
      child: widget.child,
    );
  }
}
