import 'dart:async';

import 'package:bulbvpn/modules/core/network_watch.dart';
import 'package:bulbvpn/services/ip_who_is.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'connection_state_provider.dart';
import 'exit_ip_provider.dart';

/// Rich geolocation for a public IP, sourced from https://ipwho.is/.
class PublicIpInfo {
  final String ip;
  final String country;
  final String countryCode;
  final String region;
  final String city;
  final String isp;
  final bool success;

  const PublicIpInfo({
    required this.ip,
    required this.country,
    required this.countryCode,
    required this.region,
    required this.city,
    required this.isp,
    required this.success,
  });

  factory PublicIpInfo.fromJson(Map<String, dynamic> json) {
    final ip = (json['ip'] as String?) ?? '';
    if (ip.isEmpty || json['success'] == false) {
      return const PublicIpInfo(
        ip: '',
        country: '',
        countryCode: '',
        region: '',
        city: '',
        isp: '',
        success: false,
      );
    }
    final Map<String, dynamic>? countryJson =
        json['country'] is Map<String, dynamic>
        ? (json['country'] as Map<String, dynamic>)
        : null;
    return PublicIpInfo(
      ip: ip,
      country: (json['country'] is String)
          ? (json['country'] as String)
          : (countryJson?['name'] as String? ?? ''),
      countryCode: (json['country_code'] as String?) ?? '',
      region: (json['region'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      isp:
          (json['connection'] is Map<String, dynamic> &&
              (json['connection'] as Map<String, dynamic>)['isp'] is String)
          ? ((json['connection'] as Map<String, dynamic>)['isp'] as String)
          : '',
      success: true,
    );
  }
}

/// The public IP before the tunnel ("BEFORE") and, once the tunnel is up,
/// the exit IP seen from inside it ("AFTER") — both enriched via ipwho.is.
class IpWhoState {
  final PublicIpInfo? before;
  final PublicIpInfo? after;

  const IpWhoState({this.before, this.after});

  IpWhoState copyWith({PublicIpInfo? before, PublicIpInfo? after}) {
    return IpWhoState(
      before: before ?? this.before,
      after: after ?? this.after,
    );
  }
}

class IpWhoNotifier extends StateNotifier<IpWhoState> {
  IpWhoNotifier(this._ref) : super(const IpWhoState()) {
    _ref.listen(connectionStateProvider, (previous, next) {
      final wasUp = previous?.status == ConnectionStatus.connected;
      final isUp = next.status == ConnectionStatus.connected;
      if (isUp && !wasUp) {
        _afterRetryTimer?.cancel();
        _afterRetryTimer = null;
        _fetchExit();
      } else if (wasUp && !isUp) {
        _afterRetryTimer?.cancel();
        _afterRetryTimer = null;
        state = IpWhoState(before: state.before);
        _fetch(replaceBefore: true);
      }
    });
    // A carrier handover (Wi-Fi ⇄ cellular) changes the BEFORE address while
    // the tunnel is down. Without this the screen kept the previous network's
    // IP until the app was restarted.
    _ref.listen(networkFingerprintProvider, (previous, next) {
      final changed =
          previous?.valueOrNull != null &&
          next.valueOrNull != null &&
          previous!.valueOrNull != next.valueOrNull;
      if (!changed) return;
      if (_ref.read(connectionStateProvider).status ==
          ConnectionStatus.connected) {
        // The tunnel drop handler refreshes once routing is back on the
        // carrier; asking now would trace the VPN exit, not the device.
        return;
      }
      _fetch(replaceBefore: true);
    });
    // Prime the BEFORE ip on app start (no tunnel yet).
    if (_ref.read(connectionStateProvider).status !=
        ConnectionStatus.connected) {
      _fetch(replaceBefore: true);
    }
  }

  static const _timeout = Duration(seconds: 8);

  // ipwho.is enforces a per-account rate limit (~1 successful request per
  // minute on the free tier; 429 with "retry after 60 seconds" otherwise).
  // Never call it more often than this, and fall back to the cached lookup.
  static const _minInterval = Duration(seconds: 60);
  DateTime _lastAttemptAt = DateTime.fromMillisecondsSinceEpoch(0);
  // Which address the last ipwho.is request was for ('before' or an exit IP).
  // The rate limit is per source address, so a lookup for a new exit IP (the
  // tunnel egress) does not share the BEFORE lookup's bucket and must not wait
  // out its minute window: the connected card showed only a bare country code
  // for up to a minute because of that wait.
  String? _lastAttemptTarget;
  PublicIpInfo? _lastGoodInfo;

  final Ref _ref;
  int _generation = 0;

  /// A lookup skipped for the rate-limit window with nothing cached left the
  /// home card on "IP not available yet" until the next network change or a
  /// restart, because only a state change ever asked again. This timer asks
  /// once more when the window opens.
  Timer? _retryTimer;

  /// A retry for the connected (AFTER) ipwho.is lookup. The first AFTER
  /// lookup runs once; when a slow relay makes that one request time out, the
  /// card stayed on the bare IP for the whole session.
  Timer? _afterRetryTimer;

  /// [force] is for the user-initiated refresh: it skips the rate-limit
  /// window instead of waiting up to a minute for the next allowed lookup.
  Future<void> refresh({
    bool before = false,
    bool after = false,
    bool force = false,
  }) {
    return _fetch(replaceAfter: after, replaceBefore: before, force: force);
  }

  void _scheduleRetry({required bool replaceBefore}) {
    if (_retryTimer != null) return;
    final wait = _minInterval - DateTime.now().difference(_lastAttemptAt);
    _retryTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      _retryTimer = null;
      if (!mounted) return;
      if (replaceBefore && state.before != null) return;
      unawaited(_fetch(replaceBefore: replaceBefore));
    });
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _afterRetryTimer?.cancel();
    _afterRetryTimer = null;
    super.dispose();
  }

  void _applyCached({required bool replaceBefore, required int gen}) {
    final cached = _lastGoodInfo;
    if (cached == null || gen != _generation || !replaceBefore) return;
    state = IpWhoState(before: cached, after: state.after);
    debugPrint(
      '[IpWho] rate-limited window; reused cached lookup ${cached.ip}',
    );
  }

  /// Looks up the tunnel exit address. The cached pre-tunnel record is never
  /// copied into AFTER — that made the connected screen repeat the Iranian IP.
  Future<void> _fetchExit({bool force = false, int retries = 2}) async {
    final gen = ++_generation;
    String? exitIp;
    for (var i = 0; i < 10; i++) {
      exitIp = _ref.read(exitIpProvider)?.ip;
      final before = state.before?.ip;
      if (exitIp != null && exitIp.isNotEmpty && exitIp != before) break;
      await Future<void>.delayed(const Duration(seconds: 1));
      if (gen != _generation) return;
      exitIp = null;
    }
    final ip = exitIp;
    if (ip == null || gen != _generation) return;

    final since = DateTime.now().difference(_lastAttemptAt);
    final sameTarget = _lastAttemptTarget == ip;
    if (!force && sameTarget && since < _minInterval) {
      final wait = _minInterval - since;
      debugPrint(
        '[IpWho] AFTER waits ${wait.inSeconds}s so the exit lookup is not the before IP',
      );
      await Future<void>.delayed(wait);
      if (gen != _generation) return;
    }
    _lastAttemptAt = DateTime.now();
    _lastAttemptTarget = ip;
    // A free relay can take several seconds for a cold DNS + TLS handshake.
    // One 8 s miss must not leave the connected card without city and ISP for
    // the rest of the session: try again twice, then retry after a short wait.
    for (var attempt = 0; attempt < 3; attempt++) {
      final info = await _attempt(ip: ip);
      if (gen != _generation) return;
      if (info != null && info.success && info.ip == ip) {
        state = state.copyWith(after: info);
        debugPrint(
          '[IpWho] AFTER resolved ${info.ip} (${info.countryCode}/${info.city})',
        );
        return;
      }
      if (_ref.read(connectionStateProvider).status !=
          ConnectionStatus.connected) {
        return;
      }
      if (attempt < 2) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (gen != _generation) return;
      }
    }
    if (retries <= 0) return;
    debugPrint('[IpWho] AFTER lookup missed; retrying after a short wait');
    _afterRetryTimer?.cancel();
    _afterRetryTimer = Timer(const Duration(seconds: 10), () {
      _afterRetryTimer = null;
      if (!mounted || gen != _generation) return;
      if (_ref.read(connectionStateProvider).status !=
          ConnectionStatus.connected) {
        return;
      }
      unawaited(_fetchExit(force: true, retries: retries - 1));
    });
  }

  Future<bool> _fetch({
    bool replaceBefore = false,
    bool replaceAfter = false,
    bool force = false,
  }) async {
    if (replaceAfter) {
      await _fetchExit(force: force);
      return state.after != null;
    }
    final gen = ++_generation;
    final since = DateTime.now().difference(_lastAttemptAt);
    if (!force && since < _minInterval) {
      _applyCached(replaceBefore: replaceBefore, gen: gen);
      if (_lastGoodInfo == null) _scheduleRetry(replaceBefore: replaceBefore);
      return replaceBefore && _lastGoodInfo != null;
    }
    _lastAttemptAt = DateTime.now();
    _lastAttemptTarget = 'before';
    for (var attempt = 0; attempt < 2; attempt++) {
      final info = await _attempt();
      if (info != null && gen == _generation) {
        _lastGoodInfo = info;
        state = IpWhoState(
          before: replaceBefore ? info : state.before,
          after: replaceAfter ? info : state.after,
        );
        debugPrint(
          '[IpWho] ${replaceAfter ? 'AFTER' : 'BEFORE'} resolved ${info.ip} (${info.countryCode}/${info.city})',
        );
        return true;
      }
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (gen != _generation) return false;
    }
    // Both attempts failed (possibly 429) — serve the cached lookup instead of
    // hammering the API; the next state change may retry after the interval.
    if (replaceBefore) {
      _applyCached(replaceBefore: true, gen: gen);
    }
    return false;
  }


  // Delegates the HTTP fetch to the testable IpWhoIsService.
  final _ipWhoIs = IpWhoIsService(timeout: _timeout);

  Future<PublicIpInfo?> _attempt({String? ip}) async {
    try {
      final info = await _ipWhoIs.fetch(ip: ip);
      if (!info.success) {
        // Could be a 429 or a parse failure; treat as no result.
        debugPrint('[IpWho] lookup failed or rate limited');
        return null;
      }
      return PublicIpInfo(
        ip: info.ip,
        country: info.country,
        countryCode: info.countryCode,
        region: info.region,
        city: info.city,
        isp: info.isp,
        success: true,
      );
    } catch (e) {
      debugPrint('[IpWho] lookup failed: $e');
    }
    return null;
  }
}

final ipWhoProvider = StateNotifierProvider<IpWhoNotifier, IpWhoState>((ref) {
  return IpWhoNotifier(ref);
});
