import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:bulbvpn/modules/core/log.dart';

import 'connection_state_provider.dart';

/// The public (exit) IP address as seen from inside the tunnel, plus the
/// ISO country code of the egress location when the lookup provides it.
class ExitIpInfo {
  final String ip;
  final String loc;

  const ExitIpInfo({required this.ip, this.loc = ''});
}

/// Fetches the exit IP right after the tunnel comes up and clears it as soon
/// as the connection drops. The lookup request itself travels through the
/// tunnel, so the returned address is the VPN egress address.
///
/// Freshly established tunnels take a moment for routing to settle, and the
/// pre-connect address is still reachable for a second or two. So the first
/// answer is only accepted when it differs from the device's pre-connect
/// address; otherwise the lookup keeps retrying with backoff until the tunnel
/// egress answers.
class ExitIpNotifier extends StateNotifier<ExitIpInfo?> {
  ExitIpNotifier(this._ref) : super(null) {
    _ref.listen(connectionStateProvider, (previous, next) {
      final status = next.status;
      final live =
          status == ConnectionStatus.connected ||
          status == ConnectionStatus.analyzing;
      if (live) {
        // Start as soon as the handshake is up (`analyzing`): the proof
        // probes and the exit lookup both cross the fresh tunnel, so racing
        // them lets the exit IP appear with the Connected claim instead of
        // seconds after it. One lookup per tunnel; the retry loop inside
        // refresh() already handles routing that is not ready yet.
        if (!_lookupStarted) {
          _lookupStarted = true;
          refresh();
        }
        return;
      }
      _lookupStarted = false;
      _generation++;
      state = null;
      // A connect in progress means the device is about to lose its own
      // address; remember it now so the exit lookup can tell "still the
      // device" from "now the tunnel".
      if (status != ConnectionStatus.disconnected) {
        unawaited(_captureBaseline());
      }
    });
    final status = _ref.read(connectionStateProvider).status;
    if (status == ConnectionStatus.connected ||
        status == ConnectionStatus.analyzing) {
      _lookupStarted = true;
      refresh();
    } else {
      unawaited(_captureBaseline());
    }
  }

  static const _urls = <String>[
    'https://ipwho.is/',
    'https://1.1.1.1/cdn-cgi/trace',
    'https://www.cloudflare.com/cdn-cgi/trace',
    'https://api.ipify.org?format=json',
  ];
  static const _timeout = Duration(seconds: 4);
  static const _window = Duration(seconds: 30);

  final Ref _ref;
  int _generation = 0;
  bool _lookupStarted = false;
  String? _baselineIp;

  Future<void> refresh() async {
    final gen = ++_generation;
    state = null;
    final deadline = DateTime.now().add(_window);
    var delay = const Duration(milliseconds: 500);
    while (gen == _generation && DateTime.now().isBefore(deadline)) {
      final info = await _attempt(gen);
      if (gen != _generation) return;
      if (info != null && _isTunnelIp(info.ip)) {
        state = info;
        Log().addLog('[ExitIp] resolved ${info.ip} (${info.loc})');
        debugPrint('[ExitIp] resolved ${info.ip} (${info.loc})');
        return;
      }
      await Future<void>.delayed(delay);
      if (gen != _generation) return;
      if (delay < const Duration(seconds: 4)) {
        delay = Duration(
          milliseconds: (delay.inMilliseconds * 2).clamp(500, 4000),
        );
      }
    }
    if (gen == _generation) {
      Log().addLog('[ExitIp] lookup failed after all retries');
      debugPrint('[ExitIp] lookup failed after all retries');
    }
  }

  bool _isTunnelIp(String ip) {
    if (ip.isEmpty) return false;
    final baseline = _baselineIp;
    if (baseline == null || baseline.isEmpty) return true;
    return ip != baseline;
  }

  /// Records the device's public address while the tunnel is down, so the
  /// post-connect lookup can reject an answer that is still the device.
  Future<void> _captureBaseline() async {
    final status = _ref.read(connectionStateProvider).status;
    // While `analyzing` the TUN is already up, so a lookup here answers with
    // the relay's exit address — not the device's. Recording that as the
    // baseline made the real exit address look like "still the device".
    if (status == ConnectionStatus.connected ||
        status == ConnectionStatus.analyzing) {
      return;
    }
    for (final url in _urls) {
      final info = await _readRaw(url);
      // The request started pre-tunnel but may answer after routing flips.
      // A post-connect answer is the tunnel itself, not the device, so it
      // must never become the baseline (that made every real answer look
      // like "still the device" and the row never converged).
      final now = _ref.read(connectionStateProvider).status;
      if (now == ConnectionStatus.connected ||
          now == ConnectionStatus.analyzing) {
        return;
      }
      if (info != null && info.ip.isNotEmpty) {
        // Keep the first pre-tunnel address; later answers may already be
        // the tunnel.
        _baselineIp ??= info.ip;
        debugPrint('[ExitIp] baseline ${info.ip}');
        return;
      }
    }
  }

  /// Queries every trace host at once. Serial lookups made a censored or
  /// slow resolver cost up to three timeouts before the first answer, and the
  /// exit IP is the user's only independent proof that the tunnel egresses
  /// where the UI says it does.
  Future<ExitIpInfo?> _attempt(int gen) async {
    if (gen != _generation) return null;
    // First tunnel-IP answer wins at once. Waiting for all hosts made a fast
    // answer sit behind every 4 s timeout. A device (pre-tunnel) answer does
    // not decide, because another host may already see the tunnel egress.
    final done = Completer<ExitIpInfo?>();
    var pending = _urls.length;
    ExitIpInfo? fallback;
    for (final url in _urls) {
      _read(url, gen).then(
        (info) {
          if (info != null && _isTunnelIp(info.ip)) {
            if (!done.isCompleted) done.complete(info);
          } else {
            fallback ??= info;
          }
          pending--;
          if (pending == 0 && !done.isCompleted) done.complete(fallback);
        },
        onError: (_) {
          pending--;
          if (pending == 0 && !done.isCompleted) done.complete(fallback);
        },
      );
    }
    final result = await done.future;
    if (gen != _generation) return null;
    return result;
  }

  Future<ExitIpInfo?> _read(String url, int gen) async {
    if (gen != _generation) return null;
    final info = await _readRaw(url);
    if (gen != _generation) return null;
    return info;
  }

  Future<ExitIpInfo?> _readRaw(String url) async {
    try {
      final res = await http.get(Uri.parse(url)).timeout(_timeout);
      if (res.statusCode != 200) return null;
      final body = res.body;
      String? ip;
      var loc = '';
      if (body.trimLeft().startsWith('{')) {
        final map = jsonDecode(body);
        if (map is Map) {
          ip = map['ip']?.toString();
          if (map['country_code'] is String) {
            loc = map['country_code'] as String;
          }
        }
      } else {
        final fields = <String, String>{};
        for (final line in const LineSplitter().convert(body)) {
          final i = line.indexOf('=');
          if (i > 0) fields[line.substring(0, i)] = line.substring(i + 1);
        }
        ip = fields['ip'];
        loc = fields['loc'] ?? '';
      }
      if (ip == null || ip.isEmpty) return null;
      return ExitIpInfo(ip: ip, loc: loc);
    } catch (_) {
      return null;
    }
  }
}

final exitIpProvider = StateNotifierProvider<ExitIpNotifier, ExitIpInfo?>((ref) {
  return ExitIpNotifier(ref);
});
