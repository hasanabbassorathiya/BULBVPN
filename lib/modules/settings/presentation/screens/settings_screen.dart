import 'dart:async';
import 'dart:io' show Platform;

import 'package:bulbvpn/app/links.dart';
import 'package:bulbvpn/modules/auth/auth_provider.dart';
import 'package:bulbvpn/modules/auth/login_screen.dart';
import 'package:bulbvpn/modules/core/auto_connect.dart';
import 'package:bulbvpn/modules/core/kill_switch.dart';
import 'package:bulbvpn/modules/core/protocol_preference.dart';
import 'package:bulbvpn/modules/core/reality/reality_engine.dart';
import 'package:bulbvpn/modules/core/softether_vpn.dart';
import 'package:bulbvpn/modules/core/split_tunnel.dart';
import 'package:bulbvpn/modules/core/trust_tier.dart';
import 'package:bulbvpn/modules/monetization/ad_banner.dart';
import 'package:bulbvpn/modules/monetization/ad_config.dart';
import 'package:bulbvpn/modules/monetization/ads_remote_config.dart';
import 'package:bulbvpn/modules/monetization/paywall_screen.dart';
import 'package:bulbvpn/modules/monetization/premium.dart';
import 'package:bulbvpn/modules/monetization/private_app.dart';
import 'package:bulbvpn/modules/settings/presentation/screens/logs_screen.dart';
import 'package:bulbvpn/modules/settings/presentation/screens/routing_screen.dart';
import 'package:bulbvpn/shared/layout/navbar/widgets/introduction_dialog.dart';
import 'package:bulbvpn/shared/services/app_review_service.dart';
import 'package:bulbvpn/shared/services/firebase_analytics_service.dart';
import 'package:bulbvpn/shared/services/update_service.dart';
import 'package:bulbvpn/shared/simple/simple_header.dart';
import 'package:bulbvpn/shared/simple/simple_note.dart';
import 'package:bulbvpn/shared/simple/simple_section.dart';
import 'package:bulbvpn/shared/simple/simple_term_row.dart';
import 'package:bulbvpn/shared/simple/simple_type.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show showCupertinoDialog;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// The card's terms: what the tunnel is allowed to touch, what it costs, and
/// the paper trail it leaves on this phone.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final premium = ref.watch(premiumProvider);
    final auth = ref.watch(authProvider);
    final split = ref.watch(splitTunnelProvider);
    final adsEnabled =
        ref.watch(adsEnabledProvider) &&
        ref.watch(adsVisibleProvider) &&
        AdConfig.canRequestAds;

    return LayoutBuilder(
      builder: (context, c) {
        final type = SimpleType(c.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SimpleHeader(
              title: 'Settings',
              note: premium.isActive
                  ? 'Premium · no ads, priority relays'
                  : 'Free plan · community relays',
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.only(
                  bottom: 80 + type.px(24),
                ),
                children: [
                  SimpleSection(title: 'Account'),
                  SimpleTermRow(
                    title: auth.isSignedIn
                        ? (auth.user?.email ?? 'Signed in')
                        : 'BULBVPN account',
                    sub: auth.isSignedIn
                        ? 'Premium sync and referral code are active'
                        : auth.isConfigured
                        ? 'Sign in to sync Premium across devices'
                        : 'Account sign-in is not configured in this build',
                    value: auth.isSignedIn
                        ? 'MANAGE'
                        : auth.isConfigured
                        ? 'SIGN IN'
                        : 'OFF',
                    onTap: () => _push(context, const LoginScreen()),
                  ),
                  SimpleSection(title: 'Premium'),
                  SimpleTermRow(
                    title: 'BULBVPN Premium',
                    sub: premium.isActive
                        ? 'Active · ad-free, priority relays'
                        : 'Ad-free · priority relays',
                    value: premium.isActive ? 'MANAGE' : 'PLANS',
                    onTap: () => _push(context, const PremiumScreen()),
                  ),
                  SimpleSection(title: 'Connection'),
                  if (Platform.isAndroid) ...[
                    _KillSwitchRow(type: type),
                    SimpleTermRow(
                      title: 'Split tunneling',
                      sub: split.scopeSummary,
                      value: 'ROUTING',
                      onTap: () => _push(context, const RoutingScreen()),
                    ),
                  ],
                  SimpleTermRow(
                    title: 'Protocol',
                    sub: ref.watch(protocolPreferenceProvider).label == 'Automatic'
                        ? 'The engine negotiates the path and re-dials '
                            'when one is blocked'
                        : 'Pinned to ${ref.watch(protocolPreferenceProvider).label}',
                    value: ref.watch(protocolPreferenceProvider).label.toUpperCase(),
                    onTap: () => _showProtocolPicker(context, ref),
                  ),
                  SimpleTermRow(
                    title: 'Auto-connect',
                    sub: 'Connect when the app opens',
                    value: ref.watch(autoConnectProvider) ? 'ON' : 'OFF',
                    onTap: () => ref
                        .read(autoConnectProvider.notifier)
                        .setEnabled(!ref.read(autoConnectProvider)),
                    trailing: SizedBox(
                      width: type.px(56),
                      height: type.px(28),
                      child: Switch(
                        key: const ValueKey('auto-connect'),
                        value: ref.watch(autoConnectProvider),
                        onChanged: (v) => ref
                            .read(autoConnectProvider.notifier)
                            .setEnabled(v),
                      ),
                    ),
                  ),
                  SimpleSection(title: 'Relays'),
                  SimpleTermRow(
                    title: 'Relay sources',
                    sub:
                        'Community relays can see your traffic. '
                        'Own servers arrive with the engine.',
                    trailing: SimpleTrustMark(
                      label: 'NOT PRIVATE',
                      semantic: TrustTier.bootstrap.disclosure,
                    ),
                  ),
                  SimpleSection(title: 'About'),
                  SimpleNote(
                    text:
                        'BULBVPN carries your traffic through community '
                        'relays and picks the lowest latency from this device. '
                        'We do not inspect traffic through the tunnel, and we '
                        'are not responsible for how it is used or for any loss '
                        'that follows from using it.',
                  ),
                  SimpleTermRow(
                    title: 'Introduction',
                    sub: 'What the relay can and cannot see',
                    value: 'READ',
                    onTap: () => showCupertinoDialog<void>(
                      context: context,
                      barrierDismissible: true,
                      builder: (_) => const IntroductionDialog(),
                    ),
                  ),
                  SimpleTermRow(
                    title: 'Share BULBVPN',
                    sub: 'Copies the invite link',
                    value: 'COPY',
                    onTap: () => _share(context, ref.read(authProvider).userId),
                  ),
                  SimpleTermRow(
                    title: 'Rate BULBVPN',
                    sub: 'Tell the store how it works for you',
                    value: 'REVIEW',
                    onTap: () => AppReviewService().requestNow(),
                  ),
                  _UpdateRow(type: type),
                  SimpleTermRow(
                    title: 'Privacy',
                    value: 'OPEN',
                    onTap: () => _openUrl(AppLinks.privacy),
                  ),
                  SimpleTermRow(
                    title: 'Terms',
                    value: 'OPEN',
                    onTap: () => _openUrl(AppLinks.terms),
                  ),
                  SimpleTermRow(
                    title: 'Open source licenses',
                    sub: 'Third-party software used by BULBVPN',
                    value: 'READ',
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'BULBVPN',
                    ),
                  ),
                  SimpleTermRow(
                    title: 'Connection log',
                    sub: 'Saved on this device · copy when reporting',
                    value: 'OPEN',
                    onTap: () => _push(context, const LogsScreen()),
                  ),
                  if (AppLinks.hasSupport)
                    SimpleTermRow(
                      title: 'Support',
                      sub: _supportSubtitle,
                      value: 'OPEN',
                      onTap: () {
                        unawaited(
                          FirebaseAnalyticsService().logSupportOpened(
                            'teleform',
                          ),
                        );
                        unawaited(_openUrl(AppLinks.supportUrl));
                      },
                    ),
                  _VersionRow(type: type),
                  if (adsEnabled) ...[
                    SimpleSection(title: 'Sponsored'),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        type.px(26),
                        type.px(20),
                        type.px(24),
                        type.px(20),
                      ),
                      child: const AdBanner(),
                    ),
                  ],
                  if (PrivateApp.privateBuild)
                    SimpleNote(
                      text: 'Private build. Ads and subscriptions stay off.',
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  static String get _supportSubtitle {
    final url = AppLinks.supportUrl.toLowerCase();
    return url.contains('t.me') || url.contains('telegram')
        ? 'Telegram · opens the chat'
        : 'Teleform · send a message';
  }

  static Future<void> _openUrl(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  static void _showProtocolPicker(BuildContext context, WidgetRef ref) {
    final current = ref.read(protocolPreferenceProvider);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(
                  'Protocol',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
              for (final option in PreferredProtocol.values)
                ListTile(
                  title: Text(option.label),
                  subtitle: Text(
                    option == PreferredProtocol.automatic
                        ? 'Let the engine and relay pool decide.'
                        : option == PreferredProtocol.reality
                        ? 'VLESS + REALITY on port 443.'
                        : 'SoftEther SSL-VPN.',
                  ),
                  trailing: current == option
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () {
                    ref
                        .read(protocolPreferenceProvider.notifier)
                        .setPreference(option);
                    // Pinning a transport also flips the REALITY switch so the
                    // pool the user sees matches the protocol they chose.
                    final enableReality =
                        option == PreferredProtocol.reality ||
                        option == PreferredProtocol.automatic;
                    unawaited(
                      ref
                          .read(realitySettingsProvider.notifier)
                          .setEnabled(enableReality),
                    );
                    Navigator.of(sheetContext).pop();
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  static Future<void> _share(BuildContext context, String? userId) async {
    final String link;
    if (userId == null || userId.isEmpty) {
      link = AppLinks.website;
    } else {
      link = '${AppLinks.website}/?ref=${Uri.encodeQueryComponent(userId)}';
    }
    await Clipboard.setData(
      ClipboardData(
        text: '$link — BULBVPN, censorship-proof internet',
      ),
    );
    unawaited(
      FirebaseAnalyticsService().logInviteShared(referrerId: userId),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Invite link copied.')));
  }
}

/// Kill switch. Polls the native service only while it is on, so the line can
/// say "blocking traffic" after a drop instead of pretending nothing happened.
class _KillSwitchRow extends ConsumerStatefulWidget {
  const _KillSwitchRow({required this.type});

  final SimpleType type;

  @override
  ConsumerState<_KillSwitchRow> createState() => _KillSwitchRowState();
}

class _KillSwitchRowState extends ConsumerState<_KillSwitchRow> {
  Timer? _poll;
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
    _refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!ref.read(killSwitchProvider)) {
      if (_blocked && mounted) setState(() => _blocked = false);
      return;
    }
    final status = await SoftEtherVpn.status();
    if (!mounted) return;
    if (status.lockedDown != _blocked) {
      setState(() => _blocked = status.lockedDown);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(killSwitchProvider);
    final type = widget.type;
    void set(bool value) =>
        unawaited(ref.read(killSwitchProvider.notifier).setEnabled(value));
    return SimpleTermRow(
      title: 'Kill switch',
      sub: _blocked
          ? 'Traffic blocked — tunnel lost'
          : 'Block traffic if the tunnel drops',
      failed: _blocked,
      onTap: () => set(!enabled),
      trailing: SizedBox(
        width: type.px(56),
        height: type.px(28),
        child: Switch(
          key: const ValueKey('kill-switch'),
          value: enabled,
          onChanged: set,
        ),
      ),
    );
  }
}

class _VersionRow extends StatelessWidget {
  const _VersionRow({required this.type});

  final SimpleType type;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        final info = snapshot.data;
        return SimpleTermRow(
          title: 'Version',
          value: info == null ? '—' : '${info.version} (${info.buildNumber})',
          onLongPress: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const LogsScreen())),
        );
      },
    );
  }
}

/// Checks the published version manifest once and, when a newer build exists,
/// offers to open the store. Silent on failure — an unreachable manifest never
/// nags the user.
class _UpdateRow extends StatefulWidget {
  const _UpdateRow({required this.type});

  final SimpleType type;

  @override
  State<_UpdateRow> createState() => _UpdateRowState();
}

class _UpdateRowState extends State<_UpdateRow> {
  late final Future<UpdateCheck> _future = UpdateService().check();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UpdateCheck>(
      future: _future,
      builder: (context, snapshot) {
        final check = snapshot.data;
        if (check == null || check.state == UpdateState.unknown) {
          return const SizedBox.shrink();
        }
        if (check.state == UpdateState.upToDate) {
          return SimpleTermRow(
            title: 'App update',
            sub: 'You are on the latest version',
            value: 'UP TO DATE',
          );
        }
        return SimpleTermRow(
          title: 'Update available',
          sub: 'Version ${check.latest} is published',
          value: 'GET',
          onTap: () => UpdateService().openStore(),
        );
      },
    );
  }
}
