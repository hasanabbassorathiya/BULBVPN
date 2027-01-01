import 'package:bulbvpn/app/links.dart';
import 'package:bulbvpn/core/theme/app_text_styles.dart';
import 'package:bulbvpn/core/theme/simple_colors.dart';
import 'package:bulbvpn/design/tokens.dart';
import 'package:bulbvpn/modules/monetization/premium.dart';
import 'package:bulbvpn/shared/simple/pressable.dart';
import 'package:bulbvpn/shared/simple/simple_key.dart';
import 'package:bulbvpn/shared/simple/simple_note.dart';
import 'package:bulbvpn/shared/simple/simple_section.dart';
import 'package:bulbvpn/shared/simple/simple_term_row.dart';
import 'package:bulbvpn/shared/services/firebase_analytics_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Premium removes ads and ranks the least-crowded, highest-capacity relays
/// first. The VPN itself never depends on it: free users keep every country.
class PremiumScreen extends ConsumerStatefulWidget {
  const PremiumScreen({super.key});

  @override
  ConsumerState<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends ConsumerState<PremiumScreen> {
  bool _busy = false;
  bool _showCode = false;
  final TextEditingController _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    FirebaseAnalyticsService().logPaywallViewed();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _buy(Package package) async {
    if (_busy) return;
    setState(() => _busy = true);
    final error = await ref.read(premiumProvider.notifier).purchase(package);
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      _toast(error);
    } else if (ref.read(premiumProvider).isActive) {
      _toast('Premium is active. Ads are off and priority relays are on.');
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    setState(() => _busy = true);
    final error = await ref.read(premiumProvider.notifier).restore();
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(error ?? 'Premium restored on this account.');
  }

  Future<void> _redeem() async {
    if (_busy) return;
    setState(() => _busy = true);
    final message = await ref
        .read(premiumProvider.notifier)
        .redeemUniversal(_code.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (message == null) {
      _code.clear();
      _toast('Code redeemed. Premium is active on this device.');
    } else {
      _toast(message);
    }
  }

  Future<void> _retryOfferings() async {
    setState(() => _busy = true);
    await ref.read(premiumProvider.notifier).loadOfferings();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ref.read(premiumProvider).hasProducts) {
      _toast('Plans are still unavailable. Check your connection and retry.');
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.simple;
    final premium = ref.watch(premiumProvider);
    final active = premium.isActive;
    final loading =
        premium.status == PremiumStatus.loading ||
        premium.status == PremiumStatus.unknown;
    final packages =
        premium.offerings?.current?.availablePackages ?? const <Package>[];
    final ordered = [
      for (final p in packages)
        if (p.packageType == PackageType.annual) p,
      for (final p in packages)
        if (p.packageType != PackageType.annual) p,
    ];

    return Scaffold(
      backgroundColor: s.background,
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Premium',
                        style: AppTextStyles.title(color: s.ink, size: 19),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      20,
                      8,
                      20,
                      120,
                    ),
                    children: [
                      Text(
                        'A quieter tunnel.',
                        style: AppTextStyles.display(color: s.ink, size: 32),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'The VPN stays free. Premium adds a 7-day free trial, then '
                        'unlocks every country, priority relays, and multi-device '
                        'use. No ads, ever.',
                        style: AppTextStyles.body(color: s.inkSoft, size: 14),
                      ),
                      const SizedBox(height: 24),
                      SimpleSection(title: 'Free'),
                      SimpleTermRow(title: 'Community and bootstrap relays'),
                      SimpleTermRow(title: 'Speed test'),
                      SimpleTermRow(title: 'Split tunneling on Android'),
                      const SizedBox(height: 22),
                      SimpleSection(title: 'Premium'),
                      _feature('Priority relays', s),
                      _feature('No ads', s),
                      _feature('Every country unlocked', s),
                      _feature('Multi-device use', s),
                      const SizedBox(height: 26),
                      if (active)
                        SimpleSection(
                          title: 'Status',
                          note: 'Ads are off and priority relays are on for '
                              'this account.',
                          disclosure: 'Active',
                          disclosureSemantics: 'Premium active',
                        )
                      else if (loading)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Column(
                            children: [
                              const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Loading store prices…',
                                style: AppTextStyles.monoValue(
                                  color: s.inkSoft,
                                  size: 11,
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (ordered.isNotEmpty) ...[
                        SimpleSection(title: 'Plans'),
                        const SizedBox(height: 4),
                        for (final package in ordered) ...[
                          _planCard(package, s),
                          const SizedBox(height: 12),
                        ],
                      ]
                      else
                        _unavailable(s),
                      if (!active && !loading) ...[
                        const SizedBox(height: 8),
                        Center(
                          child: TextButton(
                            onPressed: _busy ? null : _restore,
                            child: const Text('Restore purchases'),
                          ),
                        ),
                      ],
                      if (!active && !_showCode) ...[
                        const SizedBox(height: 4),
                        Center(
                          child: TextButton(
                            onPressed: () => setState(() => _showCode = true),
                            child: const Text('Have a code?'),
                          ),
                        ),
                      ],
                      if (!active && _showCode) ...[
                        const SizedBox(height: 16),
                        SimpleSection(
                          title: 'Redeem',
                          note: 'One BULB code works on Android, iOS, and '
                              'macOS. A code can be claimed on one account only.',
                        ),
                        _codeRow(s),
                      ],
                      if (!active) ...[
                        const SizedBox(height: 18),
                        Text(
                          'Subscriptions renew automatically for the same '
                          'period and price unless cancelled at least 24 hours '
                          'before the current period ends. Manage or cancel any '
                          'time in your App Store or Play Store account. Prices '
                          'come from the store and may vary by region.',
                          style: AppTextStyles.body(color: s.inkFaint, size: 11),
                        ),
                      ],
                      const SizedBox(height: 22),
                      Center(
                        child: Wrap(
                          spacing: 18,
                          children: [
                            _footerLink('Privacy Policy', AppLinks.privacy),
                            _footerLink('Terms of Use', AppLinks.terms),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _feature(String title, SimpleColors s) {
    return SimpleTermRow(
      title: title,
      trailing: Icon(Icons.check_circle_rounded, size: 18, color: s.connected),
    );
  }

  /// A tappable plan card. The annual plan is the deal, so it carries the
  /// accent ring and a "Best value" mark; the monthly is the quiet option.
  /// Tapping the card buys — one obvious action per card.
  Widget _planCard(Package package, SimpleColors s) {
    final premium = ref.watch(premiumProvider);
    final eligibility =
        premium.trialEligibility[package.storeProduct.identifier];
    final trialEligible =
        eligibility == IntroEligibilityStatus.introEligibilityStatusEligible;
    final isAnnual = package.packageType == PackageType.annual;
    final price = package.storeProduct.priceString;

    return Pressable(
      onTap: _busy ? null : () => _buy(package),
      haptic: PressHaptic.light,
      pressedScale: 0.98,
      child: Container(
        padding: const EdgeInsets.all(BulbSpacing.md + 2),
        decoration: BoxDecoration(
          color: s.surface,
          borderRadius: BorderRadius.circular(BulbRadii.lg),
          border: isAnnual
              ? Border.all(color: s.accent, width: 1.4)
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        _planTitle(package),
                        style: AppTextStyles.title(
                          color: s.ink,
                          size: 16,
                          weight: FontWeight.w700,
                        ),
                      ),
                      if (isAnnual) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: s.accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(BulbRadii.pill),
                          ),
                          child: Text(
                            'BEST VALUE',
                            style: AppTextStyles.label(
                              color: s.accent,
                              size: 9,
                              tracking: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    trialEligible ? 'Free trial, then $price' : price,
                    style: AppTextStyles.body(
                      color: s.inkSoft,
                      size: 13,
                      weight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _planCharge(package),
                    style: AppTextStyles.body(color: s.inkFaint, size: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    Icons.arrow_forward_rounded,
                    size: 20,
                    color: isAnnual ? s.accent : s.inkFaint,
                  ),
          ],
        ),
      ),
    );
  }

  String _planTitle(Package package) {
    switch (package.packageType) {
      case PackageType.annual:
        return 'Yearly';
      case PackageType.sixMonth:
        return '6 months';
      case PackageType.threeMonth:
        return '3 months';
      case PackageType.twoMonth:
        return '2 months';
      case PackageType.monthly:
        return 'Monthly';
      case PackageType.weekly:
        return 'Weekly';
      case PackageType.lifetime:
        return 'Lifetime';
      case PackageType.custom:
      case PackageType.unknown:
        return package.storeProduct.title.isNotEmpty
            ? package.storeProduct.title
            : package.identifier;
    }
  }

  String _planCharge(Package package) {
    switch (package.packageType) {
      case PackageType.annual:
        return 'One charge a year';
      case PackageType.sixMonth:
        return 'One charge every 6 months';
      case PackageType.threeMonth:
        return 'One charge every 3 months';
      case PackageType.twoMonth:
        return 'One charge every 2 months';
      case PackageType.weekly:
        return 'One charge a week';
      case PackageType.lifetime:
        return 'One charge';
      case PackageType.monthly:
      case PackageType.custom:
      case PackageType.unknown:
        return 'One charge a month';
    }
  }

  Widget _unavailable(SimpleColors s) {
    final premium = ref.read(premiumProvider);
    final unconfigured = premium.status == PremiumStatus.unconfigured;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SimpleSection(
          title: 'Plans',
          note: unconfigured
              ? 'Store setup is not live in this build'
              : 'Plans could not be loaded',
        ),
        if (!unconfigured) ...[
          const SizedBox(height: 12),
          SimpleKey(
            label: _busy ? 'Retrying…' : 'Retry',
            busy: _busy,
            emphasis: true,
            onTap: _busy ? null : _retryOfferings,
          ),
        ],
        SimpleNote(
          text: unconfigured
              ? 'The tunnel keeps working for free. Purchases and '
                  'cross-platform codes turn on once the store products are '
                  'connected.'
              : 'Nothing was charged.',
        ),
      ],
    );
  }

  Widget _codeRow(SimpleColors s) {
    final premium = ref.read(premiumProvider);
    final canRedeem = premium.isConfigured && premiumRedeemUrl.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _code,
              enabled: canRedeem && !_busy,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              style: AppTextStyles.monoValue(color: s.ink, size: 15),
              decoration: InputDecoration(
                hintText:
                    canRedeem ? 'BULB-XXXX' : 'Codes are not live yet',
                hintStyle: AppTextStyles.monoValue(
                  color: s.inkFaint,
                  size: 15,
                ),
              ),
              onSubmitted: (_) => _redeem(),
            ),
          ),
          const SizedBox(width: 10),
          SimpleKey(
            label: canRedeem ? 'Redeem' : 'Soon',
            busy: _busy,
            onTap: canRedeem && !_busy ? _redeem : null,
          ),
        ],
      ),
    );
  }

  Widget _footerLink(String label, String url) {
    final mute = context.simple.inkFaint;
    return InkWell(
      onTap: () =>
          launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      // 14 px of vertical padding lifts the glyph box to a 44 px target (§4);
      // an underlined 12 px label is tappable but not reachable.
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        child: Text(
          label,
          style: AppTextStyles.body(color: mute, size: 12.5).copyWith(
            decoration: TextDecoration.underline,
            decorationColor: mute,
          ),
        ),
      ),
    );
  }
}
