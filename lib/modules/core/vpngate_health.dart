import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bulbvpn/modules/core/log.dart';

/// One VPN Gate relay's last handshake measurement from the scheduled run.
///
/// The probe opens TLS to the relay with the same SNI the app dials, so an
/// entry is evidence that the relay answered the handshake SoftEther needs.
class VpnGateHealthEntry {
  const VpnGateHealthEntry({
    required this.ip,
    required this.ok,
    required this.ms,
    required this.port,
  });

  final String ip;
  final bool ok;
  final int ms;
  final int port;
}

/// Measured handshake health for the bundled VPN Gate relays.
///
/// Volunteer relays come and go while their CSV row stays published. On
/// 2026-12-12 a real probe of the bundled roster found 22 of 106 answering:
/// every other row costs a four-second timeout before the phone gives up on
/// it. The published file lets the catalog list the relays that answer first,
/// and the app's own per-network probe still decides every dial.
class VpnGateHealth {
  VpnGateHealth._(this.generatedAt, this.byIp);

  final DateTime generatedAt;
  final Map<String, VpnGateHealthEntry> byIp;

  static const schema = 1;

  /// The workflow publishes every three hours; 18 hours tolerates several
  /// missed runs without letting a day-old ranking steer a connection.
  static const maxAge = Duration(hours: 18);

  /// A sealed copy cannot refresh itself, and VPN Gate churns faster than the
  /// REALITY pool, so it is only a tie-breaker after this.
  static const bundledMaxAge = Duration(days: 7);

  static const _maxMs = 120000;

  /// True when the last run opened the tunnel handshake and the relay did not
  /// answer. A dead row costs a four-second timeout on every dial, so the
  /// catalog puts it last and the on-device sweep skips it.
  bool isDead(String ip) => byIp[ip]?.ok == false;

  /// Fastest measured handshake in milliseconds, or null when unmeasured.
  int? msFor(String ip) {
    final entry = byIp[ip];
    return entry != null && entry.ok ? entry.ms : null;
  }

  /// Listener the relay answered on. A relay that only answers on 992 must be
  /// dialled on 992: the 443 dial would fail on a carrier that filters HTTPS.
  int portFor(String ip) {
    final entry = byIp[ip];
    if (entry == null || !entry.ok) return 443;
    return entry.port > 0 && entry.port <= 65535 ? entry.port : 443;
  }

  bool get usable => DateTime.now().difference(generatedAt) < maxAge;

  bool get usableAsBundledPrior =>
      DateTime.now().difference(generatedAt) < bundledMaxAge;

  int get healthyCount => byIp.values.where((entry) => entry.ok).length;

  static VpnGateHealth? parse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['schema'] != schema) return null;
      final at = DateTime.tryParse(decoded['generated_at']?.toString() ?? '');
      if (at == null) return null;
      final probes = decoded['probes'];
      if (probes is! List) return null;
      final byIp = <String, VpnGateHealthEntry>{};
      for (final probe in probes) {
        if (probe is! Map) continue;
        final ip = probe['ip']?.toString().trim() ?? '';
        if (ip.isEmpty) continue;
        final ms = int.tryParse(probe['ms']?.toString() ?? '') ?? -1;
        if (ms < 0 || ms > _maxMs) continue;
        final port = int.tryParse(probe['port']?.toString() ?? '') ?? 0;
        if (port < 0 || port > 65535) continue;
        byIp[ip] = VpnGateHealthEntry(
          ip: ip,
          ok: probe['ok'] == true,
          ms: ms,
          port: port,
        );
      }
      if (byIp.isEmpty) return null;
      return VpnGateHealth._(at, byIp);
    } catch (_) {
      return null;
    }
  }

  /// Ranking adjustment for the catalog order; lower sorts first.
  ///
  /// A relay measured dead sits below one that was never measured (0), so a
  /// fresh roster entry still gets a chance. A relay that answered has a
  /// negative score, and fewer milliseconds means a lower score. Past
  /// [maxAge] only the dead verdict is believed, because a volunteer host
  /// can come back at any time.
  double? scoreFor(String ip) {
    final entry = byIp[ip];
    if (entry == null) return null;
    if (!entry.ok) return 45000;
    if (!usableAsBundledPrior) return null;
    if (!usable) return -1000;
    return -40000 - (6000 - entry.ms).clamp(0, 6000).toDouble();
  }

  /// Health is only used for addresses this build's catalog ships, so a
  /// tampered response cannot introduce a relay.
  Map<String, double> scoresFor(Iterable<String> ips) {
    final scores = <String, double>{};
    for (final ip in ips) {
      final score = scoreFor(ip);
      if (score != null) scores[ip] = score;
    }
    return scores;
  }
}

class VpnGateHealthStore {
  VpnGateHealthStore._();

  static const _cacheKey = 'bulb_vpngate_health_v1';
  static const _asset = 'data/vpngate_health.json';

  /// Same publishing pattern as the catalog itself: jsDelivr is usually
  /// reachable when raw.githubusercontent is not; raw is fresher.
  static const urls = <String>[
    // The active production branch: the relay-health cron writes this file
    // here. Measured 2027-01-02: answers 200; the main and titan-rebuild
    // pairs above it used to answer 404 (those branches carry no data/).
    'https://cdn.jsdelivr.net/gh/hasanabbassorathiya/BULBVPN@feat/bulbvpn-production-rebuild/data/vpngate_health.json',
    'https://raw.githubusercontent.com/hasanabbassorathiya/BULBVPN/feat/bulbvpn-production-rebuild/data/vpngate_health.json',
  ];

  static VpnGateHealth? _cached;
  static bool _cachedFromBundle = false;

  static Future<VpnGateHealth?> load() async {
    final cached = _cached;
    if (cached != null) {
      final fresh = _cachedFromBundle
          ? cached.usableAsBundledPrior
          : cached.usable;
      return fresh ? cached : null;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw != null && raw.isNotEmpty) {
        final health = VpnGateHealth.parse(raw);
        if (health != null && health.usable) {
          _cached = health;
          _cachedFromBundle = false;
          return health;
        }
      }
    } catch (_) {}
    try {
      final raw = await rootBundle.loadString(_asset);
      final health = VpnGateHealth.parse(raw);
      if (health != null && health.usableAsBundledPrior) {
        _cached = health;
        _cachedFromBundle = true;
        return health;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> refresh() async {
    for (final url in urls) {
      try {
        final response = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 6));
        if (response.statusCode != 200) continue;
        final health = VpnGateHealth.parse(response.body);
        if (health == null || !health.usable) {
          Log().addLog(
            '[VpnGateHealth] rejected payload from ${Uri.parse(url).host}',
          );
          continue;
        }
        _cached = health;
        _cachedFromBundle = false;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_cacheKey, response.body);
        Log().addLog(
          '[VpnGateHealth] ${health.healthyCount}/${health.byIp.length} '
          'answering via ${Uri.parse(url).host}',
        );
        return;
      } catch (_) {
        // A blocked host or a slow CDN must never fail the caller.
      }
    }
    Log().addLog('[VpnGateHealth] no usable measurements; catalog order kept');
  }

  @visibleForTesting
  static void resetCache() {
    _cached = null;
    _cachedFromBundle = false;
  }
}
