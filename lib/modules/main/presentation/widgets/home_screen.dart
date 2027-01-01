import 'package:material_ui/material_ui.dart';

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/design/components/connect_control.dart';
import 'package:bulbvpn/design/components/ip_card.dart';
import 'package:bulbvpn/design/components/server_selector.dart';
import 'package:bulbvpn/design/tokens.dart';
import 'package:bulbvpn/modules/core/trust_tier.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_composition.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';
import 'package:bulbvpn/shared/widgets/staggered_in.dart';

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
    final reduce = MediaQuery.disableAnimationsOf(context);
    final witness = state.busyWitness ?? '';
    final notPrivate = state.trustTier?.isPrivate == false;

    return Scaffold(
      backgroundColor: s.background,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizonY =
                constraints.maxHeight * (state.tight ? 0.34 : 0.38);
            return Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [s.backgroundTop, s.background],
                      ),
                    ),
                  ),
                ),
                // One ambient accent bloom behind the connect disc so the
                // ground reads as lit space, not a flat sheet. Live brightens
                // it to mint.
                Positioned(
                  top: horizonY - 150,
                  left: constraints.maxWidth / 2 - 150,
                  child: IgnorePointer(
                    child: AnimatedContainer(
                      duration: reduce ? Duration.zero : BulbMotion.slow,
                      curve: BulbMotion.ease,
                      width: 300,
                      height: 300,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            (live ? s.connected : s.accent)
                                .withValues(alpha: live ? 0.16 : 0.10),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: horizonY,
                  left: 0,
                  right: 0,
                  child: _HorizonLine(active: busy, reduceMotion: reduce),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    BulbSpacing.lg,
                    BulbSpacing.sm,
                    BulbSpacing.lg,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            state.networkLabel.toUpperCase(),
                            style: AppTextStyles.monoValue(
                              color: s.inkFaint,
                              size: 10,
                              tracking: 1.1,
                            ),
                          ),
                          const SizedBox(width: BulbSpacing.sm),
                          Text(
                            state.clockLabel,
                            style: AppTextStyles.monoValue(
                              color: s.inkFaint,
                              size: 10,
                              tracking: 1.1,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: BulbSpacing.sm),
                      Semantics(
                        liveRegion: true,
                        child: AnimatedSwitcher(
                          duration: reduce ? Duration.zero : BulbMotion.normal,
                          switchInCurve: BulbMotion.ease,
                          switchOutCurve: Curves.easeIn,
                          layoutBuilder: _stackLeft,
                          child: Text(
                            state.statusTitle,
                            key: ValueKey('title-${state.statusTitle}'),
                            style: AppTextStyles.display(
                              color: s.ink,
                              size: 34,
                              tracking: -0.6,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: BulbSpacing.xs),
                      AnimatedSwitcher(
                        duration: reduce ? Duration.zero : BulbMotion.normal,
                        switchInCurve: BulbMotion.ease,
                        switchOutCurve: Curves.easeIn,
                        layoutBuilder: _stackLeft,
                        child: Text(
                          state.statusDetail,
                          key: ValueKey('detail-${state.statusDetail}'),
                          style: AppTextStyles.body(
                            color: state.phase.isFault && !live
                                ? s.error
                                : s.inkSoft,
                            size: 14,
                          ),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: reduce ? Duration.zero : BulbMotion.normal,
                        switchInCurve: BulbMotion.ease,
                        switchOutCurve: Curves.easeIn,
                        layoutBuilder: _stackLeft,
                        child: (busy && witness.isNotEmpty)
                            ? Padding(
                                key: ValueKey('witness-$witness'),
                                padding:
                                    const EdgeInsets.only(top: BulbSpacing.xs),
                                child: Row(
                                  children: [
                                    _BusyDot(
                                      color: s.accent,
                                      reduceMotion: reduce,
                                    ),
                                    const SizedBox(width: BulbSpacing.xs),
                                    Expanded(
                                      child: Text(
                                        witness,
                                        key: const ValueKey('busy-witness'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppTextStyles.monoValue(
                                          color: s.inkFaint,
                                          size: 10.5,
                                          tracking: 0.2,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : const SizedBox.shrink(
                                key: ValueKey('witness-empty'),
                              ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: horizonY - 48,
                  left: constraints.maxWidth * 0.22,
                  child: ConnectControl(
                    phase: state.phase,
                    live: live,
                    busy: busy,
                    onTap: state.phase != AirPhase.closing ? onConnect : null,
                  ),
                ),
                Positioned(
                  left: BulbSpacing.md,
                  right: BulbSpacing.md,
                  bottom: BulbSpacing.lg + 72,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state.phase == AirPhase.failed) ...[
                        _blockedBanner(s),
                        const SizedBox(height: BulbSpacing.sm),
                        _tryAgainKey(s, onConnect),
                        const SizedBox(height: BulbSpacing.sm),
                      ],
                      StaggeredIn(
                        child: ServerSelector(
                          label: state.relayLabel,
                          flagCode: state.flagCode,
                          live: live,
                          notPrivate: notPrivate,
                          onTap: onOpenRelays,
                        ),
                      ),
                      const SizedBox(height: BulbSpacing.sm),
                      StaggeredIn(
                        delayMs: 60,
                        child: IpCard(
                          ip: state.exitIp,
                          location: state.exitLocation,
                          isp: state.exitIsp,
                          loading:
                              state.ipLoading || (live && state.exitIp.isEmpty),
                        ),
                      ),
                      if (live) ...[
                        const SizedBox(height: BulbSpacing.sm),
                        StaggeredIn(
                          delayMs: 120,
                          child: _liveStats(s, state),
                        ),
                      ],
                      if (onOpenVpnGate != null &&
                          !live &&
                          state.phase != AirPhase.failed) ...[
                        const SizedBox(height: BulbSpacing.sm),
                        StaggeredIn(
                          delayMs: 120,
                          child: _gateRow(s, onOpenVpnGate!),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: banner,
    );
  }

  static Widget _stackLeft(Widget? current, List<Widget> previous) {
    return Stack(
      alignment: Alignment.centerLeft,
      clipBehavior: Clip.none,
      children: [...previous, if (current != null) current],
    );
  }

  Widget _blockedBanner(SimpleColors s) {
    return Container(
      padding: const EdgeInsets.all(BulbSpacing.sm + 2),
      decoration: BoxDecoration(
        color: s.error.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(BulbRadii.md),
      ),
      child: Row(
        children: [
          Icon(Icons.block_rounded, size: 20, color: s.error),
          const SizedBox(width: BulbSpacing.xs),
          Expanded(
            child: Text(
              'No working path on this network yet.',
              style: AppTextStyles.body(color: s.inkSoft, size: 13),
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
              style: AppTextStyles.body(
                color: s.connectedInk,
                size: 15,
                weight: FontWeight.w700,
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
      ),
      child: Row(
        children: [
          _stat(s, 'PING', state.pingLabel, unit: 'ms'),
          _stat(s, 'DOWN', state.downLabel),
          _stat(s, 'UP', state.upLabel),
          _stat(s, 'TIME', state.clockLabel),
        ],
      ),
    );
  }

  Widget _stat(
    SimpleColors s,
    String label,
    String value, {
    String unit = '',
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.label(
              color: s.inkFaint,
              size: 9,
              tracking: 0.8,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: AppTextStyles.monoValue(
              color: s.ink,
              size: 14,
              weight: FontWeight.w600,
            ),
          ),
          if (unit.isNotEmpty)
            Text(
              unit,
              style: AppTextStyles.label(
                color: s.inkFaint,
                size: 9,
                tracking: 0.6,
              ),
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
          color: s.surface,
          borderRadius: BorderRadius.circular(BulbRadii.lg),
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
                  Row(
                    children: [
                      Text(
                        'VPN Gate',
                        style: AppTextStyles.body(
                          color: s.inkSoft,
                          size: 13.5,
                          weight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: BulbSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: s.error.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(BulbRadii.pill),
                        ),
                        child: Text(
                          'NOT PRIVATE',
                          style: AppTextStyles.label(
                            color: s.error,
                            size: 7.5,
                            tracking: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    'Community relays',
                    style: AppTextStyles.body(color: s.inkFaint, size: 11),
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

/// The horizon rule. While a dial is in flight a short teal segment sweeps
/// along it, so the screen shows work happening without a fake percentage.
/// Under reduced motion the rule is a plain hairline.
class _HorizonLine extends StatefulWidget {
  const _HorizonLine({required this.active, required this.reduceMotion});

  final bool active;
  final bool reduceMotion;

  @override
  State<_HorizonLine> createState() => _HorizonLineState();
}

class _HorizonLineState extends State<_HorizonLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _HorizonLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active ||
        oldWidget.reduceMotion != widget.reduceMotion) {
      _sync();
    }
  }

  void _sync() {
    if (widget.active && !widget.reduceMotion) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final sweep = widget.active && !widget.reduceMotion;
    return SizedBox(
      height: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(child: ColoredBox(color: s.hairline)),
              if (sweep)
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final left = (width + 140) * _controller.value - 140;
                    return Positioned(
                      left: left,
                      top: 0,
                      bottom: 0,
                      width: 140,
                      child: child!,
                    );
                  },
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          s.connected.withValues(alpha: 0),
                          s.connected,
                          s.connected.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// A small breathing dot beside the live witness line while work is in flight.
class _BusyDot extends StatefulWidget {
  const _BusyDot({required this.color, required this.reduceMotion});

  final Color color;
  final bool reduceMotion;

  @override
  State<_BusyDot> createState() => _BusyDotState();
}

class _BusyDotState extends State<_BusyDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    // Force the lazy controller to be built while the element is mounted.
    _controller.value = 0.0;
    if (!widget.reduceMotion) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _BusyDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduceMotion != oldWidget.reduceMotion) {
      if (widget.reduceMotion) {
        _controller.stop();
        _controller.value = 0.5;
      } else if (!_controller.isAnimating) {
        _controller.repeat(reverse: true);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reduceMotion) {
      return Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: widget.color.withValues(
              alpha: 0.35 + 0.65 * _controller.value,
            ),
            shape: BoxShape.circle,
          ),
        );
      },
    );
  }
}
