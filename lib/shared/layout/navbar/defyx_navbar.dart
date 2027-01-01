import 'package:bulbvpn/app/router/app_router.dart';
import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/server_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// The bottom bar: three destinations on the rail, then a 44 px action.
/// Borderless — the bar's surface tone lifts it off the ground; the active
/// tab carries an accent pill, so state reads by shape as well as colour.
class DefyxNavBar extends StatelessWidget {
  const DefyxNavBar({super.key});

  static const double height = 64;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final path = GoRouterState.of(context).uri.path;

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.transparent,
      ),
      child: SafeArea(
        top: false,
        child: Container(
          height: height,
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          decoration: BoxDecoration(
            color: s.surface,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            children: [
              Expanded(
                child: _NavDestination(
                  icon: Icons.power_settings_new_outlined,
                  activeIcon: Icons.power_settings_new_rounded,
                  label: 'Connect',
                  active: path == DefyxVPNRoutes.main.route,
                  onTap: () => context.go(DefyxVPNRoutes.main.route),
                ),
              ),
              Expanded(
                child: _NavDestination(
                  icon: Icons.public_outlined,
                  activeIcon: Icons.public_rounded,
                  label: 'Servers',
                  active: false,
                  onTap: () => _openServers(context),
                ),
              ),
              Expanded(
                child: _NavDestination(
                  icon: Icons.speed_outlined,
                  activeIcon: Icons.speed_rounded,
                  label: 'Speed',
                  active: path == DefyxVPNRoutes.speedTest.route,
                  onTap: () => context.go(DefyxVPNRoutes.speedTest.route),
                ),
              ),
              _NavAction(
                icon: Icons.tune_rounded,
                tooltip: 'Settings',
                onTap: () => context.go(DefyxVPNRoutes.settings.route),
              ),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openServers(BuildContext context) async {
    // Leaving the sheet's owner route mid-audit is not offered: jump to the
    // connect surface first, then open on the next frame.
    if (GoRouterState.of(context).uri.path != DefyxVPNRoutes.main.route) {
      context.go(DefyxVPNRoutes.main.route);
      await WidgetsBinding.instance.endOfFrame;
      if (!context.mounted) return;
    }
    await showServerSheet(context);
  }
}

class _NavDestination extends StatelessWidget {
  const _NavDestination({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.activeIcon,
  });

  /// Outline weight when the tab rests, filled weight when it is the tab the
  /// user is on. Shape carries the state, not only color.
  final IconData icon;
  final IconData? activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final color = active ? s.accent : s.inkFaint;
    return Semantics(
      button: true,
      selected: active,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // The active tab's icon sits in a soft accent pill — state reads
            // by shape first, colour second.
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              width: active ? 44 : 36,
              height: active ? 28 : 24,
              decoration: BoxDecoration(
                color: active
                    ? s.accent.withValues(alpha: 0.16)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Icon(
                active ? (activeIcon ?? icon) : icon,
                size: 20,
                color: color,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.label(
                color: color,
                size: 10.5,
                tracking: 0.4,
              ).copyWith(fontWeight: active ? FontWeight.w600 : FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavAction extends StatelessWidget {
  const _NavAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: IconButton(
        onPressed: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        padding: EdgeInsets.zero,
        tooltip: tooltip,
        icon: Icon(icon, size: 20, color: context.simple.inkSoft),
      ),
    );
  }
}
