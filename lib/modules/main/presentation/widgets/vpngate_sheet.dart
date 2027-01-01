// One-tap path to the featured VPN Gate relay.
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/modules/core/trust_tier.dart';
import 'package:bulbvpn/modules/core/vpngate_relay.dart';
import 'package:bulbvpn/modules/titan/presentation/widgets/server_row.dart';
import 'package:bulbvpn/modules/titan/presentation/widgets/trust_badge.dart';

Future<void> showVpnGateSheet(
  BuildContext context, {
  required VoidCallback onConnectInApp,
  VoidCallback? onSelectInApp,
  bool selected = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _VpnGateSheet(
      onConnectInApp: onConnectInApp,
      onSelectInApp: onSelectInApp,
      selected: selected,
    ),
  );
}

class _VpnGateSheet extends StatelessWidget {
  const _VpnGateSheet({
    required this.onConnectInApp,
    this.onSelectInApp,
    this.selected = false,
  });

  final VoidCallback onConnectInApp;
  final VoidCallback? onSelectInApp;
  final bool selected;

  static const _steps = <String, List<String>>{
    'ios': [
      'Settings > General > VPN & Device Management',
      'Tap VPN > Add VPN Configuration...',
      'Type: L2TP. Server, Account, Password, Secret = the values above',
      'Turn on Send All Traffic. Save, then toggle the VPN on',
    ],
    'android': [
      'Settings > Network & internet > VPN > Add (if L2TP/IPSec PSK exists',
      'on your device): Server, PSK, Username, Password = the values above,',
      'then set Forwarding routes to 0.0.0.0/0 and tap the profile',
      'No L2TP option on your phone (AOSP 12+)? Install an OpenVPN client',
      'and import the relay .ovpn file from vpngate.net instead',
    ],
    'macos': [
      'System Settings > Network > Add VPN > L2TP over IPSec',
      'Server Address, Account Name = the values above',
      'Authentication Settings > Password + Shared Secret',
      'Advanced: check Send all traffic over VPN connection',
      'Create, then click Connect',
    ],
    'windows': [
      'Settings > Network & internet > VPN > Add VPN',
      'Provider: Windows (built-in)',
      'VPN type: L2TP/IPsec with pre-shared key',
      'Enter the values above, then Connect',
    ],
  };

  Future<void> _openSettings(BuildContext context) async {
    final uri = Platform.isIOS
        ? Uri.parse('App-Prefs:root=VPN')
        : Platform.isMacOS
            ? Uri.parse('x-apple.systempreferences:com.apple.preference.network')
            : Platform.isWindows
                ? Uri.parse('ms-settings:network-vpn')
                : null;
    if (uri == null) {
      _snack(context, 'Open Settings > Network > VPN by hand');
      return;
    }
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
          context.mounted) {
        _snack(context, 'Could not open Settings — follow the steps below');
      }
    } catch (_) {
      if (context.mounted) {
        _snack(context, 'Could not open Settings — follow the steps below');
      }
    }
  }

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copy(BuildContext context, String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (context.mounted) _snack(context, '$label copied');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final apple = Platform.isIOS || Platform.isMacOS;
    final stepsKey = Platform.isIOS
        ? 'ios'
        : Platform.isMacOS
            ? 'macos'
            : Platform.isWindows
                ? 'windows'
                : 'android';
    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.6,
      maxChildSize: 0.97,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          color: s.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: s.surfaceVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                _FlagBadge(s: s),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VPN Gate — Japan',
                        style: AppTextStyles.title(
                          color: s.ink,
                          size: 20,
                          weight: FontWeight.w700,
                          tracking: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        VpnGateRelay.host,
                        style: AppTextStyles.monoValue(
                          color: s.inkSoft,
                          size: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: s.inkSoft),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ServerRow(
              code: 'JP',
              title: 'VPN Gate · Japan',
              subtitle: VpnGateRelay.host,
              trustTier: TrustTier.bootstrap,
              selected: selected,
              onTap: () {
                onSelectInApp?.call();
                Navigator.of(context).pop();
              },
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: s.surfaceVariant,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TrustBadge(tier: TrustTier.bootstrap),
                  const SizedBox(width: 10),
                  Icon(Icons.warning_amber_rounded,
                      size: 17, color: s.error),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'COMMUNITY — not private. Volunteer-run relay; '
                      'traffic exits through a stranger. Do not enter '
                      'passwords or banking details through this exit.',
                      style: AppTextStyles.body(
                        color: s.inkSoft,
                        size: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'IN THIS APP',
              style: AppTextStyles.label(color: s.inkFaint, size: 11),
            ),
            const SizedBox(height: 8),
            if (apple)
              _PrimaryButton(
                label: 'Connect now — SoftEther · TCP 443',
                onTap: () {
                  Navigator.of(context).pop();
                  onConnectInApp();
                },
              )
            else
              Text(
                'Android builds carry only the REALITY/Xray engine, and VPN '
                'Gate speaks SoftEther/OpenVPN/L2TP — not IKEv2 — and stock '
                'Android no longer dials L2TP. Use an OpenVPN client, or the '
                'in-app relays instead.',
                style: AppTextStyles.body(
                  color: s.inkSoft,
                  size: 13,
                  height: 1.4,
                ),
              ),
            const SizedBox(height: 18),
            Text(
              'L2TP/IPSEC — iOS · macOS · WINDOWS',
              style: AppTextStyles.label(color: s.inkFaint, size: 11),
            ),
            const SizedBox(height: 8),
            _CopyRow(
              s: s,
              label: 'Server',
              value: VpnGateRelay.host,
              onCopy: () => _copy(context, 'Server', VpnGateRelay.host),
            ),
            _CopyRow(
              s: s,
              label: 'Account',
              value: VpnGateRelay.l2tpAccount,
              onCopy: () =>
                  _copy(context, 'Account', VpnGateRelay.l2tpAccount),
            ),
            _CopyRow(
              s: s,
              label: 'Password',
              value: VpnGateRelay.l2tpPassword,
              onCopy: () =>
                  _copy(context, 'Password', VpnGateRelay.l2tpPassword),
            ),
            _CopyRow(
              s: s,
              label: 'Secret',
              value: VpnGateRelay.l2tpSecret,
              onCopy: () => _copy(context, 'Secret', VpnGateRelay.l2tpSecret),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < (_steps[stepsKey] ?? const <String>[]).length; i++)
              _StepsRow(index: i + 1, text: _steps[stepsKey]![i]),
            const SizedBox(height: 14),
            if (!Platform.isAndroid)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => _openSettings(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: s.ink,
                  side: BorderSide(color: s.surfaceVariant),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  Platform.isAndroid
                      ? 'Open Android VPN settings'
                      : 'Open Settings',
                  style: AppTextStyles.body(
                    color: s.ink,
                    size: 14,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(VpnGateRelay.howToL2tp),
                  mode: LaunchMode.externalApplication,
                ),
                child: Text(
                  'VPN Gate L2TP how-to',
                  style: AppTextStyles.body(
                    color: s.accent,
                    size: 13,
                    weight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FlagBadge extends StatelessWidget {
  const _FlagBadge({required this.s});

  final SimpleColors s;

  @override
  Widget build(BuildContext context) => Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: s.surfaceVariant,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Text('JP', style: TextStyle(fontSize: 20)),
      );
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Material(
      color: s.accent,
      borderRadius: BorderRadius.circular(14),
              child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 52,
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTextStyles.body(
              color: s.accentInk,
              size: 15,
              weight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({
    required this.s,
    required this.label,
    required this.value,
    required this.onCopy,
  });

  final SimpleColors s;
  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: s.background,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onCopy();
          },
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 74,
                  child: Text(
                    label.toUpperCase(),
                    style: AppTextStyles.label(color: s.inkFaint, size: 10),
                  ),
                ),
                Expanded(
                  child: Text(
                    value,
                    style: AppTextStyles.monoValue(
                      color: s.ink,
                      size: 13,
                    ),
                  ),
                ),
                Icon(Icons.copy_rounded, size: 16, color: s.inkFaint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepsRow extends StatelessWidget {
  const _StepsRow({required this.index, required this.text});

  final int index;
  final String text;

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: s.surfaceVariant,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              '$index',
              style: AppTextStyles.label(color: s.inkSoft, size: 10),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.body(
                color: s.inkSoft,
                size: 13,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
