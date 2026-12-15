import 'dart:async';
import 'dart:io' show Platform;
import 'package:permission_handler/permission_handler.dart';
import 'package:bulbvpn/modules/core/log.dart';
import 'package:bulbvpn/modules/core/softether_vpn.dart';
import 'package:bulbvpn/modules/core/reality/reality_engine.dart';
import 'package:bulbvpn/shared/providers/connection_state_provider.dart'
    show ConnectionStatus;

/// Thin wrapper around the VPN engines. This service delegates connection
/// lifecycles to [SoftEtherVpn] and [RealityEngine], providing a unified
/// interface for permissions and health checks.
class VpnService {
  VpnService._internal();
  static final VpnService _instance = VpnService._internal();
  factory VpnService() => _instance;

  final Log _log = Log();
  bool _initialized = false;

  int _totalDownload = 0;
  int _totalUpload = 0;

  /// Cumulative session bytes; fed to the UI's throughput gauge.
  int get totalDownload => _totalDownload;
  int get totalUpload => _totalUpload;

  Future<void> initialize() async {
    if (_initialized) {
      _log.addLog('[VpnService] Already initialized');
      return;
    }
    _initialized = true;
    _log.addLog('[VpnService] Initialized system-wide VPN service');
  }

  Future<void> disconnect() async {
    if (!_initialized) {
      _log.addLog('[VpnService] Disconnect called but not initialized');
      return;
    }
    _log.addLog('[VpnService] Disconnecting all VPN engines...');
    await SoftEtherVpn.disconnect();
    await RealityEngine.instance.stop();
    _log.addLog('[VpnService] Disconnect call completed');
  }

  /// Creates the Apple VPN configuration.
  Future<bool> ensureAppleVpnProfile() async {
    if (!Platform.isIOS && !Platform.isMacOS) return true;
    if (!_initialized) {
      await initialize();
    }
    _log.addLog('[VpnService] Checking Apple VPN profile...');
    // SoftEther profile check logic moved to the controller/engine,
    // but we return true here as the permission request is now handled in RealityEngine
    // or via SoftEther's first connect.
    return true;
  }

  Future<bool> requestAndroidPermission() async {
    if (!Platform.isAndroid) return true;

    _log.addLog('[VpnService] Requesting Android VPN permission...');
    try {
      final granted = await RealityEngine.instance.ensurePermission();
      _log.addLog('[VpnService] Android permission result: $granted');
      return granted;
    } catch (e, stackTrace) {
      _log.addLog('[VpnService] ERROR requesting Android permission: $e');
      _log.addLog('[VpnService] Stack trace: $stackTrace');
      return false;
    }
  }

  Future<bool> requestNotificationPermission() async {
    if (!Platform.isAndroid) return true;

    _log.addLog('[VpnService] Requesting Android notification permission...');
    try {
      final status = await Permission.notification.status;
      if (status.isGranted) {
        _log.addLog('[VpnService] Notification permission already granted');
        return true;
      }
      final result = await Permission.notification.request();
      _log.addLog('[VpnService] Notification permission request result: $result');
      return result.isGranted;
    } catch (e, stackTrace) {
      _log.addLog('[VpnService] ERROR requesting notification permission: $e');
      _log.addLog('[VpnService] Stack trace: $stackTrace');
      return false;
    }
  }

  Future<bool> checkAndRequestPermissions() async {
    _log.addLog('[VpnService] Checking and requesting permissions...');
    final notifOk = await requestNotificationPermission();
    _log.addLog('[VpnService] notification permission: $notifOk');
    if (Platform.isAndroid) {
      final vpnOk = await requestAndroidPermission();
      _log.addLog('[VpnService] vpn permission: $vpnOk');
      return notifOk && vpnOk;
    }
    return notifOk;
  }

  Future<ConnectionStatus> getStatus() async {
    if (!_initialized) return ConnectionStatus.disconnected;

    if (RealityEngine.instance.isSessionActive) {
      return ConnectionStatus.connected;
    }

    final softEther = await SoftEtherVpn.status();
    if (softEther.isLive) {
      return ConnectionStatus.connected;
    }

    return ConnectionStatus.disconnected;
  }

  /// Reads cumulative session traffic and caches it for the UI gauge.
  ///
  /// Both directions come from the same native stats snapshot. REALITY does
  /// not read this path: its counters arrive on the engine's status stream.
  DateTime? _lastStatsLogAt;

  Future<void> refreshTunnelStatistics() async {
    try {
      final down = await SoftEtherVpn.bytesReceived();
      final up = await SoftEtherVpn.bytesSent();
      _totalDownload = down;
      _totalUpload = up;
      final now = DateTime.now();
      final last = _lastStatsLogAt;
      if (last == null || now.difference(last) >= const Duration(seconds: 15)) {
        _lastStatsLogAt = now;
        _log.addLog('[VpnService] tunnel counters down=${down}B up=${up}B');
      }
    } catch (e) {
      _log.addLog('[VpnService] refreshTunnelStatistics error: $e');
    }
  }

  void dispose() {
    _log.addLog('[VpnService] Disposing...');
    if (_initialized) {
      try {
        disconnect();
      } catch (_) {}
    }
    _initialized = false;
    _log.addLog('[VpnService] Disposed');
  }
}
