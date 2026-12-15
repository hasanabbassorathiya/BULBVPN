import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_vless/flutter_vless.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bulbvpn/modules/core/log.dart';
import 'package:bulbvpn/modules/core/reality/reality_engine.dart';
import 'package:bulbvpn/modules/core/relay_memory.dart';
import 'package:bulbvpn/modules/core/relay_target.dart';
import 'package:bulbvpn/modules/core/softether_vpn.dart';
import 'package:bulbvpn/modules/core/vpn_service.dart';
import 'package:bulbvpn/core/utils/screen_security.dart';

enum ConnectionStatus {
  disconnected,
  loading,
  connecting,
  analyzing,
  connected,
  disconnecting,
  error,
  noInternet,
}

extension ConnectionStatusExtension on ConnectionStatus {
  int toInt() => index;
  static ConnectionStatus fromInt(int value) => ConnectionStatus.values[value];
}

/// Which engine is carrying the session. `none` covers idle and the moment
/// before an engine reports in.
enum TunnelProtocol {
  none,
  softEther,
  reality;

  String get label => switch (this) {
    TunnelProtocol.none => 'Automatic',
    TunnelProtocol.softEther => 'SoftEther',
    TunnelProtocol.reality => 'REALITY',
  };
}

class ConnectionState {
  /// App-level connection status (superset: adds loading/analyzing/error/noInternet).
  final ConnectionStatus status;

  /// Cumulative session bytes downloaded (fed to the throughput gauge).
  final int totalDownload;

  /// Cumulative session bytes uploaded. SoftEther exposes no upload counter,
  /// so [hasUpload] says whether this number is real for the current engine.
  final int totalUpload;
  final bool hasUpload;

  /// Engine that owns the live session.
  final TunnelProtocol protocol;

  /// Specific failure reason when status is error, e.g. "VPN profile not
  /// installed" or "REALITY not configured". Null when not in error.
  final String? errorDetail;

  const ConnectionState({
    this.status = ConnectionStatus.disconnected,
    this.totalDownload = 0,
    this.totalUpload = 0,
    this.hasUpload = false,
    this.protocol = TunnelProtocol.none,
    this.errorDetail,
  });

  ConnectionState copyWith({
    ConnectionStatus? status,
    int? totalDownload,
    int? totalUpload,
    bool? hasUpload,
    TunnelProtocol? protocol,
    String? errorDetail,
  }) {
    return ConnectionState(
      status: status ?? this.status,
      totalDownload: totalDownload ?? this.totalDownload,
      totalUpload: totalUpload ?? this.totalUpload,
      hasUpload: hasUpload ?? this.hasUpload,
      protocol: protocol ?? this.protocol,
      errorDetail: errorDetail ?? this.errorDetail,
    );
  }
}

final connectionStateProvider =
    StateNotifierProvider<ConnectionStateNotifier, ConnectionState>((ref) {
      return ConnectionStateNotifier(ref);
    });

class ConnectionStateNotifier extends StateNotifier<ConnectionState> {
  ConnectionStateNotifier(this._ref) : super(const ConnectionState()) {
    // no_screenshot persists FLAG_SECURE in SharedPreferences and re-applies
    // it on every activity attach. A previous session would therefore black
    // out the app even after the tunnel is gone. Start unsecured and let the
    // real status transitions below enable it only for a live tunnel.
    ScreenSecurity.disableScreenSecurity();
    _initVpnListeners();
  }

  final Ref _ref;
  static const String _connectionStatusKey = 'connection_status';
  final VpnService _vpnService = VpnService();

  StreamSubscription? _statusSub;
  Timer? _statsTimer;
  bool _holdEngineEvents = false;
  DateTime? _connectedAt;
  DateTime? _lastEngineCheck;
  int _engineMisses = 0;
  int _softEtherMisses = 0;
  bool _realityActive = false;
  int _realityMisses = 0;
  DateTime? _lastRealityCheck;

  /// The OS tunnel is already up. Ignore a stale `disconnected` replay
  /// from the engine while the UI catches up.
  void adoptLiveTunnel({required bool holdEngine}) {
    holdEngineEvents(holdEngine);
    if (!holdEngine) {
      state = state.copyWith(protocol: TunnelProtocol.softEther);
    }
    setConnected();
  }

  /// The REALITY engine owns the live session.
  ///
  /// The OpenVPN stream is held off for the same reason as SoftEther: its
  /// native service is idle, and a stale `disconnected` replay must not tear
  /// down a working tunnel. Statistics come from the REALITY status stream
  /// through [onRealityStatus] instead of the SoftEther/OpenVPN pollers.
  void adoptRealityTunnel() {
    _realityActive = true;
    _realityMisses = 0;
    _holdEngineEvents = false;
    _softEtherMisses = 0;
    _engineMisses = 0;
    _lastRealityCheck = null;
    state = state.copyWith(protocol: TunnelProtocol.reality);
    setConnected();
  }

  /// Called before the engine is stopped on purpose, so the teardown echo is
  /// not mistaken for a drop.
  void releaseRealityTunnel() {
    _realityActive = false;
    _realityMisses = 0;
    _lastRealityCheck = null;
    if (state.protocol == TunnelProtocol.reality) {
      state = state.copyWith(protocol: TunnelProtocol.none);
    }
  }

  /// Feed from the REALITY engine's native status stream.
  ///
  /// CONNECTED arrives once per second and carries cumulative traffic. A
  /// DISCONNECTED after the session was adopted means the service died or was
  /// stopped from its notification, which is a real drop.
  DateTime? _lastRealityStatsLogAt;

  void onRealityStatus(VlessStatus status) {
    if (!_realityActive) return;
    final now = DateTime.now();
    final lastLog = _lastRealityStatsLogAt;
    if (status.connectionState == VlessConnectionState.connected &&
        (lastLog == null ||
            now.difference(lastLog) >= const Duration(seconds: 10))) {
      _lastRealityStatsLogAt = now;
      Log().addLog(
        '[ConnectionStateNotifier] REALITY stats down=${status.download}B '
        'up=${status.upload}B (state down=${state.totalDownload}B)',
      );
    }
    switch (status.connectionState) {
      case VlessConnectionState.connected:
        _realityMisses = 0;
        if (status.download != state.totalDownload ||
            status.upload != state.totalUpload ||
            !state.hasUpload ||
            state.status != ConnectionStatus.connected) {
          state = state.copyWith(
            status: ConnectionStatus.connected,
            totalDownload: status.download,
            totalUpload: status.upload,
            hasUpload: true,
          );
        }
        break;
      case VlessConnectionState.disconnected:
        final adoptedAt = _connectedAt;
        if (adoptedAt != null &&
            DateTime.now().difference(adoptedAt).inSeconds < 3) {
          return;
        }
        Log().addLog(
          '[ConnectionStateNotifier] REALITY service reported disconnected',
        );
        unawaited(_dropRealitySession());
        break;
      case VlessConnectionState.connecting:
      case VlessConnectionState.disconnecting:
      case VlessConnectionState.unknown:
        // The native service recovers in place while the TUN stays installed;
        // the liveness check below decides whether it is really dead.
        break;
    }
  }

  /// While a SoftEther tunnel owns the session, ignore OpenVPN status events
  /// so a stray `disconnected` does not tear the UI back down.
  void holdEngineEvents(bool hold) {
    _holdEngineEvents = hold;
    _softEtherMisses = 0;
    if (hold) {
      _connectedAt = DateTime.now();
      _engineMisses = 0;
      if (state.protocol != TunnelProtocol.softEther) {
        state = state.copyWith(protocol: TunnelProtocol.softEther);
      }
    } else if (state.protocol == TunnelProtocol.softEther) {
      state = state.copyWith(protocol: TunnelProtocol.none);
    }
  }

  /// Names the engine that owns the live session without changing the hold
  /// flag. The Android SoftEther path claims its tunnel with `holdEngine`
  /// false, so [holdEngineEvents] left `protocol` at `none`; the data-plane
  /// watchdog skips a session with no protocol, and the status line fell back
  /// to "Checking your traffic…" once the first proof expired.
  void markActiveProtocol(TunnelProtocol protocol) {
    if (state.protocol != protocol) {
      state = state.copyWith(protocol: protocol);
    }
  }

  Future<void> _initVpnListeners() async {
    try {
      await _vpnService.initialize();
      Log().addLog('[ConnectionStateNotifier] VPN service initialized');
    } catch (e, stackTrace) {
      Log().addLog(
        '[ConnectionStateNotifier] ERROR initializing VPN service: $e',
      );
      debugPrint('[ConnectionStateNotifier] Stack trace: $stackTrace');
      try {
        FirebaseCrashlytics.instance.recordError(
          e,
          stackTrace,
          reason: 'ConnectionStateNotifier init',
          fatal: false,
        );
        FirebaseCrashlytics.instance.log('vpn init error: $e');
      } catch (_) {}
      setError();
      return;
    }

    // Event-driven status from openvpn_dart is gone: SoftEther and REALITY
    // report through their own channels (SoftEtherVpn.status poll and
    // RealityEngine.statuses), which the liveness tick below reconciles.
    _statusSub = null;

    // Poll cumulative traffic for the throughput gauge (engine reports totals only).
    // The same tick reconciles real tunnel liveness. A stale `connected` state
    // after the OS/VPN service died is the single worst failure mode for a VPN:
    // the orb says protected while traffic is already going out in the clear.
    _statsTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (!mounted) return;
      try {
        if (state.status == ConnectionStatus.connected) {
          if (_realityActive) {
            _realityMisses = await _reconcileRealityLiveness(_realityMisses);
            if (!mounted) return;
          } else if (_holdEngineEvents) {
            final tunnel = await SoftEtherVpn.status();
            if (!tunnel.isLive) {
              // carrierUp briefly drops during a handover while the native
              // service is still deciding whether to rebuild, and SoftEther
              // runs its own short reconnects. Six seconds lets both finish;
              // the native service still tears down a dead link at eight.
              _softEtherMisses += 1;
              if (_softEtherMisses >= 6 || tunnel.reason == 'revoked') {
                Log().addLog(
                  '[ConnectionStateNotifier] SoftEther tunnel dropped '
                  '(reason=${tunnel.reason.isEmpty ? 'unknown' : tunnel.reason}, '
                  'misses=$_softEtherMisses)',
                );
                _softEtherMisses = 0;
                _dropUnclean();
                return;
              }
            } else {
              _softEtherMisses = 0;
            }
          } else {
            _engineMisses = await _reconcileEngineLiveness(_engineMisses);
            if (!mounted) return;
          }
        }
        if (_realityActive) {
          // Byte counters arrive with the engine's one-second status pushes.
          return;
        }
        if (_holdEngineEvents) {
          final total = await SoftEtherVpn.bytesReceived();
          final sent = await SoftEtherVpn.bytesSent();
          if (total != state.totalDownload ||
              sent != state.totalUpload ||
              !state.hasUpload) {
            state = state.copyWith(
              totalDownload: total,
              totalUpload: sent,
              hasUpload: true,
            );
          }
        } else {
          await _vpnService.refreshTunnelStatistics();
          final live = state.status == ConnectionStatus.connected;
          final down = live ? _vpnService.totalDownload : state.totalDownload;
          final up = live ? _vpnService.totalUpload : 0;
          if (down != state.totalDownload ||
              up != state.totalUpload ||
              live != state.hasUpload) {
            state = state.copyWith(
              totalDownload: down,
              totalUpload: up,
              // The native snapshot carries both directions now, so a live
              // VPN Gate session can report an upload rate instead of a
              // hard-coded 0 Kbps.
              hasUpload: live,
            );
          }
        }
      } catch (e) {
        debugPrint(
          '[ConnectionStateNotifier] Error polling tunnel statistics: $e',
        );
      }
    });
  }

  /// Returns the number of consecutive liveness misses. Two misses (about
  /// 8 seconds) are required before dropping, so an engine that is briefly
  /// reconnecting does not flicker the UI back to disconnected.
  Future<int> _reconcileEngineLiveness(int misses) async {
    final now = DateTime.now();
    final connectedAt = _connectedAt;
    if (connectedAt != null && now.difference(connectedAt).inSeconds < 6) {
      return 0;
    }
    final last = _lastEngineCheck;
    if (last != null && now.difference(last).inSeconds < 4) {
      return misses;
    }
    _lastEngineCheck = now;
    final engine = await _vpnService.getStatus();
    final alive = engine == ConnectionStatus.connected;
    if (alive) return 0;
    final next = misses + 1;
    if (next < 2) return next;
    Log().addLog(
      '[ConnectionStateNotifier] Engine is ${engine.name} while UI says connected',
    );
    _dropUnclean();
    return 0;
  }

  /// REALITY liveness. The native service pushes a status every second, so a
  /// quiet stream is the first signal. Because the app can be frozen while
  /// the service keeps forwarding traffic, a quiet stream alone is not enough:
  /// the engine is asked to carry a real request through the tunnel first.
  /// `null` from the engine means "cannot tell" and never counts as a drop.
  Future<int> _reconcileRealityLiveness(int misses) async {
    final now = DateTime.now();
    final connectedAt = _connectedAt;
    if (connectedAt != null && now.difference(connectedAt).inSeconds < 8) {
      return 0;
    }
    final lastEvent = RealityEngine.instance.lastEventAt;
    if (lastEvent != null && now.difference(lastEvent).inSeconds < 6) {
      return 0;
    }
    final lastCheck = _lastRealityCheck;
    if (lastCheck != null && now.difference(lastCheck).inSeconds < 15) {
      return misses;
    }
    _lastRealityCheck = now;
    final probe = await RealityEngine.instance.probeTunnel(bulk: false);
    if (probe == null) return misses;
    if (probe.ok) return 0;
    final next = misses + 1;
    if (next < 2) return next;
    Log().addLog(
      '[ConnectionStateNotifier] REALITY tunnel is not reachable through its '
      'TUN; dropping the session',
    );
    await _dropRealitySession();
    return 0;
  }

  /// Penalises the relay that just failed before the UI drops, so the
  /// automatic reconnect prefers a different endpoint instead of redialling
  /// the same one. The prefs write is awaited: recovery starts ~2s later and
  /// must already see the failure.
  Future<void> _dropRealitySession() async {
    final host = RealityEngine.instance.activeRelay?.host ?? '';
    if (host.isNotEmpty) {
      await RelayMemory.recordProbes({host: false});
    }
    if (!mounted) return;
    _dropUnclean();
    await RealityEngine.instance.stop();
  }

  /// Clears every piece of state that claims a tunnel exists.
  void _dropUnclean() {
    releaseRealityTunnel();
    holdEngineEvents(false);
    _ref.read(connectedRelayProvider.notifier).state = null;
    _ref.read(softEtherHostProvider.notifier).state = null;
    _engineMisses = 0;
    _softEtherMisses = 0;
    _connectedAt = null;
    setDisconnected();
  }

  Future<void> _saveState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_connectionStatusKey, state.status.toInt());
      debugPrint(
        '[ConnectionStateNotifier] Saved connection state: ${state.status}',
      );
    } catch (e) {
      debugPrint('[ConnectionStateNotifier] Error saving connection state: $e');
    }
  }

  void setLoading() => _setStatus(ConnectionStatus.loading);
  void setConnecting() => _setStatus(ConnectionStatus.connecting);
  void setConnected() => _setStatus(ConnectionStatus.connected);
  void setDisconnected() => _setStatus(ConnectionStatus.disconnected);
  void setDisconnecting() => _setStatus(ConnectionStatus.disconnecting);
  void setError({String? detail}) => _setStatus(ConnectionStatus.error, detail: detail);
  void setNoInternet() => _setStatus(ConnectionStatus.noInternet);
  void setAnalyzing() => _setStatus(ConnectionStatus.analyzing);

  void _setStatus(ConnectionStatus status, {String? detail}) {
    if (status == ConnectionStatus.connected) {
      _connectedAt = DateTime.now();
      _engineMisses = 0;
      _softEtherMisses = 0;
    }
    final terminal =
        status == ConnectionStatus.disconnected ||
        status == ConnectionStatus.error ||
        status == ConnectionStatus.noInternet;
    if (terminal) {
      _connectedAt = null;
      _engineMisses = 0;
      _softEtherMisses = 0;
      _realityActive = false;
      _realityMisses = 0;
      _ref.read(connectedRelayProvider.notifier).state = null;
      _ref.read(softEtherHostProvider.notifier).state = null;
    }
    state = terminal
        ? state.copyWith(
            status: status,
            totalDownload: 0,
            totalUpload: 0,
            hasUpload: false,
            protocol: TunnelProtocol.none,
            errorDetail: detail,
          )
        : state.copyWith(status: status);
    _saveState();

    if (status == ConnectionStatus.connected) {
      ScreenSecurity.enableScreenSecurity();
    } else if (status == ConnectionStatus.disconnected ||
        status == ConnectionStatus.error ||
        status == ConnectionStatus.noInternet) {
      ScreenSecurity.disableScreenSecurity();
    }
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    _statsTimer?.cancel();
    _vpnService.dispose();
    super.dispose();
  }
}
