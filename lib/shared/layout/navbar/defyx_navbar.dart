import 'package:bulbvpn/app/router/app_router.dart';
import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/server_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// The bottom bar: three destinations on the rail, then a 44 px action.
/// A hairline separates it from the field; the live tab carries a teal mark.
class DefyxNavBar extends StatelessWidget {
  const DefyxNavBar({super.key});

  static const double height = 64;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final path = GoRouterState.of(context).uri.path;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: s.surface,
        border: Border(top: BorderSide(color: s.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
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
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              active ? (activeIcon ?? icon) : icon,
              size: 20,
              color: color,
            ),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              height: 2,
              width: active ? 18 : 0,
              color: s.accent,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.label(
                color: color,
                size: 11,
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
