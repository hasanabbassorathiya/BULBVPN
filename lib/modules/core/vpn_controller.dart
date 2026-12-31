import 'dart:async';
import 'dart:convert';
import 'dart:io'
    show HttpClient, HttpHeaders, HttpStatus, Platform, SecureSocket;
import 'dart:math' show Random;

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bulbvpn/core/data/local/vpn_data/vpn_data.dart';
import 'package:bulbvpn/modules/core/vpn_service.dart';
import 'package:bulbvpn/shared/providers/connection_state_provider.dart';
import 'package:bulbvpn/shared/providers/exit_ip_provider.dart';
import 'package:bulbvpn/shared/providers/vpn_telemetry_provider.dart';
import 'package:bulbvpn/shared/providers/connect_trace_provider.dart';
import 'package:bulbvpn/shared/providers/data_proof_provider.dart';
import 'package:bulbvpn/shared/providers/flow_line_provider.dart';
import 'package:bulbvpn/shared/providers/group_provider.dart';
import 'package:bulbvpn/shared/providers/logs_provider.dart';
import 'package:bulbvpn/shared/services/app_review_service.dart';
import 'package:bulbvpn/shared/services/firebase_analytics_service.dart';
import 'package:bulbvpn/shared/services/vibration_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bulbvpn/modules/core/network.dart';
import 'package:bulbvpn/modules/core/log.dart';
import 'package:bulbvpn/modules/core/softether_vpn.dart';
import 'package:bulbvpn/modules/core/tunnel_proof.dart';
import 'package:bulbvpn/modules/core/data_plane_probe.dart';

import 'package:bulbvpn/modules/core/network_identity.dart';
import 'package:bulbvpn/modules/core/relay_memory.dart';
import 'package:bulbvpn/modules/core/android_dial_policy.dart';
import 'package:bulbvpn/modules/core/home_region.dart';
import 'package:bulbvpn/modules/core/protocol_preference.dart';
import 'package:bulbvpn/modules/core/reality/reality_engine.dart';
import 'package:bulbvpn/modules/core/reality/reality_health.dart';
import 'package:bulbvpn/modules/core/reality/reality_selection.dart';
import 'package:flutter_vless/flutter_vless.dart';
import 'package:bulbvpn/modules/core/reality/reality_relay.dart';
import 'package:bulbvpn/modules/core/reality/relay_vault.dart';
import 'package:bulbvpn/modules/core/relay_reachability.dart';
import 'package:bulbvpn/modules/core/vpngate_health.dart';
import 'package:bulbvpn/modules/core/relay_port_agility.dart';
import 'package:bulbvpn/modules/core/vpn_gate_candidates.dart';
import 'package:bulbvpn/modules/core/vpn_session_store.dart';
import 'package:bulbvpn/modules/core/relay_target.dart';
import 'package:bulbvpn/modules/core/split_tunnel.dart';
import 'package:bulbvpn/modules/core/session_liveness.dart';
import 'package:bulbvpn/modules/core/watchdog_policy.dart';
import 'package:bulbvpn/modules/core/tunnel_liveness.dart';
import 'package:bulbvpn/modules/main/application/server_ping_provider.dart';
import 'package:bulbvpn/modules/main/presentation/screens/main_screen.dart';
import 'package:bulbvpn/modules/monetization/premium.dart';

class VpnController {
  VpnController._internal();
  static final VpnController _instance = VpnController._internal();
  factory VpnController() => _instance;

  final Log _log = Log();
  final VpnService _vpnService = VpnService();
  final VibrationService _vibrationService = VibrationService();
  final FirebaseAnalyticsService _analyticsService = FirebaseAnalyticsService();

  ProviderContainer? _container;
  bool _initialized = false;

  String? _serverConfig;
  String _serverLabel = '';
  String? _serverHost;
  String? _serverIp;
  String _serverCountryCode = '';
  String _serverCountryName = '';
  String get selectedServerLabel => _serverLabel;

  void selectServerConfig(
    String config,
    String label, {
    String? hostName,
    String? ip,
    String countryCode = '',
    String countryName = '',
  }) {
    _serverConfig = config;
    _serverLabel = label;
    _serverHost = (hostName != null && hostName.isNotEmpty) ? hostName : null;
    _serverIp = (ip != null && ip.isNotEmpty) ? ip : null;
    _serverCountryCode = countryCode.trim().toUpperCase();
    _serverCountryName = countryName.trim();
    _log.addLog(
      '[VpnController] Selected server: $label host=${_serverHost ?? '-'} ip=${_serverIp ?? '-'} country=$_serverCountryCode',
    );
  }

  void clearServerConfig() {
    _serverConfig = null;
    _serverLabel = '';
    _serverHost = null;
    _serverIp = null;
    _serverCountryCode = '';
    _serverCountryName = '';
    _log.addLog('[VpnController] Server selection cleared (auto)');
  }

  bool get _strictSelection =>
      _serverIp != null || _serverHost != null || _serverConfig != null;

  VpnService get vpnService => _vpnService;

  // ---------------------------------------------------------------------------
  // Rotation tuning
  // ---------------------------------------------------------------------------
  /// Hard ceiling for one user-visible connect press. Without this, a picked
  /// country with dead relays could burn the whole press in one dial loop,
  /// leaving the orb on "Connecting" for minutes.
  static const _androidConnectBudget = Duration(seconds: 120);
  static const _appleConnectBudget = Duration(seconds: 55);

  Duration get _connectBudget => Platform.isIOS || Platform.isMacOS
      ? _appleConnectBudget
      : _androidConnectBudget;

  /// Relays swept in one TLS-probe wave once a shortlist proves censored.
  static const _sweepBatch = 20;

  /// SoftEther's TLS 443 preflight. A TCP connect is not evidence on
  /// carriers that complete the handshake and then drop the payload, so the
  /// probe performs a full TLS handshake with a mobile-tolerant ceiling.
  ///
  /// 3 s, not 1 s: on the 15 Dec phone test the proven RO relay needed more
  /// than one second for a full TLS handshake from Iran, so the 1 s probe
  /// marked it dead while the faster EE relay (which fails auth) passed.
  static const _softEtherProbeTimeout = Duration(seconds: 3);

  /// A connected SoftEther session is measured once with this request. The
  /// native engine reports CONNECTED as soon as the SSL session is up; a
  /// relay that forwards almost nothing still looks healthy until the user
  /// tries to load a page. The probe runs after the orb is already live.
  static const _throughputProbeUrl =
      'https://speed.cloudflare.com/__down?bytes=65536';
  static const _throughputProbeBytes = 16 * 1024;
  static const _throughputProbeDeadline = Duration(seconds: 6);
  static const _throughputHealthyBytes = 4 * 1024;

  /// Small lookups tried when the bulk host refuses through a community
  /// relay. A session can forward a 300-byte JSON answer while the 64 KiB
  /// download from one CDN host stalls, and the old gate threw that working
  /// tunnel away as if it carried nothing.
  static const _smallProbeUrls = <String>[
    'https://ipwho.is/',
    'https://1.1.1.1/cdn-cgi/trace',
    'https://www.cloudflare.com/cdn-cgi/trace',
  ];
  // 10 s: a cold TLS handshake through a lossy 400 ms link took 6.3 s on the
  // emulator while the exit lookup (which retries) proved the tunnel worked.
  // A 6 s proof deadline marked that relay dead and started a full redial.
  static const _smallProbeDeadline = Duration(seconds: 10);

  /// Steady-state proof that the session still carries traffic.
  ///
  /// Every engine reports "connected" from its handshake. A relay or carrier
  /// that black-holes the forwarding path afterwards leaves the orb green
  /// while nothing works, which is the failure users describe as "it works
  /// for a few minutes and then stops". Two missed probes (about 30s) drop
  /// the session so the normal recovery path redials a different relay.
  static const _watchdogInterval = Duration(seconds: 15);
  static const _watchdogProbeDeadline = Duration(seconds: 10);
  static const _watchdogMissesToDrop = 2;

  /// Down bytes received from the tunnel between two watchdog rounds prove
  /// the data plane is alive even when the HTTP probe misses. A working JP
  /// relay carried 10 MB down at 1.3-2.4 Mbps on 17 Dec while the probe
  /// missed twice, and the watchdog dropped the session.
  static const _watchdogAliveDownBytes = 8 * 1024;

  /// Direct-IP endpoints need no DNS, so a tunnel whose DNS forwarding broke
  /// is not declared dead while it still forwards packets. The second entry
  /// is only tried when the first fails, so it costs nothing on a healthy
  /// session and still catches a provider-specific block.
  static const _watchdogUrls = <String>[
    'https://1.1.1.1/cdn-cgi/trace',
    'https://api.ipify.org?format=json',
  ];

  /// The relay that reached CONNECTED on the iPhone (18 Oct 19:56Z).
  static const _lastSslKey = 'bulbvpn_last_ssl_v1';

  /// Legacy pre-REALITY key, removed on disconnect so stale picks cannot
  /// resurrect a dead relay class.
  static const _lastGoodKey = 'bulbvpn_last_good_server_v1';

  /// Bumped by stop/disconnect to cancel an in-flight rotation loop.
  int _rotationGeneration = 0;

  /// Guards against two connect loops (manual + auto-recovery) overlapping.
  bool _connectInFlight = false;

  /// A manual relay switch arrived while a dial was still unwinding. Run it
  /// as soon as the in-flight attempt returns instead of silently dropping the
  /// user's pick.
  bool _connectQueued = false;

  /// User pressed disconnect / stop. Recovery must never fight that.
  bool _manualDisconnect = false;

  /// True once a press got past the network/permission gates and actually
  /// dialled. A permission denial is not retryable; a failed dial is.
  bool _attemptedDial = false;

  /// REALITY/XHTTP dials started by the current attempt. Zero after a failed
  /// Android connect means the engine declined the job rather than the pool
  /// being dead — different causes, so they must not share one log line.
  int _realityDialsAttempted = 0;

  /// SoftEther dials in the running phase that ended by themselves, on a real
  /// handshake failure. A dial that this app's own timer cut is not counted:
  /// the engine was still working when the cap ended it, so scoring it as a
  /// failure would shorten the next cap until no dial could ever finish.
  int _softEtherHonestFailures = 0;

  /// Bounded automatic recovery after an unexpected tunnel drop. The first
  /// three attempts are fast; the rest slow down to five-minute probes so a
  /// carrier outage that lasts minutes does not leave the user unprotected
  /// for the rest of the day.
  static const _maxAutoReconnects = 10;
  int _autoReconnects = 0;
  Timer? _recoveryTimer;
  Timer? _connectBudgetTimer;
  int _recoveryGeneration = 0;
  bool _dropListenerAttached = false;
  final Random _recoveryJitter = Random();

  /// Watches the physical network beneath the tunnel. A handover invalidates
  /// every relay socket, so it must reset the recovery budget and force a
  /// redial instead of waiting for the old session to time out.
  Timer? _networkWatchTimer;
  Timer? _networkReconnectTimer;
  String? _networkFingerprint;
  int _networkRedialAttempts = 0;

  /// Reachability measured moments ago on the current network. Turning a
  /// three-second tap into a cached decision is the main Lantern fast-connect
  /// lesson: probe before the user asks, not after.
  final RelayReachability _reachability = RelayReachability();
  Timer? _warmTimer;
  bool _warming = false;
  Future<List<RelayTarget>>? _sweepInFlight;

  /// Relays already dialled in the current press. The first phase and the
  /// fallback used to pick from the same head of the plan, so a blocked plan
  /// spent the whole budget on one or two addresses.
  final Set<String> _softEtherTriedThisPress = <String>{};

  /// Relays the TLS sweep found alive in this press. They are appended to the
  /// plan so the fallback phase can dial them instead of the dead shortlist.
  final Map<String, RelayTarget> _softEtherSweepSurvivors = <String, RelayTarget>{};

  /// One automatic relay switch is allowed per connect press when the tunnel
  /// comes up but carries almost no data. It is consumed by the first switch
  /// so a slow fleet cannot loop the UI between relays.
  bool _slowSoftEtherRotationArmed = true;

  /// Armed while a tunnel is live. The timer's generation makes a stale tick
  /// from a previous session inert after a rotation or a manual stop.
  Timer? _watchdogTimer;
  int _watchdogGeneration = 0;
  bool _watchdogProbeInFlight = false;
  int _watchdogLastDown = 0;
  bool _watchdogHaveBaseline = false;
  final WatchdogPolicy _watchdogPolicy = WatchdogPolicy();

  DateTime? _connectDeadline;
  DateTime? _connectStartedAt;
  List<Candidate>? _freshCache;
  DateTime? _freshCandidatesAt;

  /// Native REALITY snapshots, forwarded to the connection notifier. These are
  /// the only live signal for that engine: it has no status polling channel.
  StreamSubscription? _realityStatusSub;

  /// Dials pressed per connect, where one dial is one relay at one ClientHello
  /// shape. Each is data-verified before adoption, so a censored or throttled
  /// endpoint costs one attempt and the loop moves on.
  ///
  /// REALITY/XHTTP is the only engine on Android, so the cap is set to let the
  /// health-checked pool be explored rather than to reserve budget for a
  /// fallback. On Iranian LTE the address and the packet shape fail
  /// independently, and a redial after a reset carries no penalty — Iran's
  /// whitelist study observed connections behaving identically immediately
  /// after a block was lifted ("no residual effects"). Fast failures (a TLS
  /// reset in a second or two) should not stop the pass while budget remains;
  /// the connect budget is the hard ceiling for slow dials.
  static const _maxRealityAttempts = 12;

  Future<void> initialize(ProviderContainer container) async {
    if (_initialized) return;
    _container = container;
    _attachDropListener(container);
    _realityStatusSub ??= RealityEngine.instance.statuses.listen((status) {
      _container
          ?.read(connectionStateProvider.notifier)
          .onRealityStatus(status);
    });
    if (Platform.isAndroid) {
      // One small JSON GET, off the connect path. It refreshes the bundled
      // first-run measurements; a failed fetch leaves the local order intact.
      unawaited(() async {
        await Future<void>.delayed(const Duration(seconds: 8));
        await RealityHealthStore.refresh();
      }());
    }
    _vibrationService.init();
    final now = DateTime.now();
    final offset = now.timeZoneOffset;
    _log.addLog(
      '[VpnController] Device region: locale=${HomeRegion.locale} '
      'tz=${HomeRegion.timezone} home=${HomeRegion.countryCode ?? 'unknown'}',
    );
    _log.addLog(
      '[VpnController] Timezone offset: ${offset.inMinutes / 60.0} hours',
    );
    try {
      await _vpnService.initialize();
      _initialized = true;
      if (Platform.isAndroid) {
        // A kill-switch TUN that outlived a failed dial or a killed process
        // shows "Not connected" while the whole phone has no internet. Lift
        // it on startup when no tunnel is up.
        await _releaseStaleLockdown();
      }
      await _primeNetworkWatcher();
      _log.addLog('[VpnController] VpnController initialized successfully');
    } catch (e, stackTrace) {
      _log.addLog('[VpnController] ERROR initializing: $e');
      try {
        FirebaseCrashlytics.instance.recordError(
          e,
          stackTrace,
          reason: 'VpnController initialize',
          fatal: false,
        );
      } catch (_) {}
      rethrow;
    }
  }

  /// Watches real state transitions. The notifier is the single source of
  /// truth; a `connected → disconnected` edge means the tunnel died without
  /// the user asking for it, so it is safe to recover.
  void _attachDropListener(ProviderContainer container) {
    if (_dropListenerAttached) return;
    _dropListenerAttached = true;
    container.listen<ConnectionState>(connectionStateProvider, (
      previous,
      next,
    ) {
      if (next.status == ConnectionStatus.connected) {
        _autoReconnects = 0;
        _recoveryGeneration++;
        _recoveryTimer?.cancel();
        _recoveryTimer = null;
        // Remember the live relay: the notifier clears connectedRelayProvider
        // when the engine reports a drop, before this listener sees the
        // disconnected edge, so a later read would find nothing to blame.
        _lastLiveRelay = container.read(connectedRelayProvider);
        // Traffic counters update the state object every second while the
        // status stays connected. Re-arming on those would restart the timer
        // forever and the watchdog would never fire.
        if (previous?.status != ConnectionStatus.connected) _armWatchdog();
        return;
      }
      if (next.status != ConnectionStatus.connecting &&
          next.status != ConnectionStatus.loading &&
          next.status != ConnectionStatus.analyzing) {
        _disarmWatchdog();
      }
      if (previous?.status == ConnectionStatus.connected &&
          next.status == ConnectionStatus.disconnected &&
          !_manualDisconnect) {
        _log.addLog(
          '[VpnController] Tunnel dropped unexpectedly; scheduling recovery',
        );
        unawaited(_blameDroppedRelay(container));
        _scheduleRecovery();
      }
    }, fireImmediately: false);
  }

  /// A connected→disconnected edge with no user action means the tunnel link
  /// died. Unless the native layer says the underlying network itself went
  /// away, the relay is the suspect: record the failure and forget its anchor
  /// so recovery does not spend its first dial on the relay that just dropped.
  RelayTarget? _lastLiveRelay;

  Future<void> _blameDroppedRelay(ProviderContainer container) async {
    final relay = container.read(connectedRelayProvider) ?? _lastLiveRelay;
    _lastLiveRelay = null;
    if (relay == null) return;
    final status = await SoftEtherVpn.status();
    final reason = status.reason;
    if (reason == 'network_lost' ||
        reason == 'network_changed' ||
        reason == 'user') {
      return;
    }
    final network = await _networkForMemory();
    _reachability.markDead(relayReachabilityKey(relay.dial, relay.port));
    await RelayMemory.recordDialFailure(relay.dial, network: network);
    await RelayMemory.forget(relay.dial, network: network, engine: 'softether');
    _log.addLog(
      '[VpnController] Relay ${relay.endpoint} dropped the tunnel '
      '(reason=${reason.isEmpty ? 'unknown' : reason}); '
      'recovery will not dial it first',
    );
  }

  void _armWatchdog() {
    _watchdogTimer?.cancel();
    _watchdogProbeInFlight = false;
    _watchdogLastDown = 0;
    _watchdogHaveBaseline = false;
    _watchdogPolicy.reset();
    final generation = ++_watchdogGeneration;
    _watchdogTimer = Timer.periodic(_watchdogInterval, (_) {
      unawaited(_watchdogTick(generation));
    });
    _log.addLog(
      '[VpnController] Data-plane watchdog armed '
      '(${_watchdogInterval.inSeconds}s)',
    );
  }

  void _disarmWatchdog() {
    _watchdogGeneration++;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    _watchdogProbeInFlight = false;
    _watchdogLastDown = 0;
    _watchdogHaveBaseline = false;
    _watchdogPolicy.reset();
    _container?.read(dataProofProvider.notifier).state = null;
  }

  static String _engineName(TunnelProtocol protocol) => switch (protocol) {
    TunnelProtocol.reality => 'reality',
    TunnelProtocol.softEther => 'softether',
    TunnelProtocol.none => 'unknown',
  };

  void _markDataProof(TunnelProtocol protocol, {int bytesPerSecond = 0}) {
    final container = _container;
    if (container == null) return;
    container.read(dataProofProvider.notifier).state = DataProofState(
      at: DateTime.now(),
      engine: _engineName(protocol),
      bytesPerSecond: bytesPerSecond,
    );
  }

  /// Re-checks the live data plane now. Android freezes a cached app's Dart
  /// timers, so a session that died while the app was in the background would
  /// otherwise keep its last "verified" state until the next periodic tick.
  void verifyConnectionNow() {
    final container = _container;
    if (container == null) return;
    if (container.read(connectionStateProvider).status !=
        ConnectionStatus.connected) {
      if (Platform.isAndroid) unawaited(_releaseStaleLockdown());
      return;
    }
    if (_watchdogGeneration == 0) {
      // A resume can reach here before the drop listener ever saw the
      // connected edge — an adopted or rehydrated tunnel. Arming instead of
      // returning keeps that session from holding a "verified" claim with
      // nothing left to verify it.
      _armWatchdog();
    }
    unawaited(_watchdogTick(_watchdogGeneration));
  }

  /// Lifts a kill-switch TUN that has no tunnel behind it. A block that stays
  /// up while the UI says "Not connected" cuts the phone off from the
  /// internet, and it also blocks the probes and TLS sweeps the next connect
  /// needs. A live tunnel or a recovery dial in flight is never touched.
  Future<void> _releaseStaleLockdown() async {
    if (!Platform.isAndroid) return;
    if (_connectInFlight || _recoveryTimer != null) return;
    final native = await SoftEtherVpn.status();
    if (native.running || !native.lockedDown) return;
    _log.addLog(
      '[VpnController] Releasing stale kill-switch block: no tunnel is up',
    );
    await SoftEtherVpn.releaseLockdown();
  }

  /// One liveness round. The probe is active on purpose: an idle tunnel
  /// legitimately carries zero bytes, so byte counters alone cannot tell a
  /// quiet session from a black-holed one.
  Future<void> _watchdogTick(int generation) async {
    if (generation != _watchdogGeneration || _watchdogProbeInFlight) return;
    final container = _container;
    if (container == null || _manualDisconnect || _connectInFlight) return;
    final state = container.read(connectionStateProvider);
    if (state.status != ConnectionStatus.connected ||
        state.protocol == TunnelProtocol.none) {
      return;
    }
    // In allow mode only the selected packages enter the tunnel, so this
    // app's own probe exits through the carrier and would always "pass".
    // Native liveness remains the only honest signal on that configuration.
    if (container.read(splitTunnelProvider).appliedMode == TunnelMode.allow) {
      return;
    }
    _watchdogProbeInFlight = true;
    try {
      // Down bytes received from the tunnel since the last round are proof of
      // forwarding too. Only DOWN counts: the device's own outbound packets
      // fill the UP counter even when the relay black-holes everything.
      final down = state.totalDownload;
      final downDelta = _watchdogHaveBaseline ? down - _watchdogLastDown : 0;
      _watchdogLastDown = down;
      _watchdogHaveBaseline = true;
      final probed = await _watchdogProbe(generation);
      if (generation != _watchdogGeneration) return;
      final carried = downDelta >= _watchdogAliveDownBytes;
      final ok = probed || carried;
      if (ok && !probed) {
        _log.addLog(
          '[VpnController] Data-plane probe missed, but the tunnel carried '
          '${downDelta ~/ 1024} KiB down since the last check; keeping it',
        );
      }
      final hadMisses = _watchdogPolicy.misses > 0;
      final wasVerified = _watchdogPolicy.verified;
      final drop = _watchdogPolicy.record(ok: ok);
      if (ok) {
        if (hadMisses) {
          _log.addLog('[VpnController] Data plane recovered after a miss');
        }
        if (!wasVerified) {
          _log.addLog(
            '[VpnController] Data plane verified through '
            '${container.read(connectedRelayProvider)?.endpoint ?? 'tunnel'}',
          );
        }
        _markDataProof(state.protocol);
        return;
      }
      _log.addLog(
        '[VpnController] Data-plane probe missed '
        '(${_watchdogPolicy.misses}/$_watchdogMissesToDrop) on '
        '${container.read(connectedRelayProvider)?.endpoint ?? 'unknown'}',
      );
      if (!drop) return;
      await _dropDeadTunnel(container, state);
    } finally {
      _watchdogProbeInFlight = false;
    }
  }

  /// Probes the data plane. A stale generation (rotation or stop) voids the
  /// result, so a probe racing a teardown cannot count as a miss.
  Future<bool> _watchdogProbe(int generation) async {
    final ok = await DataPlaneProbe.fallback(
      _watchdogUrls,
      _watchdogProbeDeadline,
    );
    if (generation != _watchdogGeneration) return true;
    return ok;
  }

  /// Penalises the relay, stops the owning engine, then clears every "up"
  /// flag. The resulting connected→disconnected edge makes the drop listener
  /// schedule the normal bounded recovery, so there is one redial path.
  Future<void> _dropDeadTunnel(
    ProviderContainer container,
    ConnectionState state,
  ) async {
    _disarmWatchdog();
    final relay = container.read(connectedRelayProvider);
    _log.addLog(
      '[VpnController] Tunnel ${relay?.endpoint ?? 'unknown'} stopped '
      'carrying data; dropping it for recovery',
    );
    if (relay != null) {
      final network = await _networkForMemory();
      final engine = switch (state.protocol) {
        TunnelProtocol.reality => 'reality',
        TunnelProtocol.softEther => 'softether',
        TunnelProtocol.none => 'unknown',
      };
      _reachability.markDead(relayReachabilityKey(relay.dial, relay.port));
      await RelayMemory.recordDialFailure(relay.dial, network: network);
      await RelayMemory.forget(relay.dial, network: network, engine: engine);
      await RelayMemory.recordEngineOutcome(engine, false, network: network);
    }
    if (state.protocol == TunnelProtocol.reality) {
      try {
        await RealityEngine.instance.stop();
      } catch (_) {}
    } else {
      try {
        await SoftEtherVpn.disconnect();
      } catch (_) {}
      try {
        await _vpnService.disconnect();
      } catch (_) {}
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastSslKey);
      await prefs.remove(_lastGoodKey);
    } catch (_) {}
    await _confirmRealityTunnelDown(state.protocol);
    await VpnSessionStore.clear();
    container.read(connectionStateProvider.notifier).holdEngineEvents(false);
    if (container.read(connectionStateProvider).status ==
        ConnectionStatus.connected) {
      container.read(connectionStateProvider.notifier).setDisconnected();
    }
  }

  /// An app that shows Disconnected while Android still shows a live VPN is
  /// the split-brain users describe as "the phone says connected, the app says
  /// no". The daemon lives in its own process, so name it in the connection
  /// log when a drop failed to release the interface instead of leaving the
  /// two authorities quietly contradicting each other.
  Future<void> _confirmRealityTunnelDown(TunnelProtocol protocol) async {
    if (protocol != TunnelProtocol.reality) return;
    if (!TunnelLiveness.realityTunnelStillHeld(await querySystemVpnState())) {
      return;
    }
    _log.addLog(
      '[VpnController] REALITY stop did not release the tunnel; '
      'Android still reports the daemon holding it',
    );
  }

  /// Reads native tunnel state without letting a transient platform-channel
  /// failure escape the recovery timer.
  Future<SoftEtherStatus> _softEtherStatusSafe() async {
    try {
      return await SoftEtherVpn.status();
    } catch (_) {
      return SoftEtherStatus.down;
    }
  }

  /// Bounded recovery. The first three attempts are quick (2s, 8s, 20s); the
  /// rest stretch out to five minutes with ±20% jitter. A multi-minute carrier
  /// outage must not end recovery for the day, and jitter keeps a fleet of
  /// phones from redialling the same relay in lockstep.
  void _scheduleRecovery() {
    if (_manualDisconnect || _connectInFlight) return;
    // A session that is up -- or still being judged -- is not a failure to
    // retry. Its own verdict schedules recovery if it turns out dead.
    final scheduled = _container;
    if (scheduled != null &&
        holdsLiveSession(scheduled.read(connectionStateProvider).status)) {
      return;
    }
    if (_autoReconnects >= _maxAutoReconnects) {
      _log.addLog('[VpnController] Recovery budget exhausted; staying down');
      return;
    }
    if (_recoveryTimer != null) return;
    final attempt = ++_autoReconnects;
    final base = switch (attempt) {
      1 => 2,
      2 => 8,
      3 => 20,
      4 => 45,
      5 => 90,
      6 => 180,
      _ => 300,
    };
    final seconds = (base * (0.8 + _recoveryJitter.nextDouble() * 0.4))
        .round()
        .clamp(1, 420);
    final generation = ++_recoveryGeneration;
    _recoveryTimer = Timer(Duration(seconds: seconds), () async {
      _recoveryTimer = null;
      if (generation != _recoveryGeneration || _manualDisconnect) return;
      final container = _container;
      if (container == null) return;
      final status = container.read(connectionStateProvider).status;
      if (holdsLiveSession(status) ||
          status == ConnectionStatus.connecting ||
          _connectInFlight) {
        return;
      }
      final tunnel = await _softEtherStatusSafe();
      if (tunnel.reason == 'revoked') {
        _log.addLog(
          '[VpnController] VPN was revoked by the system; not retrying',
        );
        return;
      }
      var online = true;
      try {
        online = await NetworkStatus.checkConnectivity();
      } catch (_) {
        // If the probe itself fails, attempt the reconnect rather than
        // silently burning the recovery budget.
      }
      if (!online) {
        _log.addLog('[VpnController] Recovery postponed: no network');
        // Being offline is not a failed reconnect attempt. Refund the slot and
        // check again shortly; otherwise a tunnel that drops in a lift loses
        // its entire recovery budget before the phone regains signal.
        _autoReconnects = (attempt - 1).clamp(0, _maxAutoReconnects);
        _recoveryTimer = Timer(const Duration(seconds: 5), () {
          _recoveryTimer = null;
          if (generation != _recoveryGeneration || _manualDisconnect) return;
          _scheduleRecovery();
        });
        return;
      }
      // Both probes above are awaits. A dial that came up while they ran owns
      // the answer, and redialling over it is the churn this timer exists to
      // avoid -- so the decision is re-taken immediately before acting.
      final nowStatus = container.read(connectionStateProvider).status;
      if (generation != _recoveryGeneration ||
          _connectInFlight ||
          holdsLiveSession(nowStatus) ||
          nowStatus == ConnectionStatus.connecting) {
        _log.addLog(
          '[VpnController] Recovery aborted: a session came up while deciding',
        );
        return;
      }
      _log.addLog(
        '[VpnController] Auto-reconnect $attempt/$_maxAutoReconnects',
      );
      await _connect(auto: true);
    });
  }

  String _subnet(String ip) {
    final parts = ip.split('.');
    if (parts.length < 3) return ip;
    return '${parts[0]}.${parts[1]}.${parts[2]}';
  }

  Future<void> _primeNetworkWatcher() async {
    _networkFingerprint = await NetworkIdentity.current(fresh: true);
    _adoptNetwork(_networkFingerprint!);
    _networkWatchTimer?.cancel();
    _networkWatchTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => unawaited(_pollNetworkIdentity()),
    );
  }

  /// Reachability is a property of the physical network. Every handover throws
  /// the table away, and a freshly discovered network is warmed before the
  /// user presses the orb.
  void _adoptNetwork(String network) {
    if (network == 'offline' || network == 'unknown') return;
    final changed = _reachability.network != network;
    _reachability.useNetwork(network);
    if (!changed) return;
    _scheduleWarmProbes(delay: const Duration(seconds: 1));
  }

  /// Warm probes stay small on purpose. They exist to give the first tap a
  /// measured relay, not to scan the catalog while the user is still on the
  /// home screen; a 160-relay sweep here used to saturate the carrier radio
  /// right when the user pressed connect.
  static const _warmProbeLimit = 3;

  /// Tops the reachability cache up while the user is still deciding.
  void _scheduleWarmProbes({Duration delay = Duration.zero}) {
    if (_manualDisconnect || _warmTimer != null) return;
    // Android never dials SoftEther, and this cache is only read by that
    // engine's paths, so a warm probe there spends carrier sockets to make a
    // list nothing will use.
    if (Platform.isAndroid) return;
    final network = _networkFingerprint;
    if (network == null || network == 'offline' || network == 'unknown') return;
    _warmTimer = Timer(delay, () {
      _warmTimer = null;
      unawaited(_warmRelayProbes());
    });
  }

  Future<void> _warmRelayProbes() async {
    final container = _container;
    final network = _networkFingerprint;
    if (container == null || _warming || _manualDisconnect) return;
    if (network == null || network == 'offline' || network == 'unknown') return;
    // A real dial always wins: probing in parallel competes for the same
    // carrier sockets and could delay the handshake that matters.
    final status = container.read(connectionStateProvider).status;
    if (_connectInFlight ||
        status == ConnectionStatus.connected ||
        status == ConnectionStatus.connecting ||
        status == ConnectionStatus.loading) {
      return;
    }
    _warming = true;
    try {
      final targets = await _softEtherTargets(container);
      if (network != _networkFingerprint) return;
      final cold = <RelayTarget>[];
      for (final target in targets) {
        if (cold.length >= _warmProbeLimit) break;
        if (_reachability.lookup(
              relayReachabilityKey(target.dial, target.port),
            ) !=
            null) {
          continue;
        }
        cold.add(target);
      }
      if (cold.isEmpty) return;
      final probes = await _probeSoftEther(cold, network: network);
      final alive = probes.where((probe) => probe.$1).length;
      _log.addLog(
        '[VpnController] Warm probe on ${network.split('|').first}: '
        '$alive/${cold.length} relays reachable',
      );
      // No sweep here. When this shortlist is dead the connect path still
      // sweeps, but it does so after a real dial has failed and while the
      // user is already waiting for a tunnel, not before they have asked.
    } finally {
      _warming = false;
    }
  }

  Future<String> _networkForMemory() async {
    final cached = _networkFingerprint;
    if (cached != null && cached != 'offline' && cached != 'unknown') {
      return cached;
    }
    final fresh = await NetworkIdentity.current(fresh: true);
    _networkFingerprint = fresh;
    return fresh;
  }

  static String? _wifiPart(String fingerprint) {
    for (final part in fingerprint.split('|')) {
      if (part.startsWith('wifi:')) return part;
    }
    return null;
  }

  /// A physical handover invalidates the relay socket even when the native
  /// session still claims to be connected. Reset the recovery budget for the
  /// new network and redial instead of waiting for a 30s read timeout.
  Future<void> _pollNetworkIdentity() async {
    final container = _container;
    if (container == null) return;
    final next = await NetworkIdentity.current(fresh: true);
    final previous = _networkFingerprint;
    if (next == 'unknown') return;
    if (previous == null || previous == next) {
      _networkFingerprint = next;
      _adoptNetwork(next);
      return;
    }
    _networkFingerprint = next;
    _adoptNetwork(next);
    // Losing every interface is a gap, not a handover. Keep it as the last
    // known value and act when a real network appears again.
    if (next == 'offline') return;
    // Mobile data appearing or disappearing while the same Wi-Fi carries the
    // traffic is not a handover; redialling would drop a healthy tunnel.
    final oldWifi = _wifiPart(previous);
    final newWifi = _wifiPart(next);
    if (oldWifi != null && newWifi != null && oldWifi == newWifi) {
      return;
    }
    // The user stopped the tunnel. A handover must not resurrect it.
    if (_manualDisconnect) return;
    final status = container.read(connectionStateProvider).status;
    _log.addLog(
      '[VpnController] Network changed: $previous -> $next '
      '(status=${status.name})',
    );
    final recovering = _autoReconnects > 0;
    _autoReconnects = 0;
    _recoveryGeneration++;
    _recoveryTimer?.cancel();
    _recoveryTimer = null;
    _networkReconnectTimer?.cancel();
    _networkRedialAttempts = 0;

    if (status == ConnectionStatus.connected) {
      _scheduleNetworkRedial();
      return;
    }
    if (status == ConnectionStatus.connecting ||
        status == ConnectionStatus.loading) {
      if (_connectInFlight) {
        _log.addLog('[VpnController] Aborting dial bound to the old network');
        _rotationGeneration++;
        _connectQueued = true;
        unawaited(RealityEngine.instance.stop());
        unawaited(SoftEtherVpn.disconnect());
        unawaited(_vpnService.disconnect());
      }
      return;
    }
    // The handover can arrive while a recovery timer is already pending (or
    // just after the tunnel dropped). That timer was cancelled above, so a
    // disconnected tunnel must be rescheduled on the new network.
    if (recovering && !_manualDisconnect && !_connectInFlight) {
      _scheduleRecovery();
    }
  }

  void _scheduleNetworkRedial({Duration delay = const Duration(seconds: 2)}) {
    if (_manualDisconnect) return;
    _networkReconnectTimer?.cancel();
    _networkReconnectTimer = Timer(delay, () async {
      _networkReconnectTimer = null;
      if (_manualDisconnect) return;
      final container = _container;
      if (container == null) return;
      if (container.read(connectionStateProvider).status !=
              ConnectionStatus.connected ||
          _connectInFlight) {
        return;
      }
      final online = await NetworkStatus.checkConnectivity();
      if (!online) {
        _log.addLog('[VpnController] New network has no internet yet; waiting');
        if (!_manualDisconnect &&
            container.read(connectionStateProvider).status ==
                ConnectionStatus.connected) {
          _scheduleNetworkRedial(delay: const Duration(seconds: 5));
        }
        return;
      }
      if (_networkRedialAttempts >= 3) {
        _log.addLog('[VpnController] Network redial budget exhausted');
        return;
      }
      final attempt = ++_networkRedialAttempts;
      _log.addLog(
        '[VpnController] Forcing a clean redial after network change '
        '(attempt $attempt)',
      );
      _rotationGeneration++;
      try {
        await RealityEngine.instance.stop();
      } catch (_) {}
      try {
        await SoftEtherVpn.disconnect();
      } catch (_) {}
      try {
        await _vpnService.disconnect();
      } catch (_) {}
      if (_manualDisconnect) return;
      container.read(connectionStateProvider.notifier).holdEngineEvents(false);
      container.read(connectionStateProvider.notifier).releaseRealityTunnel();
      container.read(connectedRelayProvider.notifier).state = null;
      container.read(softEtherHostProvider.notifier).state = null;
      container.read(connectionStateProvider.notifier).setDisconnected();
      _scheduleRecovery();
    });
  }

  Future<void> handleConnectionButton() async {
    final container = _container;
    if (container == null) {
      _log.addLog('[VpnController] Not ready');
      return;
    }
    final connectionState = container.read(connectionStateProvider);
    _log.addLog(
      '[VpnController] handleConnectionButton called, current status: ${connectionState.status}',
    );
    switch (connectionState.status) {
      case ConnectionStatus.connected:
        await _disconnect();
        return;
      case ConnectionStatus.loading:
      case ConnectionStatus.connecting:
      case ConnectionStatus.disconnecting:
        await _stopVpn();
        return;
      case ConnectionStatus.disconnected:
      case ConnectionStatus.error:
      case ConnectionStatus.noInternet:
        await _connect();
        return;
      default:
        _log.addLog(
          '[VpnController] Unknown status: ${connectionState.status}',
        );
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // Candidate plumbing
  // ---------------------------------------------------------------------------

  /// Decoded config for one candidate server, with inline `auth-user-pass`.
  Future<RelayTarget?> _readLastSsl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_lastSslKey);
      if (raw != null && raw.isNotEmpty) {
        if (raw.startsWith('{')) {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          final dial = map['dial']?.toString() ?? '';
          final sni = map['sni']?.toString() ?? '';
          if (dial.isNotEmpty && sni.isNotEmpty) {
            final port = (map['port'] as num?)?.toInt() ?? 443;
            return RelayTarget(
              dial: dial,
              sni: sni,
              port: port,
              countryCode: map['code']?.toString().toUpperCase() ?? '',
              countryName: map['name']?.toString() ?? '',
              source: 'last-good',
            );
          }
        } else if (raw.contains('|')) {
          // v1 format: dial|sni
          final parts = raw.split('|');
          if (parts[0].isNotEmpty && parts[1].isNotEmpty) {
            return RelayTarget(
              dial: parts[0],
              sni: parts[1],
              source: 'last-good',
            );
          }
        }
      }
    } catch (_) {}
    final session = await VpnSessionStore.read();
    final host = session?.host ?? '';
    if (host.isEmpty) return null;
    return RelayTarget(
      dial: host,
      // The label is "<COUNTRY> · <ip>"; it is not a hostname. Using it as SNI
      // sent a literal country name in the TLS handshake. Fall back to the IP
      // and let the catalog repair the real name when it is available.
      sni: host,
      countryCode: session?.countryCode.toUpperCase() ?? '',
      countryName: session?.countryName ?? '',
      source: 'last-good',
    );
  }

  Future<void> _saveLastSsl(RelayTarget target) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _lastSslKey,
        jsonEncode({
          'dial': target.dial,
          'sni': target.sni,
          'port': target.port,
          'code': target.countryCode.toUpperCase(),
          'name': target.countryName,
        }),
      );
    } catch (_) {}
  }

  /// Relays that completed a real SoftEther session on Iranian carriers.
  /// Only a fallback: measured relays always come first.
  static const List<RelayTarget> _provenRelays = [
    RelayTarget(
      dial: '219.100.37.105',
      sni: 'public-vpn-139.opengw.net',
      countryCode: 'JP',
      countryName: 'Japan',
      source: 'proven',
    ),
    RelayTarget(
      dial: '219.100.37.179',
      sni: 'public-vpn-187.opengw.net',
      countryCode: 'JP',
      countryName: 'Japan',
      source: 'proven',
    ),
  ];

  VpnServer? _findByHost(List<VpnServer> servers, String? host) {
    final wanted = (host ?? '').trim();
    if (wanted.isEmpty) return null;
    for (final server in servers) {
      if (server.hostName == wanted ||
          SoftEtherVpn.fqdn(server.hostName) == wanted ||
          server.ip == wanted) {
        return server;
      }
    }
    return null;
  }

  String? _remoteHostFromSelectedConfig() {
    final config = _serverConfig;
    if (config == null) return null;
    for (final line in const LineSplitter().convert(config)) {
      final match = RegExp(r'^\s*remote\s+(\S+)').firstMatch(line);
      if (match != null) return match.group(1);
    }
    return null;
  }

  RelayTarget? _targetFromServer(
    VpnServer server, {
    required String source,
    int? pingMs,
  }) {
    if (server.ip.isEmpty) return null;
    final sni = SoftEtherVpn.fqdn(server.hostName);
    return RelayTarget(
      dial: server.ip,
      sni: sni.isEmpty ? server.ip : sni,
      port: server.port,
      countryCode: server.countryShort.toUpperCase(),
      countryName: server.displayCountry,
      pingMs: pingMs ?? server.ping,
      source: source,
    );
  }

  /// Targets are ordered by what this device actually needs:
  ///
  /// * a picked server is tried first, then other relays in that country;
  /// * if every same-country SoftEther host is unreachable, proven / measured
  ///   SoftEther from other countries are appended as an escape hatch so the
  ///   orb does not hang on Connecting;
  /// * auto mode uses last-good, then the relays this phone measured fastest;
  /// * the hard-coded VPN Gate relays proven on Iranian carriers are only a
  ///   last resort in auto mode, never ahead of the measured list.
  Future<List<RelayTarget>> _softEtherTargets(
    ProviderContainer container,
  ) async {
    try {
      final servers = await container.read(serversProvider.future);
      final measured = container.read(serverPingProvider).byIp;
      final byIp = <String, VpnServer>{for (final s in servers) s.ip: s};
      final premium = container.read(premiumActiveProvider);
      final ordered = _rankRelays(servers, measured, premium: premium);
      final picked = <RelayTarget>[];
      final seen = <String>{};
      final perSubnet = <String, int>{};
      final subnetCap = premium ? 3 : 2;
      final autoCap = premium ? 10 : 8;

      bool add(
        RelayTarget? target, {
        bool dedupeSubnet = true,
        int? maxPerSubnet,
      }) {
        if (target == null || target.dial.isEmpty) return false;
        // Dedupe by listener: a relay remembered on 992 must not hide the
        // catalog entry for the same address on 443, which is the fallback
        // when the alternate listener dies.
        if (!seen.add(relayReachabilityKey(target.dial, target.port))) {
          return false;
        }
        if (dedupeSubnet) {
          final subnet = _subnet(target.dial);
          final count = perSubnet[subnet] ?? 0;
          if (count >= (maxPerSubnet ?? subnetCap)) return false;
          perSubnet[subnet] = count + 1;
        }
        picked.add(target);
        return true;
      }

      if (_strictSelection) {
        final selected = byIp[_serverIp] ?? _findByHost(servers, _serverHost);
        final dial =
            _serverIp ?? selected?.ip ?? _remoteHostFromSelectedConfig();
        final sni = SoftEtherVpn.fqdn(
          selected?.hostName ?? _serverHost ?? dial ?? '',
        );
        final code = (selected?.countryShort ?? _serverCountryCode)
            .toUpperCase();
        final name = selected?.displayCountry ?? _serverCountryName;
        if (dial != null && dial.isNotEmpty) {
          add(
            RelayTarget(
              dial: dial,
              sni: sni.isEmpty ? dial : sni,
              port: selected?.port ?? 443,
              countryCode: code,
              countryName: name,
              pingMs: selected?.ping ?? 0,
              source: 'selected',
            ),
            dedupeSubnet: false,
          );
        }
        if (code.length == 2) {
          for (final server in ordered) {
            if (server.countryShort.toUpperCase() != code) continue;
            final ping = measured[server.ip];
            add(
              _targetFromServer(
                server,
                source: 'same-country',
                pingMs: ping != null && ping.status == PingStatus.ok
                    ? ping.ms
                    : server.ping,
              ),
            );
            if (picked.length >= 5) break;
          }
        }
        // Country SoftEther can be entirely unreachable (Mac log 20 Oct:
        // SoftEther probe 0/5 for RU). Keep proven / measured SoftEther after the
        // country list so the TCP probe can still land a live tunnel. The
        // home screen shows the relay that actually connected.
        final beforeEscape = picked.length;
        for (final target in _provenRelays) {
          add(target, dedupeSubnet: false);
        }
        final measuredOk = ordered
            .where((s) => measured[s.ip]?.status == PingStatus.ok)
            .toList();
        for (final server in measuredOk) {
          if (code.length == 2 && server.countryShort.toUpperCase() == code) {
            continue;
          }
          final ping = measured[server.ip];
          add(
            _targetFromServer(
              server,
              source: 'escape',
              pingMs: ping != null && ping.status == PingStatus.ok
                  ? ping.ms
                  : server.ping,
            ),
          );
          if (picked.length >= autoCap) break;
        }
        _log.addLog(
          '[VpnController] SoftEther plan (picked $code): '
          '${picked.map((t) => '${t.countryCode}:${t.dial}/${t.source}').join(', ')}'
          '${picked.length > beforeEscape ? ' (includes escape)' : ''}',
        );
        return withSweepSurvivors(picked, _softEtherSweepSurvivors.values);
      }

      final network = await _networkForMemory();
      final networkRelay = await RelayMemory.recall(network: network);
      if (networkRelay != null) {
        final live = byIp[networkRelay.dial];
        final liveSni = live == null ? '' : SoftEtherVpn.fqdn(live.hostName);
        final added = add(
          networkRelay.copyWith(
            sni: liveSni.isEmpty ? networkRelay.sni : liveSni,
            countryCode: (live?.countryShort ?? networkRelay.countryCode)
                .toUpperCase(),
            countryName: live?.displayCountry ?? networkRelay.countryName,
          ),
          dedupeSubnet: false,
        );
        if (added) {
          _log.addLog(
            '[VpnController] Network-memory relay ${networkRelay.dial}',
          );
        }
      }

      final remembered = await _readLastSsl();
      if (remembered != null) {
        final live = byIp[remembered.dial];
        // A legacy record can contain an IP with no country metadata. It is
        // unverifiable: it may be a stale relay from another build, or an IP
        // that DNS pollution poisoned. Let the measured/proven list lead
        // instead of burning the first 30 s of every connection on it.
        final verifiable =
            live != null || remembered.countryCode.trim().isNotEmpty;
        if (!verifiable) {
          _log.addLog(
            '[VpnController] Ignoring unverified last-good relay '
            '${remembered.dial}; no catalog match and no country metadata',
          );
        } else {
          final liveSni = live == null ? '' : SoftEtherVpn.fqdn(live.hostName);
          add(
            remembered.copyWith(
              sni: liveSni.isEmpty ? remembered.sni : liveSni,
              countryCode: (live?.countryShort ?? remembered.countryCode)
                  .toUpperCase(),
              countryName: live?.displayCountry ?? remembered.countryName,
            ),
            dedupeSubnet: false,
          );
        }
      }

      // Relays that carried a verified SoftEther session on some network.
      // They lead the ping pool on purpose: a TLS round trip proves a host is
      // reachable, not that it will forward VPN traffic, which is exactly why
      // a phone can see 200 low-ping servers and still fail to connect.
      final provenSessions = await RelayMemory.provenRelays('softether');
      final provenDials = <String>{};
      for (final proven in provenSessions) {
        provenDials.add(proven.dial);
        if (picked.length >= autoCap) continue;
        final live = byIp[proven.dial];
        final liveSni = live == null ? '' : SoftEtherVpn.fqdn(live.hostName);
        add(
          proven.copyWith(
            sni: liveSni.isEmpty ? proven.sni : liveSni,
            countryCode: (live?.countryShort ?? proven.countryCode)
                .toUpperCase(),
            countryName: live?.displayCountry ?? proven.countryName,
          ),
          dedupeSubnet: false,
        );
      }

      final measuredOk = ordered
          .where((s) => measured[s.ip]?.status == PingStatus.ok)
          .toList();
      // On an Iran-home account a phone can see hundreds of low-ping servers
      // and still fail every dial: the network completes the TLS probe but
      // drops the VPN session. In that situation the two relays that have
      // actually carried sessions must be inside the first dial window, not
      // after eight ping-ranked endpoints. Other regions keep the old order
      // and their lowest-latency choice.
      final preferProven = HomeRegion.countryCode == 'IR' || measuredOk.isEmpty;
      if (preferProven) {
        for (final target in _provenRelays) {
          if (picked.length >= autoCap) break;
          provenDials.add(target.dial);
          add(target, dedupeSubnet: false);
        }
      }
      final pool = measuredOk.isNotEmpty ? measuredOk : ordered;
      for (final server in pool) {
        final ping = measured[server.ip];
        add(
          _targetFromServer(
            server,
            source: 'fastest',
            pingMs: ping != null && ping.status == PingStatus.ok
                ? ping.ms
                : server.ping,
          ),
        );
        if (picked.length >= autoCap) break;
      }

      // Last resort for filtered carriers. Never placed ahead of a measured
      // relay, so global users keep their lowest-latency choice.
      if (picked.isEmpty) {
        for (final target in _provenRelays) {
          add(target, dedupeSubnet: false);
        }
      }
      if (picked.isNotEmpty) {
        // Network memory and the global last-good stay at the head: they are
        // this network's strongest evidence. Everything else is ordered by
        // probe/dial history so a relay that just failed sinks instead of
        // being redialled first on every reconnect.
        final anchored = <RelayTarget>[];
        final scored = <RelayTarget>[];
        for (final target in picked) {
          if (target.source == 'network-memory' ||
              target.source == 'last-good') {
            anchored.add(target);
          } else {
            scored.add(target);
          }
        }
        final byHistory = await RelayMemory.orderByHistory(
          scored,
          network: network,
          proven: provenDials,
        );
        final plan = _foreignFirst([...anchored, ...byHistory]);
        final full = withSweepSurvivors(plan, _softEtherSweepSurvivors.values);
        _log.addLog(
          '[VpnController] SoftEther plan (auto, '
          '${premium ? 'premium' : 'free'}): '
          '${full.map((t) => '${t.countryCode}:${t.dial}').join(', ')}',
        );
        return full;
      }
    } catch (e) {
      _log.addLog('[VpnController] SoftEther target list failed: $e');
    }
    final hosts = await SoftEtherVpn.hosts();
    return withSweepSurvivors([
      for (final host in hosts)
        RelayTarget(dial: host, sni: host, source: 'fallback'),
    ], _softEtherSweepSurvivors.values);
  }

  /// Auto-connect ordering. Free keeps the plain measured-ping order; Premium
  /// also weighs spare capacity (speed per session, uptime) so the
  /// least-crowded relay wins when latency is close.
  List<VpnServer> _rankRelays(
    List<VpnServer> servers,
    Map<String, ServerPing> measured, {
    required bool premium,
  }) {
    final byPing = sortByMeasuredPing(servers, measured);
    if (!premium) return byPing;
    final tieBreak = <String, int>{
      for (var i = 0; i < byPing.length; i++) byPing[i].ip: i,
    };
    final ranked = List<VpnServer>.of(byPing);
    ranked.sort((a, b) {
      final score = _priorityScore(
        a,
        measured,
      ).compareTo(_priorityScore(b, measured));
      if (score != 0) return score;
      return (tieBreak[a.ip] ?? 0).compareTo(tieBreak[b.ip] ?? 0);
    });
    return ranked;
  }

  double _priorityScore(VpnServer server, Map<String, ServerPing> measured) {
    final probe = measured[server.ip];
    final ping = probe != null && probe.status == PingStatus.ok
        ? probe.ms.toDouble()
        : (server.ping > 0 ? server.ping.toDouble() : 300);
    final sessions = server.numVpnSessions <= 0 ? 1 : server.numVpnSessions;
    final speedMbps = server.speed <= 0 ? 0.0 : server.speed / (1024 * 1024);
    final uptimeDays = (server.uptime / 86400).clamp(0, 30).toDouble();
    return ping +
        sessions * 4 -
        speedMbps.clamp(0, 300) * 0.5 -
        uptimeDays * 0.5;
  }

  /// Region-locked services read the exit IP's country, so a plan that starts
  /// with a relay inside the device's own country gives them the same answer
  /// as no VPN. Foreign exits go first, but local ones stay in the list: when
  /// a carrier blocks every foreign relay, the local exit is still a tunnel.
  /// Relays this network already carried a session through come before ones
  /// that only answered a probe. A TLS handshake proves reachability, not
  /// that the relay will accept the VPN session (EE answered TLS and timed
  /// out at auth on the 15 Dec phone test while the proven RO relay worked).
  List<RelayTarget> _anchorFirst(
    List<RelayTarget> targets,
    Map<String, int> rtt,
  ) {
    // 'softether' is the source stamped on relays saved by _markRelayConnected
    // (RelayMemory.provenRelays), so it is the strongest session proof. The
    // hard-coded 'proven' relays are not anchors here: RelayMemory history
    // already promotes them while they work, and must be able to sink them
    // after a failure on this network instead of dialling them first again.
    const anchors = {'network-memory', 'last-good', 'softether'};
    int anchorRank(RelayTarget t) => anchors.contains(t.source) ? 0 : 1;
    final ordered = List<RelayTarget>.of(targets);
    ordered.sort((a, b) {
      final byAnchor = anchorRank(a).compareTo(anchorRank(b));
      if (byAnchor != 0) return byAnchor;
      return (rtt[a.dial] ?? 1 << 20).compareTo(rtt[b.dial] ?? 1 << 20);
    });
    return ordered;
  }

  List<RelayTarget> _foreignFirst(List<RelayTarget> targets) {
    if (HomeRegion.countryCode == null) return targets;
    final away = <RelayTarget>[];
    final home = <RelayTarget>[];
    for (final target in targets) {
      (HomeRegion.isHome(target.countryCode) ? home : away).add(target);
    }
    if (home.isEmpty || away.isEmpty) return targets;
    _log.addLog(
      '[VpnController] ${home.length} same-country exits moved behind '
      '${away.length} foreign exits',
    );
    return [...away, ...home];
  }

  /// Fetches the official/mirror VPN Gate list on demand. The published
  /// catalog can be hours stale and GitHub is blocked on some IR networks, so
  /// an all-dead probe result must be able to ask for a newer list.
  Future<List<Candidate>> _freshCandidates() async {
    final cached = _freshCache;
    final at = _freshCandidatesAt;
    if (cached != null && at != null) {
      final age = DateTime.now().difference(at);
      final ttl = cached.isEmpty
          ? const Duration(seconds: 30)
          : const Duration(seconds: 90);
      if (age < ttl) return cached;
    }
    final remaining = _budgetRemaining;
    if (remaining < const Duration(seconds: 12)) {
      final cached = await VpnGateCatalogCache.load();
      _freshCache = cached;
      _freshCandidatesAt = DateTime.now();
      _log.addLog(
        '[VpnController] Skipping catalog refresh; '
        '${remaining.inSeconds}s of connect budget left'
        '${cached.isEmpty ? '' : '; using ${cached.length} cached endpoints'}',
      );
      return cached;
    }
    _log.addLog('[VpnController] Refreshing VPN Gate catalog on-device');
    List<Candidate> fetched;
    try {
      fetched = await VpnGateCandidates.fetchAll(onLog: _log.addLog).timeout(
        const Duration(seconds: 12),
        onTimeout: () => const <Candidate>[],
      );
    } catch (_) {
      fetched = const [];
    }
    _freshCache = fetched;
    _freshCandidatesAt = DateTime.now();
    _log.addLog('[VpnController] Fresh catalog: ${fetched.length} endpoints');
    return fetched;
  }

  Duration get _budgetRemaining {
    final deadline = _connectDeadline;
    if (deadline == null) return _connectBudget;
    final remaining = deadline.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  /// Builds the full candidate list: last-good first, then the on-device
  /// catalog, then a network fetch when the catalog is empty.
  /// (official CSV, then mirror), then the UI-cached server list.
  Future<void> _connect({bool auto = false, bool slowRotation = false}) async {
    final container = _container;
    if (container == null) return;
    if (_connectInFlight) {
      if (!auto) {
        _connectQueued = true;
        _manualDisconnect = false;
        _log.addLog(
          '[VpnController] Relay change queued behind the active dial',
        );
      } else {
        _log.addLog('[VpnController] Connect already in flight; ignoring');
      }
      return;
    }
    if (!slowRotation) _slowSoftEtherRotationArmed = true;
    // The tried set spans one press: the slow rotation inside a press keeps
    // it so the next dial is a fresh relay, while a new press or a fresh
    // recovery attempt starts with every relay available again.
    if (!slowRotation) {
      _softEtherTriedThisPress.clear();
      _softEtherSweepSurvivors.clear();
    }
    _connectQueued = false;
    _connectInFlight = true;
    if (!auto) {
      _manualDisconnect = false;
      _autoReconnects = 0;
      _recoveryGeneration++;
      _recoveryTimer?.cancel();
      _recoveryTimer = null;
      // A manual press asks for the freshest list; a retry within one press
      // reuses the fetch so rotation does not spend the budget twice.
      _freshCache = null;
      _freshCandidatesAt = null;
    }
    // Never let the previous session's country survive a new dial.
    container.read(connectedRelayProvider.notifier).state = null;
    try {
      await _connectImpl();
    } catch (error, stack) {
      _log.addLog('[VpnController] Connect crashed: $error');
      try {
        container.read(connectionStateProvider.notifier).setError();
      } catch (_) {}
      try {
        await FirebaseCrashlytics.instance.recordError(
          error,
          stack,
          reason: 'VpnController connect',
          fatal: false,
        );
      } catch (_) {}
    } finally {
      _cancelConnectBudget();
      _connectInFlight = false;
    }
    if (_connectQueued) {
      _connectQueued = false;
      if (_manualDisconnect) {
        _log.addLog('[VpnController] Queued relay change dropped (stopped)');
        return;
      }
      _log.addLog('[VpnController] Running queued relay change');
      await _connect();
      return;
    }
    final status = container.read(connectionStateProvider).status;
    // The throughput probe is unawaited, so a dial can return with the session
    // still under first-byte judgement. That is a live tunnel, not a failed
    // attempt: the probe owns the verdict and redials through `_scheduleRecovery`
    // if it decides the session forwarded nothing.
    if (holdsLiveSession(status)) {
      _autoReconnects = 0;
      _recoveryGeneration++;
      _recoveryTimer?.cancel();
      _recoveryTimer = null;
      return;
    }
    // A failed manual press must keep trying too: the user asked for a tunnel.
    // A permission denial or a missing network returns before any dial and is
    // deliberately excluded, since retrying it would loop a system prompt.
    if (!_manualDisconnect && (_attemptedDial || auto)) {
      _scheduleRecovery();
    }
  }

  /// Starts the hard ceiling for this connect press. The candidate loops and
  /// native dials still have their own shorter watchdogs; this only exists so
  /// a chain of dead relays can never leave the UI on "Connecting".
  void _startConnectBudget() {
    _connectBudgetTimer?.cancel();
    _connectDeadline = DateTime.now().add(_connectBudget);
    _connectBudgetTimer = Timer(_connectBudget, () {
      unawaited(_abortConnectBudget());
    });
  }

  /// What the current press has been doing, published for the connect surface.
  /// Only values the dial actually reports are sent; nothing is simulated.
  void _publishTrace({
    String? engine,
    int? attempt,
    int? total,
    String? relay,
    bool verifying = false,
    bool clear = false,
  }) {
    final container = _container;
    if (container == null) return;
    final notifier = container.read(connectTraceProvider.notifier);
    if (clear) {
      notifier.state = null;
      return;
    }
    notifier.state = ConnectTraceState(
      engine: engine ?? '',
      attempt: attempt ?? 0,
      total: total ?? 0,
      relay: relay ?? '',
      verifying: verifying,
    );
  }

  int _connectElapsedSeconds() {
    final started = _connectStartedAt;
    if (started == null) return 0;
    return DateTime.now().difference(started).inSeconds;
  }

  void _cancelConnectBudget() {
    _connectBudgetTimer?.cancel();
    _connectBudgetTimer = null;
    _connectDeadline = null;
  }

  Future<void> _abortConnectBudget() async {
    final container = _container;
    _log.addLog(
      '[VpnController] Connect budget exhausted after '
      '${_connectBudget.inSeconds}s; aborting this attempt',
    );
    // Invalidate every in-flight loop before tearing the engine down so a
    // late native success cannot resurrect a session the user never got.
    _rotationGeneration++;
    // Not `_manualDisconnect = true`. That flag means "the user asked to be
    // off", and a stalled dial burning the budget is the opposite: they asked
    // for a tunnel. Setting it here disarmed every retry, the warm reconnect
    // and the watchdog for the rest of the session, so one dead relay in a
    // censored network ended the press until the user pressed again. Recovery
    // from here is bounded by `_maxAutoReconnects`.
    try {
      await _vpnService.disconnect();
    } catch (_) {}
    try {
      await SoftEtherVpn.disconnect();
    } catch (_) {}
    try {
      await RealityEngine.instance.stop();
    } catch (_) {}
    // The stalled dial is a drop, not a user stop, so the kill switch must not
    // wait for the next connect to close the gap.
    if (Platform.isAndroid && await SoftEtherVpn.engageLockdown()) {
      _log.addLog('[VpnController] Kill switch armed after stalled connect');
    }
    if (container == null) return;
    container.read(connectedRelayProvider.notifier).state = null;
    container.read(softEtherHostProvider.notifier).state = null;
    container.read(connectionStateProvider.notifier).setError();
  }

  Future<void> _connectImpl() async {
    final container = _container;
    if (container == null) return;
    final connectionNotifier = container.read(connectionStateProvider.notifier);
    final loggerNotifier = container.read(loggerStateProvider.notifier);
    _attemptedDial = false;
    _realityDialsAttempted = 0;
    _log.addLog('[VpnController] Starting connection process...');
    // The user asked for a tunnel. Any latency sweep still running from the
    // server sheet loses the radio to the handshake from here on.
    try {
      container.read(serverPingProvider.notifier).stopProbing();
    } catch (_) {}
    connectionNotifier.setLoading();
    loggerNotifier.setLoading();
    _vibrationService.vibrateHeartbeat();

    if (Platform.isAndroid) {
      // A kill-switch TUN from an earlier drop blocks the connectivity check,
      // every probe and every TLS sweep. Lift it before measuring the network;
      // the native service re-arms it if this attempt fails.
      await SoftEtherVpn.releaseLockdown();
    }

    final networkIsConnected = await NetworkStatus.checkConnectivity();
    if (!networkIsConnected) {
      _log.addLog('[VpnController] No internet connection');
      connectionNotifier.setNoInternet();
      _vibrationService.vibrateError();
      return;
    }

    // Profile install shows the system Allow dialog and must finish before any
    // candidate watchdog starts — otherwise a 10s timer cancels the prompt.
    if (Platform.isIOS || Platform.isMacOS) {
      final profile = await _vpnService.ensureAppleVpnProfile();
      _log.addLog('[VpnController] Apple VPN profile ready: $profile');
      if (!profile) {
        connectionNotifier.setError(
          detail: 'Allow the VPN prompt in Settings, then try again',
        );
        _vibrationService.vibrateError();
        return;
      }
    }

    if (Platform.isAndroid) {
      final ok = await _vpnService.checkAndRequestPermissions();
      _log.addLog('[VpnController] Permissions result: $ok');
      if (!ok) {
        _log.addLog('[VpnController] VPN/notification permission denied');
        try {
          await FirebaseCrashlytics.instance.recordError(
            'VPN permission denied',
            StackTrace.current,
            fatal: false,
          );
          await _analyticsService.logVpnFailed(
            ip: 'permission',
            ping: 0,
            rawStage: 'permission_denied',
            serverLabel: _serverLabel,
          );
        } catch (_) {}
        connectionNotifier.setError(
          detail: "Couldn't connect on this network. Try again.",
        );
        _vibrationService.vibrateError();
        return;
      }
    }

    // Android has two engines: VPN Gate (SoftEther) and REALITY/XHTTP. The
    // order follows what this network last proved, so a censored carrier that
    // throttles one protocol does not cost the user its whole budget. Apple
    // dials REALITY first, with the native SoftEther tunnel as the backup.
    _attemptedDial = true;
    _connectStartedAt = DateTime.now();
    _publishTrace(clear: true);
    _startConnectBudget();
    if (Platform.isMacOS) {
      // The macOS REALITY engine rejects the loopback SOCKS inbound with
      // INCOMPATIBLE_LOCAL_PROXY, and each of its ~12 retries burned seconds
      // before the SoftEther fallback. The native packet tunnel is the proven
      // macOS path, so dial SoftEther straight away and skip REALITY.
      _log.addLog(
        '[VpnController] macOS: skipping REALITY, dialling SoftEther',
      );
      if (await _tryAppleSoftEther(container, connectionNotifier)) {
        return;
      }
      // SoftEther failed: fall through to the terminal error below.
    } else if (Platform.isIOS) {
      // Try REALITY first on iOS — it's the censorship-resistant engine that
      // works when SoftEther is blocked by the carrier.
      if (await _tryReality(container, connectionNotifier)) {
        return;
      }
      if (_manualDisconnect || _connectQueued) return;
      if (await _tryAppleSoftEther(container, connectionNotifier)) {
        return;
      }
      // Both engines failed: fall through to the terminal error below.
    }
    if (Platform.isAndroid) {
      // VPN Gate is the path that carried real bytes on Iranian carriers, so
      // it goes first unless this network already proved it throttles it. The
      // phase is bounded (2 dials / 38s) so a blocked network still leaves
      // REALITY its handshake and data gate.
      final network = await _networkForMemory();
      final softEtherStreak = await RelayMemory.engineFailureStreak(
        'softether',
        network: network,
      );
      final realityStreak = await RelayMemory.engineFailureStreak(
        'reality',
        network: network,
      );
      // The Protocol setting on the settings screen is a promise, not a hint.
      // It was never read here, so pinning REALITY (or VPN Gate) still dialled
      // the other engine first. A pinned engine is the only one dialled.
      final preferred = await ProtocolPreferenceStore.load();
      final pinnedReality = preferred == PreferredProtocol.reality;
      final pinnedSoftEther = preferred == PreferredProtocol.softether;
      final policy = AndroidDialPolicy.decide(
        importedProfile: _serverConfig != null,
        // A pinned SoftEther ignores the network streak: the user asked for
        // this engine, so it must get its full dial window instead of being
        // skipped by the automatic order.
        softEtherStreak: pinnedSoftEther ? 0 : softEtherStreak,
        realityStreak: realityStreak,
        remaining: _budgetRemaining,
      );
      final softEtherFirst = pinnedReality
          ? false
          : pinnedSoftEther
          ? policy.softEtherDials > 0
          : policy.softEtherFirst;
      final realityAllowed =
          !pinnedSoftEther && (pinnedReality || policy.realityAllowed);
      if (!pinnedSoftEther && !policy.realityAllowed) {
        _log.addLog(
          '[VpnController] REALITY skipped: failed $realityStreak times on '
          'this network; the budget goes to SoftEther',
        );
      }
      _log.addLog(
        '[VpnController] Android dial order: '
        '${softEtherFirst ? 'SoftEther -> REALITY' : 'REALITY -> SoftEther'} '
        '(softether streak=$softEtherStreak, reality streak=$realityStreak, '
        'softether phase=${policy.softEtherPhase.inSeconds}s/'
        '${policy.softEtherDials} dials, imported=${_serverConfig != null}, '
        'preferred=${preferred.label})',
      );
      // A stopped/queued press is a user action, not a failure.
      if (_manualDisconnect || _connectQueued) return;
      // A dropped SoftEther tunnel can leave the process pinned to its dead
      // VPN network; every probe and dial from here would then time out and
      // the TLS sweep would report 0 relays alive until an app restart.
      await SoftEtherVpn.clearProcessBinding();
      // One TUN only: a REALITY session from an earlier press must be gone
      // before the native SoftEther service installs its own interface.
      try {
        await RealityEngine.instance.stop();
      } catch (_) {}

      if (softEtherFirst) {
        if (await _tryAppleSoftEther(
          container,
          connectionNotifier,
          maxDials: policy.softEtherDials,
          phaseBudget: policy.softEtherPhase,
          dialTimeout: policy.softEtherDialTimeout,
        )) {
          return;
        }
        if (_manualDisconnect || _connectQueued) return;
        await _recordSoftEtherPhaseOutcome(network);
        // Drop the failed phase's TUN before the next engine installs its own.
        try {
          await SoftEtherVpn.disconnect(reason: 'fallback');
        } catch (_) {}
        // A dial that failed honestly may have armed the kill-switch TUN. It
        // would block REALITY's own data probes, so lift it before handing
        // over; the next drop re-arms it.
        await SoftEtherVpn.releaseLockdown();
        if (_budgetRemaining <
            RealityEngine.connectTimeout + RealityEngine.tunnelProbeTimeout) {
          _log.addLog(
            '[VpnController] SoftEther spent the budget; no time left for a '
            'REALITY handshake and its data gate',
          );
          if (Platform.isAndroid && await SoftEtherVpn.engageLockdown()) {
            _log.addLog('[VpnController] Kill switch armed after failed connect');
          }
          connectionNotifier.setError(
            detail: "Couldn't connect on this network. Try again.",
          );
          _vibrationService.vibrateError();
          return;
        }
      }

      if (realityAllowed &&
          await _tryReality(container, connectionNotifier,
              reserveForFallback: pinnedReality
                  ? Duration.zero
                  : const Duration(seconds: 30))) {
        return;
      }
      if (_manualDisconnect || _connectQueued) return;

      final fallback = AndroidDialPolicy.fallback(
        importedProfile: _serverConfig != null,
        softEtherStreak: softEtherStreak,
        remaining: _budgetRemaining,
      );
      if (!pinnedReality && fallback.softEtherDials > 0) {
        // REALITY failed (or SoftEther's first phase was cut by our timer):
        // give VPN Gate the rest of the budget.
        await SoftEtherVpn.releaseLockdown();
        if (await _tryAppleSoftEther(
          container,
          connectionNotifier,
          maxDials: fallback.softEtherDials,
          phaseBudget: fallback.softEtherPhase,
          dialTimeout: fallback.softEtherDialTimeout,
        )) {
          return;
        }
        if (_manualDisconnect || _connectQueued) return;
        await _recordSoftEtherPhaseOutcome(network);
        try {
          await SoftEtherVpn.disconnect(reason: 'cleanup');
        } catch (_) {}
      }

      if (Platform.isAndroid && await SoftEtherVpn.engageLockdown()) {
        _log.addLog('[VpnController] Kill switch armed after failed connect');
      }
      _log.addLog(
        _realityDialsAttempted == 0
            ? '[VpnController] No tunnel on Android: SoftEther and '
                  'REALITY/XHTTP dialled nothing'
            : '[VpnController] No tunnel on Android: SoftEther plus '
                  '$_realityDialsAttempted REALITY/XHTTP candidates; none '
                  'moved data',
      );
      try {
        await _analyticsService.logVpnFailed(
          ip: _realityDialsAttempted == 0
              ? 'softether_only'
              : 'softether_and_reality_exhausted',
          ping: _realityDialsAttempted,
          rawStage: 'softether_then_reality',
          serverLabel: _serverLabel,
        );
      } catch (_) {}
      connectionNotifier.setError(
        detail: "Couldn't connect on this network. Try again.",
      );
      _vibrationService.vibrateError();
      return;
    }

    if (Platform.isWindows) {
      final ok = await VlessPlatform.instance.requestPermission();
      _log.addLog('[VpnController] Windows permission result: $ok');
      if (!ok) {
        _log.addLog('[VpnController] Windows VPN permission denied');
        connectionNotifier.setError(
          detail: 'VPN permission was denied. Allow it in system settings.',
        );
        _vibrationService.vibrateError();
        return;
      }
      if (await _tryReality(container, connectionNotifier)) return;
      _log.addLog(
        '[VpnController] No tunnel on Windows: REALITY/XHTTP dialled '
        '$_realityDialsAttempted candidates and none moved data',
      );
      connectionNotifier.setError(
        detail: "Couldn't connect on this network. Try again.",
      );
      _vibrationService.vibrateError();
      return;
    }

    // REALITY could not carry this network. On Apple the SoftEther dial above
    // had its chance; there is no third engine to fall back to (OpenVPN is
    // removed — its AGPL-3.0 license cannot ship in this app).
    if (_manualDisconnect) {
      _log.addLog('[VpnController] Connect cancelled by user');
      return;
    }
    if (_connectQueued) {
      _log.addLog('[VpnController] Connect superseded by a queued relay');
      return;
    }
    _log.addLog('[VpnController] No working path on this network');
    connectionNotifier.setError(
      detail: "Couldn't connect on this network. Try again.",
    );
    _vibrationService.vibrateError();
    try {
      await _analyticsService.logVpnFailed(
        ip: 'no_engine',
        ping: 0,
        rawStage: 'all_engines_failed',
        serverLabel: _serverLabel,
      );
    } catch (_) {}
  }

  /// Publishes the relay that actually carries the session. The UI reads this
  /// object only; it must never infer the country from the picker.
  Future<void> _markRelayConnected(
    ProviderContainer container,
    ConnectionStateNotifier connectionNotifier,
    RelayTarget target, {
    required bool holdEngine,
  }) async {
    container.read(connectedRelayProvider.notifier).state = target;
    container.read(softEtherHostProvider.notifier).state =
        '${target.displayName} · ${target.dial}';
    await VpnSessionStore.save(
      label: target.label,
      host: target.dial,
      countryCode: target.countryCode,
      countryName: target.countryName,
    );
    await _saveLastSsl(target);
    _reachability.markAlive(relayReachabilityKey(target.dial, target.port));
    await RelayMemory.remember(target, network: await _networkForMemory());
    if (HomeRegion.isHome(target.countryCode)) {
      _log.addLog(
        '[VpnController] Exit ${target.dial} is in the device home country '
        '(${HomeRegion.countryCode}); region-locked services will still see it',
      );
    }
    connectionNotifier.holdEngineEvents(holdEngine);
    // A completed handshake is not a working tunnel. Hold the claim at
    // "checking the first byte" until `_verifyTunnelThroughput` has judged it,
    // so a relay that accepts a connection and forwards nothing cannot show
    // Connected. Both callers follow this with the probe.
    connectionNotifier.setAnalyzing();
  }

  /// Moves a session from the handshake claim to Connected once the tunnel has
  /// been judged, and only then publishes the press as connected.
  ///
  /// `holdEngine` is the flag the engine stream is left with: the Apple path
  /// holds events while the claim is unproven and releases them as soon as
  /// the session is real, so a later drop is still heard.
  Future<void> _claimTunnelUp(
    ConnectionStateNotifier connectionNotifier,
    ProviderContainer container,
    String engine, {
    required bool holdEngine,
  }) async {
    connectionNotifier.holdEngineEvents(holdEngine);
    if (engine == 'softether') {
      connectionNotifier.markActiveProtocol(TunnelProtocol.softEther);
    }
    if (container.read(connectionStateProvider).status ==
        ConnectionStatus.analyzing) {
      connectionNotifier.setConnected();
      _log.addLog(
        '[VpnController] Connected in ${_connectElapsedSeconds()}s via $engine',
      );
    }
    _publishTrace(clear: true);
    final dial = container.read(connectedRelayProvider)?.dial ?? '';
    try {
      await _analyticsService.logVpnConnected(
        engine,
        dial,
        _connectElapsedSeconds(),
      );
    } catch (_) {}
    // A completed session is the signal that earns a store-review prompt.
    unawaited(AppReviewService().noteSession());
  }

  /// SoftEther TLS reachability sweep: asks which targets in [targets] are
  /// actually reachable on this network before the Apple dial loop tries
  /// them, reusing remembered verdicts when they are still fresh.
  Future<List<RelayTarget>> _reachableSoftEther(
    List<RelayTarget> targets,
    int generation, {
    ProviderContainer? container,
    bool allowImmediate = true,
  }) async {
    final reachable = <RelayTarget>[];
    final dead = <RelayTarget>[];
    final warm = <RelayTarget>[];
    final untested = <RelayTarget>[];
    final previouslyDead = <RelayTarget>[];
    final rtt = <String, int>{};
    // A relay dialled earlier in this press is not a candidate again, even if
    // its TLS port still answers. Returning it here made the fallback spend
    // its phase re-probing and then skipping the same relays.
    final triedDials = {
      for (final key in _softEtherTriedThisPress)
        if (key.contains(':')) key.substring(0, key.lastIndexOf(':')),
    };
    for (final target in targets) {
      final probe = _reachability.lookup(
        relayReachabilityKey(target.dial, target.port),
      );
      if (probe == null) {
        untested.add(target);
      } else if (probe.ok) {
        warm.add(target);
        rtt[target.dial] = probe.elapsed.inMilliseconds;
      } else {
        previouslyDead.add(target);
      }
    }

    if (allowImmediate) {
      final warmKeys = {
        for (final target in warm)
          relayReachabilityKey(target.dial, target.port),
      };
      final immediate = <RelayTarget>[];
      final seen = <String>{};
      for (final target in targets) {
        final key = relayReachabilityKey(target.dial, target.port);
        final trusted =
            warmKeys.contains(key) ||
            target.source == 'network-memory' ||
            target.source == 'last-good' ||
            target.source == 'selected' ||
            target.source == 'softether' ||
            target.source == 'proven' ||
            // A sweep survivor was TLS-probed alive in this very press; it
            // does not need a second probe before its dial.
            target.source == 'sweep';
        if (!trusted || !seen.add(key)) continue;
        final probe = _reachability.lookup(key);
        if (probe != null && !probe.ok) continue;
        immediate.add(target);
      }
      if (immediate.isNotEmpty) {
        _log.addLog(
          '[VpnController] Dialling proved relays without a probe: '
          '${immediate.map((t) => t.endpoint).join(', ')}',
        );
        // Relays this network actually carried a session through outrank ones
        // that only answered a TLS probe: on the 15 Dec phone test the
        // faster TLS responder (EE) failed its handshake while the proven RO
        // relay connected.
        return _foreignFirst(_anchorFirst(immediate, rtt));
      }
    }

    if (warm.isNotEmpty) {
      // The whole fast-connect win: a relay measured moments ago goes straight
      // to the native dial instead of waiting in the probe queue.
      _log.addLog(
        '[VpnController] Warm relays, skipping the probe: '
        '${warm.map((t) => t.dial).join(', ')}',
      );
      reachable.addAll(warm);
    }
    if (untested.isNotEmpty) {
      final probes = await _probeSoftEther(untested);
      if (generation != _rotationGeneration) return const <RelayTarget>[];
      for (var i = 0; i < untested.length; i++) {
        final probe = probes[i];
        (probe.$1 ? reachable : dead).add(untested[i]);
        if (probe.$1) rtt[untested[i].dial] = probe.$2;
      }
      _log.addLog(
        '[VpnController] SoftEther probe: ${reachable.length}/${targets.length} '
        'reachable'
        '${dead.isEmpty ? '' : '; unreachable: ${dead.map((t) => t.dial).join(', ')}'}',
      );
    }

    if (reachable.isEmpty) {
      // Every shortlisted relay failed on 443. The same hubs also answer
      // SoftEther TLS on 992/1194, so a network that filters the HTTPS port to
      // VPN endpoints does not have to end the connect here. This runs before
      // the fresh-list fetch: it asks the relays we already trust on a
      // different listener instead of replacing them.
      final alternates = alternatePortTargets(targets, softEtherAlternatePorts);
      if (alternates.isNotEmpty) {
        final probes = await _probeSoftEther(alternates);
        if (generation != _rotationGeneration) return const <RelayTarget>[];
        for (var i = 0; i < alternates.length; i++) {
          if (!probes[i].$1) continue;
          reachable.add(alternates[i]);
          rtt.putIfAbsent(alternates[i].dial, () => probes[i].$2);
        }
        _log.addLog(
          '[VpnController] SoftEther alternate ports: '
          '${reachable.length}/${alternates.length} reachable after 443 failed'
          '${reachable.isEmpty ? '' : ' (${reachable.map((t) => t.endpoint).join(', ')})'}',
        );
      }
    }

    if (reachable.isEmpty) {
      // Every bundled relay is dead: ask the source for a newer list before
      // giving up on SoftEther entirely.
      final fresh = await _freshCandidates();
      if (generation != _rotationGeneration) return const <RelayTarget>[];
      final seen = {
        ...targets.map((t) => t.dial),
        ...triedDials,
      };
      // The mapping lives in one place so the test can drive the same code the
      // connect path uses when the bundled catalog produced nothing reachable.
      final freshTargets = untriedTargets(
        candidateDialTargets(
          fresh,
          seen: seen,
          limit: 8,
          accept: (candidate) {
            if (!_strictSelection || _serverCountryCode.isEmpty) return true;
            final sameServer = _serverIp != null && candidate.ip == _serverIp;
            final sameCountry =
                candidate.countryCode.toUpperCase() == _serverCountryCode;
            return sameServer || sameCountry;
          },
        ),
        _softEtherTriedThisPress,
      );
      if (freshTargets.isNotEmpty) {
        final probes = await _probeSoftEther(freshTargets);
        if (generation != _rotationGeneration) return const <RelayTarget>[];
        for (var i = 0; i < freshTargets.length; i++) {
          final probe = probes[i];
          (probe.$1 ? reachable : dead).add(freshTargets[i]);
          if (probe.$1) rtt[freshTargets[i].dial] = probe.$2;
        }
        _log.addLog(
          '[VpnController] Fresh SoftEther probe: '
          '${reachable.length}/${freshTargets.length} reachable',
        );
      }
    }

    // A cached failure is not a verdict. When the fresh list is dead too, the
    // relays that failed earlier on this network get one more real probe.
    if (reachable.isEmpty && previouslyDead.isNotEmpty) {
      final probes = await _probeSoftEther(previouslyDead);
      if (generation != _rotationGeneration) return const <RelayTarget>[];
      for (var i = 0; i < previouslyDead.length; i++) {
        final probe = probes[i];
        if (probe.$1) {
          reachable.add(previouslyDead[i]);
          rtt[previouslyDead[i].dial] = probe.$2;
        }
      }
      _log.addLog(
        '[VpnController] Re-probed ${previouslyDead.length} previously dead '
        'SoftEther relays: ${reachable.length} reachable',
      );
    }

    // Two independent survivors are enough to dial; anything less means the
    // shortlist is lying about this network and the rest of the catalog has
    // to be asked. This is the difference between "VPN Gate is blocked" and
    // "the eight relays we happened to list are blocked".
    if (untriedTargets(reachable, _softEtherTriedThisPress).length < 2 &&
        container != null) {
      final swept = await _sweepSoftEther(
        container,
        {
          for (final target in targets) target.dial,
          ...dead.map((t) => t.dial),
          ...triedDials,
        },
        generation,
        rtt,
      );
      if (generation != _rotationGeneration) return const <RelayTarget>[];
      for (final target in untriedTargets(swept, _softEtherTriedThisPress)) {
        if (reachable.any((t) => t.dial == target.dial)) continue;
        reachable.add(target);
      }
    }

    // Proven relays first, then by measured TLS RTT: the handshake already
    // pays the carrier's round trip, so the tunnel that comes up first among
    // equals is the one closest to us. Relays already dialled in this press
    // are removed here so the dial loop never receives a target it will skip.
    final usable = untriedTargets(reachable, _softEtherTriedThisPress);
    final ordered = _foreignFirst(_anchorFirst(usable, rtt));

    if (ordered.isEmpty) {
      _log.addLog(
        reachable.isEmpty
            ? '[VpnController] No reachable SoftEther relay for '
                '${_strictSelection ? _serverLabel : 'auto'}; skipping SoftEther'
            : '[VpnController] ${reachable.length} reachable SoftEther '
                'relay/relays were already dialled in this press; none left',
      );
    } else if (_strictSelection) {
      final escape = ordered
          .where(
            (t) =>
                t.source == 'escape' ||
                t.source == 'proven' ||
                t.source == 'fresh' ||
                t.source == 'sweep',
          )
          .toList();
      final native = ordered
          .where((t) => t.source == 'selected' || t.source == 'same-country')
          .toList();
      if (native.isEmpty && escape.isNotEmpty) {
        _log.addLog(
          '[VpnController] Selected country SoftEther unreachable; '
          'escaping via ${escape.map((t) => '${t.countryCode}:${t.dial}').join(', ')}',
        );
      }
    }
    return ordered;
  }

  /// TLS-probes the whole catalog in waves and returns the survivors.
  ///
  /// Runs only when the shortlist produced fewer than two real TLS handshakes.
  /// Waves stop as soon as two survivors exist, so the common censored-carrier
  /// case costs one or two waves instead of a full scan.
  Future<List<RelayTarget>> _sweepSoftEther(
    ProviderContainer container,
    Set<String> alreadyProbed,
    int generation,
    Map<String, int> rtt,
  ) {
    // A background warm sweep and a connect legitimately want the same scan.
    // Share the in-flight future instead of probing every relay twice and
    // competing for the carrier's radio.
    final running = _sweepInFlight;
    if (running != null) return running;
    final future = _runSweep(container, alreadyProbed, generation, rtt);
    _sweepInFlight = future;
    return future.whenComplete(() {
      if (identical(_sweepInFlight, future)) _sweepInFlight = null;
    });
  }

  Future<List<RelayTarget>> _runSweep(
    ProviderContainer container,
    Set<String> alreadyProbed,
    int generation,
    Map<String, int> rtt,
  ) async {
    final List<VpnServer> servers;
    try {
      servers = await container.read(serversProvider.future);
    } catch (_) {
      return const [];
    }
    if (generation != _rotationGeneration) return const [];
    final seen = {...alreadyProbed};
    final pool = <RelayTarget>[];
    for (final server in servers) {
      if (server.ip.isEmpty) continue;
      // A relay measured alive on 992 is a different listener from the 443
      // row, so both may enter the sweep.
      if (!seen.add(relayReachabilityKey(server.ip, server.port))) continue;
      pool.add(
        RelayTarget(
          dial: server.ip,
          sni: SoftEtherVpn.fqdn(server.hostName),
          port: server.port,
          countryCode: server.countryShort.toUpperCase(),
          countryName: server.displayCountry,
          pingMs: server.ping,
          source: 'sweep',
        ),
      );
    }
    if (pool.isEmpty) return const [];
    // The merge of bundled + published lists can exceed one useful sweep, and
    // a volunteer host that stopped answering still holds its CSV row. The
    // published handshake health decides first, so the sweep stops spending
    // four-second timeouts on relays measured dead; CSV ping only orders the
    // relays that are left.
    final health = await VpnGateHealthStore.load();
    pool.sort((a, b) {
      final ha = health?.scoreFor(a.dial) ?? 0;
      final hb = health?.scoreFor(b.dial) ?? 0;
      if (ha != hb) return ha.compareTo(hb);
      if (a.pingMs <= 0 && b.pingMs > 0) return 1;
      if (b.pingMs <= 0 && a.pingMs > 0) return -1;
      return a.pingMs.compareTo(b.pingMs);
    });
    final capped = pool.length > 160 ? pool.sublist(0, 160) : pool;
    _log.addLog(
      '[VpnController] Censored shortlist; TLS-sweeping ${capped.length} '
      'catalog relays in waves of $_sweepBatch',
    );
    final survivors = <RelayTarget>[];
    for (var i = 0; i < capped.length; i += _sweepBatch) {
      if (generation != _rotationGeneration) return const [];
      final slice = capped.sublist(
        i,
        (i + _sweepBatch).clamp(0, capped.length),
      );
      final probes = await _probeSoftEther(slice);
      if (generation != _rotationGeneration) return const [];
      for (var j = 0; j < slice.length; j++) {
        final probe = probes[j];
        if (!probe.$1) continue;
        survivors.add(slice[j]);
        rtt[slice[j].dial] = probe.$2;
      }
      if (survivors.length >= 2) break;
    }
    for (final survivor in survivors) {
      _softEtherSweepSurvivors[relayReachabilityKey(
            survivor.dial,
            survivor.port,
          )] =
          survivor;
    }
    _log.addLog(
      '[VpnController] TLS sweep: ${survivors.length} relay(s) alive on this '
      'network${survivors.isEmpty ? '' : ': '
                '${survivors.map((t) => '${t.countryCode}:${t.dial}').join(', ')}'}',
    );
    return survivors;
  }

  /// Probes run in parallel; the result is both a boolean per target and an
  /// RTT for the scoring table. Recorded under the network the probe started
  /// on, and never written into the in-memory cache if the network moved
  /// mid-probe (the cache was cleared for a reason).
  Future<List<(bool, int)>> _probeSoftEther(
    List<RelayTarget> targets, {
    String? network,
  }) async {
    if (targets.isEmpty) return const [];
    final cacheNetwork = _reachability.network;
    final fingerprint = network ?? _networkFingerprint;
    final results = await Future.wait([
      for (final target in targets) _probeOneSoftEther(target),
    ]);
    if (cacheNetwork == _reachability.network) {
      for (var i = 0; i < targets.length; i++) {
        final result = results[i];
        _reachability.record(
          relayReachabilityKey(targets[i].dial, targets[i].port),
          ok: result.$1,
          elapsed: Duration(milliseconds: result.$2),
        );
      }
    }
    if (fingerprint != null &&
        fingerprint != 'offline' &&
        fingerprint != 'unknown') {
      // Relay memory orders relays by their primary listener only; a probe on
      // 992 says nothing about whether this relay is worth trying on 443.
      final primary = <int>[];
      for (var i = 0; i < targets.length; i++) {
        if (targets[i].port == 443) primary.add(i);
      }
      if (primary.isNotEmpty) {
        unawaited(
          RelayMemory.recordProbes(
            {for (final i in primary) targets[i].dial: results[i].$1},
            network: fingerprint,
            rttMs: {
              for (final i in primary)
                if (results[i].$2 > 0) targets[i].dial: results[i].$2,
            },
          ),
        );
      }
    }
    return results;
  }

  Future<(bool, int)> _probeOneSoftEther(RelayTarget target) async {
    final watch = Stopwatch()..start();
    try {
      // Irancell/Hamrah Aval-style middleboxes accept the TCP handshake and
      // then black-hole everything after it, so a bare connect() reports
      // blocked relays as healthy. Only a completed TLS handshake proves the
      // relay can carry the SoftEther session. VPN Gate hubs use self-signed
      // certificates; the native dial disables verification too.
      final attempt = SecureSocket.connect(
        target.dial,
        target.port,
        timeout: _softEtherProbeTimeout,
        onBadCertificate: (_) => true,
      );
      // RawSecureSocket.connect applies `timeout` to the TCP connect only.
      // A relay that accepts the handshake and then stalls TLS would leave
      // this future pending for minutes, freezing warm probes and the sweep.
      // Bound the whole handshake, and destroy a socket that arrives late.
      unawaited(
        attempt
            .then((socket) {
              try {
                socket.destroy();
              } catch (_) {}
            })
            .catchError((_) {}),
      );
      final socket = await attempt.timeout(_softEtherProbeTimeout);
      socket.destroy();
      watch.stop();
      return (true, watch.elapsedMilliseconds);
    } catch (_) {
      watch.stop();
      return (false, 0);
    }
  }

  /// A TCP probe can pass and the real dial still fail (TLS, hub, auth).
  /// Record it as a relay-level failure and stop trusting network memory for
  /// this relay on this network.
  Future<void> _recordSoftEtherFailure(RelayTarget target) async {
    final network = await _networkForMemory();
    _reachability.markDead(relayReachabilityKey(target.dial, target.port));
    await RelayMemory.recordDialFailure(target.dial, network: network);
    if (target.source == 'network-memory') {
      await RelayMemory.forget(
        target.dial,
        network: network,
        engine: 'softether',
      );
    }
  }

  /// Scores a completed SoftEther phase for the per-network dial policy.
  ///
  /// Only a phase that lost at least one dial to its own handshake is scored
  /// as an engine failure. When the phase ended because this app's timer cut
  /// the dial, the network has not shown that SoftEther is blocked, and
  /// counting it would shrink the next cap until no dial could ever finish.
  Future<void> _recordSoftEtherPhaseOutcome(String network) async {
    if (_softEtherHonestFailures == 0) {
      _log.addLog(
        '[VpnController] SoftEther phase ended on our timer, not on a failed '
        'handshake; the engine streak stays as it was',
      );
      return;
    }
    await RelayMemory.recordEngineOutcome('softether', false, network: network);
  }

  /// Proves the freshly connected session actually carries data.
  ///
  /// Both engines report CONNECTED as soon as their handshake is up. A relay
  /// that is congested, throttled by the carrier, or silently dropping
  /// forwarded traffic still looks healthy until the user loads a page. SoftEther
  /// and hold the claim at `analyzing` until this answers: it records
  /// what the relay delivered for future ranking, promotes the session to
  /// Connected only on bytes that crossed, and switches once when the result is
  /// near zero.
  Future<void> _verifyTunnelThroughput(
    RelayTarget relay,
    ProviderContainer container,
    int generation,
    ConnectionStateNotifier connectionNotifier, {
    required String engine,
    required bool holdEngine,
  }) async {
    // Let the TUN and the relay's forwarding path settle before judging it.
    // A 500 ms settle is enough for the routed interface to be live; the
    // full 2 s was only padding and delayed every Connected claim.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (_manualDisconnect || generation != _rotationGeneration) return;
    // `analyzing` is the state this probe is the authority over: the engines
    // that reach here claim the handshake first and wait for this answer.
    // Anything else means the press was superseded, so stay out of it.
    final judged = container.read(connectionStateProvider).status;
    if (judged != ConnectionStatus.connected &&
        judged != ConnectionStatus.analyzing) {
      return;
    }
    // The connect-time claim now requires an HTTP answer through the tunnel.
    // Native TUN counters can still rise on broadcast/junk traffic, so they
    // are no longer enough to claim Connected; the watchdog keeps using them
    // as a tolerance for an already-connected session.
    final watch = Stopwatch()..start();
    // A free relay needs several seconds for a cold DNS + TLS handshake after
    // the tunnel comes up. A 4 s bulk probe followed by a 3 s single-host
    // lookup called working JP and RO relays "0 bytes" while the exit-IP
    // lookup through the same tunnel had just answered. Race the bulk
    // download against the small lookups instead, each with a 6 s deadline.
    final bulkFuture = _downloadThroughTunnel(
      _throughputProbeBytes,
      _throughputProbeDeadline,
    );
    final smallFuture = firstPositiveBytes([
      _smallBodyThroughTunnel(_smallProbeDeadline),
      _exitIpProof(container, _smallProbeDeadline),
    ]);
    // Race the probes: a small lookup answering in 200 ms must promote the
    // session at once instead of waiting out the bulk host's 6 s deadline.
    var proof = await firstTunnelProof(bulk: bulkFuture, small: smallFuture);
    // A zero-byte first round is not proof of a dead relay: on some devices
    // the routed interface rejects sockets for a few seconds after CONNECTED
    // (EPERM/ENONET), and judging then marked a working relay dead and paid
    // a full redial for it. One delayed retry, only on the empty-and-no-
    // small-proof path, separates "settling" from "dead" before any verdict.
    if (proof.bytes == 0 && !proof.smallLookup) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (_manualDisconnect || generation != _rotationGeneration) return;
      if (judged != ConnectionStatus.connected &&
          judged != ConnectionStatus.analyzing) {
        return;
      }
      _log.addLog(
        '[VpnController] First proof round empty via ${relay.endpoint}; '
        'retrying once before judging',
      );
      final retryBulk = _downloadThroughTunnel(
        _throughputProbeBytes,
        _throughputProbeDeadline,
      );
      final retrySmall = firstPositiveBytes([
        _smallBodyThroughTunnel(_smallProbeDeadline),
        _exitIpProof(container, _smallProbeDeadline),
      ]);
      proof = await firstTunnelProof(bulk: retryBulk, small: retrySmall);
    }
    var bytes = proof.bytes;
    var smallProof = proof.smallLookup;
    if (smallProof) {
      _log.addLog(
        '[VpnController] A lookup answered through ${relay.endpoint} '
        'before the bulk probe finished — the tunnel does forward',
      );
    }
    if (bytes < 0) {
      _log.addLog(
        '[VpnController] Throughput probe host returned an error; '
        'not judging ${relay.endpoint}',
      );
      // The probe host is the unreliable party here, so it must not deny a
      // tunnel that came up. The steady-state watchdog re-checks it every
      // `_watchdogInterval` and drops it if the data plane really is dead.
      await _claimTunnelUp(
        connectionNotifier,
        container,
        engine,
        holdEngine: holdEngine,
      );
      return;
    }
    final elapsedMs = watch.elapsedMilliseconds;
    if (elapsedMs <= 0) {
      await _claimTunnelUp(
        connectionNotifier,
        container,
        engine,
        holdEngine: holdEngine,
      );
      return;
    }
    final bps = (bytes * 1000) ~/ elapsedMs;
    final network = await _networkForMemory();
    if (smallProof) {
      // A lookup body proves the data path, not the speed. Do not write a
      // throughput figure for it; claim the session and let the watchdog
      // measure again on the next interval.
      await RelayMemory.recordEngineOutcome(engine, true, network: network);
      _container?.read(dataProofProvider.notifier).state = DataProofState(
        at: DateTime.now(),
        engine: engine,
        bytesPerSecond: 0,
      );
      await _claimTunnelUp(
        connectionNotifier,
        container,
        engine,
        holdEngine: holdEngine,
      );
      return;
    }
    await RelayMemory.recordThroughput(relay.dial, bps, network: network);
    _log.addLog(
      '[VpnController] Throughput after connect: ${bytes ~/ 1024} KiB in '
      '${elapsedMs}ms (~${bps ~/ 1024} KiB/s) via ${relay.endpoint}',
    );
    if (bytes >= _throughputHealthyBytes) {
      // This is the only moment a relay earns cross-network trust: the
      // handshake completed AND the session moved a real transfer.
      await RelayMemory.recordSessionProof(
        relay,
        engine: engine,
        bytesPerSecond: bps,
        network: network,
      );
      // A working session clears this engine's failure streak, so the next
      // press on this network keeps the engine that just worked first.
      await RelayMemory.recordEngineOutcome(engine, true, network: network);
      _container?.read(dataProofProvider.notifier).state = DataProofState(
        at: DateTime.now(),
        engine: engine,
        bytesPerSecond: bps,
      );
      await _claimTunnelUp(
        connectionNotifier,
        container,
        engine,
        holdEngine: holdEngine,
      );
      return;
    }
    // Some bytes crossed the tunnel, so the session does carry traffic even
    // though this relay is slow: claim it, then let the rotation below replace
    // it. Zero bytes is a different answer and is handled after the guard.
    if (bytes > 0) {
      await _claimTunnelUp(
        connectionNotifier,
        container,
        engine,
        holdEngine: holdEngine,
      );
    }
    if (!_slowSoftEtherRotationArmed) {
      if (bytes == 0) {
        // Nothing forwarded and the press already spent its one rotation.
        // Saying Connected here is exactly the "the app lies" failure, so the
        // session is named dead and the bounded recovery redials it.
        _log.addLog(
          '[VpnController] Tunnel ${relay.endpoint} forwarded no data; '
          'not claiming it works',
        );
        _reachability.markDead(relayReachabilityKey(relay.dial, relay.port));
        await RelayMemory.recordDialFailure(relay.dial, network: network);
        await RelayMemory.recordEngineOutcome(engine, false, network: network);
        // A relay that handshook but forwarded nothing must not stay the
        // network anchor or the last-good pick: the next press would dial the
        // same dead relay first and burn another full window on it.
        await RelayMemory.forget(relay.dial, network: network, engine: engine);
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(_lastSslKey);
          await prefs.remove(_lastGoodKey);
        } catch (_) {}
        if (_manualDisconnect || generation != _rotationGeneration) return;
        // Release the interface we are about to call dead. An app that says
        // Disconnected while its own TUN is still installed is the split-brain
        // this class of bug keeps producing.
        try {
          await SoftEtherVpn.disconnect();
        } catch (_) {}
        try {
          await _vpnService.disconnect();
        } catch (_) {}
        await VpnSessionStore.clear();
        container.read(connectedRelayProvider.notifier).state = null;
        container.read(softEtherHostProvider.notifier).state = null;
        connectionNotifier.holdEngineEvents(false);
        connectionNotifier.setDisconnected();
        _scheduleRecovery();
      }
      return;
    }
    if (_manualDisconnect || generation != _rotationGeneration) return;
    final stillJudged = container.read(connectionStateProvider).status;
    if (stillJudged != ConnectionStatus.connected &&
        stillJudged != ConnectionStatus.analyzing) {
      return;
    }
    _slowSoftEtherRotationArmed = false;
    _log.addLog(
      '[VpnController] Relay ${relay.endpoint} carried only '
      '${bytes ~/ 1024} KiB in ${elapsedMs}ms; switching',
    );
    _reachability.markDead(relayReachabilityKey(relay.dial, relay.port));
    await RelayMemory.forget(relay.dial, network: network, engine: engine);
    try {
      await SoftEtherVpn.disconnect();
    } catch (_) {}
    try {
      await _vpnService.disconnect();
    } catch (_) {}
    if (_manualDisconnect) return;
    // The slow relay is still the network's and the device's last-good entry.
    // Drop both so the next plan cannot anchor on it again, whichever engine
    // carries the retry.
    await VpnSessionStore.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastSslKey);
      await prefs.remove(_lastGoodKey);
    } catch (_) {}
    container.read(connectedRelayProvider.notifier).state = null;
    container.read(softEtherHostProvider.notifier).state = null;
    connectionNotifier.holdEngineEvents(false);
    connectionNotifier.setConnecting();
    await _connect(auto: true, slowRotation: true);
  }

  /// Requests a small payload through the active tunnel. Returns the bytes
  /// received before [maxBytes] or [deadline], whichever comes first; zero is
  /// the correct answer for a tunnel that forwards nothing. -1 means the probe
  /// host itself answered with an error, which says nothing about the relay.
  /// Reads a small body through the tunnel from the first host that answers.
  ///
  /// Returns the bytes received, or 0 when every host failed. Used only after
  /// the bulk probe came back empty: it answers "does this relay forward
  /// payload at all?", which is a different question from "how fast is it?".
  Future<int> _smallBodyThroughTunnel(Duration deadline) async {
    // Every host gets the full deadline and they run together: one slow or
    // filtered host must not spend the budget before the next one is tried.
    // The first positive answer wins at once; waiting for every host made a
    // fast answer sit behind two 6 s timeouts.
    return firstPositiveBytes([
      for (final url in _smallProbeUrls)
        _downloadThroughTunnel(2048, deadline, url: url),
    ]);
  }

  /// Resolves with 1 when the in-app exit-IP lookup answers through the fresh
  /// tunnel (an address that differs from the device's own), or 0 after
  /// [deadline]. The exit lookup starts as soon as the handshake is up and
  /// retries by itself, so a slow first TLS round must not let the proof
  /// declare a working relay dead and start a full redial.
  Future<int> _exitIpProof(ProviderContainer container, Duration deadline) {
    if (container.read(exitIpProvider) != null) return Future.value(1);
    final done = Completer<int>();
    final sub = container.listen<ExitIpInfo?>(
      exitIpProvider,
      (previous, next) {
        if (next != null && next.ip.isNotEmpty && !done.isCompleted) {
          done.complete(1);
        }
      },
    );
    final timer = Timer(deadline, () {
      if (!done.isCompleted) done.complete(0);
    });
    return done.future.whenComplete(() {
      timer.cancel();
      sub.close();
    });
  }

  Future<int> _downloadThroughTunnel(
    int maxBytes,
    Duration deadline, {
    String url = _throughputProbeUrl,
  }) async {
    final client = HttpClient()..connectionTimeout = deadline;
    var received = 0;
    final done = Completer<int>();
    final timer = Timer(deadline, () {
      client.close(force: true);
      if (!done.isCompleted) done.complete(received);
    });
    unawaited(() async {
      try {
        final request = await client.getUrl(Uri.parse(url));
        request.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) {
          await response.drain<void>();
          if (!done.isCompleted) done.complete(-1);
          return;
        }
        await for (final chunk in response) {
          received += chunk.length;
          if (received >= maxBytes) break;
        }
      } catch (error) {
        // A failed request is evidence too: the caller sees zero throughput.
        debugPrint(
          '[ThroughputProbe] $url failed after ${received}B: $error',
        );
      } finally {
        timer.cancel();
        client.close(force: true);
        if (!done.isCompleted) done.complete(received);
      }
    }());
    return done.future;
  }

  /// SoftEther dialled natively over the method channel — the Android
  /// VpnService on phones, the packet tunnel on Apple. No config file is
  /// materialized for this path.
  ///
  /// Same two-phase shape as Android: proved relays are dialled first and
  /// probing only runs once those dials fail. [maxDials] and [phaseBudget]
  /// bound the phase when another engine must still get a turn (Android).
  Future<bool> _tryAppleSoftEther(
    ProviderContainer container,
    ConnectionStateNotifier connectionNotifier, {
    int maxDials = 3,
    Duration? phaseBudget,
    Duration? dialTimeout,
  }) async {
    final generation = _rotationGeneration;
    _softEtherHonestFailures = 0;
    // The phase clock starts before the probe: a slow TLS sweep is dead time
    // for the user too, so it counts against the phase the policy set.
    final watch = Stopwatch()..start();
    bool exhausted() => phaseBudget != null && watch.elapsed >= phaseBudget;
    final allTargets = await _softEtherTargets(container);
    final targets = untriedTargets(allTargets, _softEtherTriedThisPress);
    if (allTargets.isNotEmpty && targets.isEmpty) {
      _log.addLog(
        '[VpnController] SoftEther plan spent: all ${allTargets.length} '
        'candidates were already dialled in this press',
      );
    }
    if (targets.isEmpty || generation != _rotationGeneration) return false;
    if (exhausted()) {
      _log.addLog(
        '[VpnController] SoftEther phase spent its '
        '${phaseBudget?.inSeconds}s before the probe finished',
      );
      return false;
    }

    final tried = <String>{};
    Future<bool> dialPhase(List<RelayTarget> candidates) async {
      final fresh = <RelayTarget>[];
      for (final target in candidates) {
        if (fresh.length >= maxDials) break;
        if (!tried.add(relayReachabilityKey(target.dial, target.port))) {
          continue;
        }
        fresh.add(target);
      }
      if (fresh.isEmpty) return false;
      return _dialAppleSoftEtherTargets(
        fresh,
        container,
        connectionNotifier,
        generation,
        maxDials: maxDials,
        phaseBudget: phaseBudget,
        dialTimeout: dialTimeout,
        phaseWatch: watch,
      );
    }

    final immediate = await _reachableSoftEther(
      targets,
      generation,
      container: container,
    );
    if (immediate.isNotEmpty && await dialPhase(immediate)) return true;
    if (generation != _rotationGeneration ||
        _manualDisconnect ||
        _connectQueued) {
      return false;
    }

    final remaining = [
      for (final target in targets)
        if (!tried.contains(relayReachabilityKey(target.dial, target.port)))
          target,
    ];
    if (remaining.isEmpty) return false;
    final reachable = await _reachableSoftEther(
      remaining,
      generation,
      container: container,
      allowImmediate: false,
    );
    if (reachable.isEmpty || generation != _rotationGeneration) return false;
    return dialPhase(reachable);
  }

  Future<bool> _dialAppleSoftEtherTargets(
    List<RelayTarget> targets,
    ProviderContainer container,
    ConnectionStateNotifier connectionNotifier,
    int generation, {
    int maxDials = 3,
    Duration? phaseBudget,
    Duration? dialTimeout,
    Stopwatch? phaseWatch,
  }) async {
    final traceTotal = targets.length < maxDials ? targets.length : maxDials;
    final watch = phaseWatch ?? (Stopwatch()..start());
    var dial = 0;
    targetsLoop: for (final target in targets.take(maxDials)) {
      if (generation != _rotationGeneration) return false;
      if (phaseBudget != null) {
        final remaining = phaseBudget - watch.elapsed;
        // The probe runs on the phase clock. Do not cut a dial that still has
        // a full handshake window because the phase looks 1-2s short of it.
        if (remaining <= Duration.zero ||
            (dial > 0 && remaining < AndroidDialPolicy.minimumDialWindow)) {
          _log.addLog(
            '[VpnController] SoftEther phase cap '
            '${phaseBudget.inSeconds}s reached; leaving the rest of the '
            'budget to the other engine',
          );
          return false;
        }
      }
      // No dial is ever cut under the measured handshake window; a phase cut
      // below it can only kill a relay that was still connecting.
      var cap = dialTimeout;
      if (cap != null && cap < AndroidDialPolicy.minimumDialWindow) {
        cap = AndroidDialPolicy.minimumDialWindow;
      }
      if (cap != null && cap <= Duration.zero) return false;
      if (_manualDisconnect) {
        try {
          await _vpnService.disconnect();
        } catch (_) {}
        return false;
      }
      if (_connectQueued) return false;
      final targetKey = relayReachabilityKey(target.dial, target.port);
      if (!_softEtherTriedThisPress.add(targetKey)) continue;
      dial++;
      connectionNotifier.setConnecting();
      _publishTrace(
        engine: 'SoftEther',
        attempt: dial,
        total: traceTotal,
        relay: target.displayName,
      );
      unawaited(_analyticsService.logVpnConnectAttempt('softether'));
      _log.addLog(
        '[VpnController] SoftEther ${target.dial} (${target.countryCode})',
      );
      // Native tunnel: the platform channel owns dialing. The 40s channel
      // timeout is the ceiling, but the phase cap wins when it is shorter so
      // the fallback engine still gets its reserved window.
      var busyRetries = 0;
      while (true) {
        final connectFuture = SoftEtherVpn.connect(
          dial: target.dial,
          sni: target.sni,
          port: target.port,
        );
        final dialCap = cap;
        final dialCapSeconds = dialCap?.inSeconds ?? 0;
        final result = dialCap == null
            ? await connectFuture
            : await connectFuture.timeout(
                dialCap,
                onTimeout: () {
                  _log.addLog(
                    '[VpnController] SoftEther dial ${target.dial} hit the '
                    '${dialCapSeconds}s cap; trying the next relay',
                  );
                  // Stop the native handshake so it cannot install a TUN
                  // underneath the engine that starts next.
                  unawaited(SoftEtherVpn.disconnect(reason: 'fallback'));
                  return (ok: false, detail: 'phase cap');
                },
              );
        // Engine missing on this platform (e.g. no native tunnel outside
        // Android/iOS targets): fail fast without scoring the relays, which
        // were never actually dialled.
        if (result.detail == 'tunnel not available on this platform') {
          _log.addLog(
            '[VpnController] SoftEther engine unavailable; skipping dial loop',
          );
          return false;
        }
        if (generation != _rotationGeneration) return false;
        if (_manualDisconnect) {
          try {
            await SoftEtherVpn.disconnect(reason: 'user');
          } catch (_) {}
          return false;
        }
        if (_connectQueued) return false;
        if (result.ok) {
          _log.addLog('[VpnController] CONNECTED via SoftEther ${target.dial}');
          final relay = target.copyWith(source: 'softether');
          await _markRelayConnected(
            container,
            connectionNotifier,
            relay,
            holdEngine: false,
          );
          unawaited(
            _verifyTunnelThroughput(
              relay,
              container,
              generation,
              connectionNotifier,
              engine: 'softether',
              holdEngine: false,
            ),
          );
          return true;
        }
        if (result.detail == 'phase cap') {
          // Our timer ended this dial, not the network. Neither the relay nor
          // the engine earned a failure for it. When the phase still has room,
          // the next relay gets its turn instead of abandoning the engine.
          _log.addLog(
            '[VpnController] SoftEther ${target.dial} was cut by the phase cap; '
            'not scoring the relay or the engine',
          );
          if (phaseBudget != null && watch.elapsed >= phaseBudget) return false;
          // Stop the old native handshake completely before dialling the next
          // relay: a new connect must not race a session still tearing down.
          await SoftEtherVpn.disconnect(reason: 'fallback');
          await _waitForNativeIdle();
          continue targetsLoop;
        }
        if (result.detail == 'busy') {
          // A previous handshake is still unwinding on the native side. This
          // relay was never dialled, so do not score it or the engine. Wait
          // for the native client to go idle and retry the same relay once;
          // moving on would burn a candidate and a dial slot.
          if (busyRetries == 0) {
            busyRetries++;
            _log.addLog(
              '[VpnController] SoftEther ${target.dial} hit busy; waiting '
              'for the native client to go idle, then retrying the same relay',
            );
            await SoftEtherVpn.disconnect(reason: 'cleanup');
            await _waitForNativeIdle();
            if (generation != _rotationGeneration) return false;
            if (_manualDisconnect || _connectQueued) {
              return false;
            }
            continue;
          }
          _log.addLog(
            '[VpnController] SoftEther ${target.dial} still busy after the '
            'wait; skipping it without scoring the relay',
          );
          // It was never actually dialled, so a later phase may try it again.
          _softEtherTriedThisPress.remove(targetKey);
          continue targetsLoop;
        }
        _softEtherHonestFailures++;
        _log.addLog(
          '[VpnController] SoftEther failed ${target.dial}: ${result.detail}',
        );
        await _recordSoftEtherFailure(target);
        // The native service sends the failure result before its worker has
        // finished tearing down. Start the next relay only after that teardown
        // is idle, so it cannot come back as busy or receive a stale result.
        final phaseLeft = phaseBudget == null
            ? const Duration(days: 1)
            : phaseBudget - watch.elapsed;
        final hasAnotherDial =
            dial < maxDials &&
            dial < targets.length &&
            phaseLeft > const Duration(seconds: 1);
        if (hasAnotherDial) {
          await SoftEtherVpn.disconnect(reason: 'fallback');
          await _waitForNativeIdle();
        }
        continue targetsLoop;
      }
    }
    return false;
  }

  /// Waits up to 6 s for the native SoftEther client and its handshake worker
  /// to go idle. A dial that starts while the old worker is still unwinding
  /// is rejected as `busy` by the service and wastes a relay turn.
  Future<void> _waitForNativeIdle() async {
    for (var i = 0; i < 30; i++) {
      final diag = await SoftEtherVpn.diagnostics();
      if (diag == null ||
          (diag['clientAlive'] != true && diag['connectInFlight'] != true)) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  /// Publishes the REALITY relay that carries the session.
  ///
  /// The network anchor is tagged `reality` so [RelayMemory.recall] can keep
  /// this engine's picks separate from the SoftEther rotation: a community
  /// REALITY host must never be dialled as a VPN Gate relay.
  Future<void> _markRealityConnected(
    ProviderContainer container,
    ConnectionStateNotifier connectionNotifier,
    RealityRelay relay, {
    int rttMs = 0,
  }) async {
    final target = relay.toTarget(pingMs: rttMs);
    container.read(connectedRelayProvider.notifier).state = target;
    container.read(softEtherHostProvider.notifier).state =
        '${target.displayName} · ${target.dial}';
    await VpnSessionStore.save(
      label: target.label,
      host: target.dial,
      countryCode: target.countryCode,
      countryName: target.countryName,
    );
    final memoryNetwork = await _networkForMemory();
    await RelayMemory.remember(
      target,
      network: memoryNetwork,
      engine: 'reality',
    );
    // This is reached only after the data gate, so the hello recorded here
    // carried a real transfer rather than completing a handshake.
    if (relay.link == null) {
      await RelayMemory.recordHandshakeShape(
        relay.fingerprint,
        network: memoryNetwork,
      );
    }
    if (HomeRegion.isHome(target.countryCode)) {
      _log.addLog(
        '[VpnController] Exit ${target.dial} is in the device home country '
        '(${HomeRegion.countryCode}); region-locked services will still see it',
      );
    }
    connectionNotifier.adoptRealityTunnel();
    _publishTrace(clear: true);
    try {
      await _analyticsService.logVpnConnected(
        'reality',
        target.dial,
        _connectElapsedSeconds(),
      );
    } catch (_) {}
  }

  /// Starts [relay], retrying once when the native service rejects the
  /// request because the previous session is still tearing down. The plugin
  /// reports that window as INVALID_CONFIG; reading it as "this relay is bad"
  /// penalises a healthy relay and burns one of the three attempts.
  Future<String?> _startReality(
    RealityRelay relay,
    List<String>? blockedApps,
  ) async {
    final first = await RealityEngine.instance.start(
      relay,
      blockedApps: blockedApps,
    );
    if (first == null) return null;
    final text = first.toLowerCase();
    final teardownRace =
        text.contains('invalid_config') ||
        text.contains('invalid config') ||
        text.contains('busy') ||
        text.contains('already');
    if (!teardownRace) return first;
    _log.addLog(
      '[VpnController] REALITY start rejected ($first); retrying once after '
      'teardown',
    );
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return RealityEngine.instance.start(relay, blockedApps: blockedApps);
  }

  /// Censorship-resistant path: VLESS over REALITY on TCP 443.
  ///
  /// Every dial is a complete TLS session to a benign host, so a carrier that
  /// fingerprints and drops VPN handshakes still sees ordinary HTTPS. Android
  /// dials nothing else: the networks this app serves forward TCP 443 and drop
  /// the ports SoftEther needs, where neither SoftEther nor REALITY completed
  /// a handshake. Apple reaches this path as the first-dialed engine.
  /// The community pool is on unless the user turned it off; a relay
  /// they imported is always dialled, switch or not.
  ///
  /// A relay is adopted only after [RealityEngine.probeTunnel] carries a real
  /// transfer through the installed TUN. Networks that throttle a relay's IP
  /// after the handshake produce a native CONNECTED with dead traffic; such a
  /// relay is recorded as failed and the loop moves to the next one.
  Future<bool> _tryReality(
    ProviderContainer container,
    ConnectionStateNotifier connectionNotifier, {
    Duration reserveForFallback = Duration.zero,
  }) async {
    if (!RealityEngine.instance.isSupported) return false;
    // Load every independent data source in parallel so the first dial starts
    // as soon as possible. settings/vault gate the early exit, network and
    // health feed the dial order that follows.
    final settingsFuture = RealitySettingsStore.load();
    final vaultFuture = RelayVault.load();
    final networkFuture = _networkForMemory();
    final healthFuture = RealityHealthStore.load();
    // The catalog is an asset load with an in-process cache; it needs none of
    // settings/vault/network/health to load, only to decide whether to spread
    // into the dial queue. Start it at once.
    final catalogFuture = RealityCatalog.load();

    final settings = await settingsFuture;
    final vault = await vaultFuture;
    if (!settings.usable && vault.isEmpty) {
      // Returning silently here is what makes a mobile-data failure
      // unreadable in a captured log: the file would show a connect that
      // ended with no dial at all and no trace that the one engine the
      // sources say survives these carriers was never offered. This now
      // means the user turned the switch off on purpose, but the reason it
      // did not run has to be on the record.
      _log.addLog(
        '[VpnController] REALITY not attempted: no relay imported and the '
        'community relay switch is off',
      );
      return false;
    }
    final split = container.read(splitTunnelProvider);
    if (split.mode == TunnelMode.allow && split.packages.isNotEmpty) {
      // The plugin only accepts a deny list, and SoftEther — which could
      // honour an allow list — is no longer dialled here. Refusing the whole
      // connect was the worse error: more traffic behind the tunnel than the
      // user asked for leaks nothing, while no tunnel leaks everything.
      _log.addLog(
        '[VpnController] Allow-list split cannot run on this engine; '
        'tunnelling every app instead',
      );
    }

    final generation = _rotationGeneration;
    // A community relay exits through a stranger, so the switch is the consent
    // for it — on by default, and the disclosure sits with the switch. A vault
    // relay needs no such consent: the user named that address. So the vault is
    // always dialled and is always dialled before the pool, and turning the
    // switch off leaves the user's own servers running.
    final List<RealityRelay> catalog;
    try {
      catalog = settings.usable ? [...vault, ...await catalogFuture] : vault;
    } catch (e) {
      _log.addLog('[VpnController] REALITY catalog unavailable: $e');
      return false;
    }
    if (catalog.isEmpty || generation != _rotationGeneration) return false;

    final picked = settings.selectedId;
    final network = await networkFuture;
    // recall needs this phone's network; proven dials is engine-scoped and
    // needs nothing here, so both lookups start at once. The remembered hello
    // shape also only needs the network, so it starts alongside them and is
    // awaited just before the dial plan is built.
    final anchorFuture = RelayMemory.recall(
      network: network,
      engine: 'reality',
    );
    final provenFuture = RelayMemory.provenDials('reality');
    final shapeFuture = RelayMemory.recallHandshakeShape(network: network);
    final anchor = await anchorFuture;
    final proven = await provenFuture;
    final health = await healthFuture;
    final queue = await realityDialQueue(
      catalog: catalog,
      vault: vault,
      selectedId: picked,
      anchor: anchor,
      proven: proven,
      health: health,
      network: network,
    );
    if (queue.isEmpty || generation != _rotationGeneration) return false;

    // A hello that already moved bytes on this cell tower is measured
    // evidence; the ladder is a guess. Lead with the evidence, keep the ladder
    // behind it in case the carrier changed its mind.
    final preferredShape = await shapeFuture;
    final dials = RealityRelay.dialPlan(queue, preferredShape: preferredShape);
    if (preferredShape.isNotEmpty) {
      _log.addLog(
        '[VpnController] REALITY leading with hello $preferredShape: '
        'this network carried traffic with it',
      );
    }

    // Deliberately no `engineRecentlyFailing` refusal here: that cooldown
    // saved budget for a SoftEther fallback Android no longer dials, so
    // skipping was not a delay but a guaranteed failure for 20 minutes. The
    // streak is still recorded, and it no longer gates the attempt.

    if (!await RealityEngine.instance.ensurePermission()) {
      _log.addLog(
        '[VpnController] REALITY permission denied; no dial attempted',
      );
      return false;
    }

    final blockedApps = split.appliedMode == TunnelMode.bypass
        ? split.packages.toList()
        : null;
    final traceTotal = dials.length < _maxRealityAttempts
        ? dials.length
        : _maxRealityAttempts;
    var attempts = 0;
    // One relay tried with three hellos is still one relay, so a bad address is
    // charged to the history once, on its last shape, not once per shape.
    final lastDialForHost = <String, int>{};
    for (var i = 0; i < dials.length; i++) {
      lastDialForHost[dials[i].host] = i;
    }
    var dialIndex = 0;
    for (final relay in dials) {
      if (attempts >= _maxRealityAttempts) break;
      if (generation != _rotationGeneration) return false;
      if (_manualDisconnect || _connectQueued) return false;
      // One dial needs the handshake plus the data gate to finish inside the
      // budget; starting it with less than that left would only have the
      // budget abort cut it off. Derived from the engine's own timeouts so it
      // cannot rot when they change, and no longer padded for a SoftEther
      // fallback that no longer exists on Android.
      final neededForDial =
          RealityEngine.connectTimeout + RealityEngine.tunnelProbeTimeout;
      final availableForReality = _budgetRemaining - reserveForFallback;
      if (availableForReality < neededForDial) {
        _log.addLog(
          '[VpnController] REALITY stopped with '
          '${_budgetRemaining.inSeconds}s of connect budget left — '
          '${reserveForFallback.inSeconds}s reserved for the SoftEther '
          'fallback',
        );
        break;
      }
      final thisDial = dialIndex++;
      attempts++;
      _realityDialsAttempted = attempts;
      connectionNotifier.setConnecting();
      _publishTrace(
        engine: 'REALITY',
        attempt: attempts,
        total: traceTotal,
        relay: relay.displayName,
      );
      unawaited(_analyticsService.logVpnConnectAttempt('reality'));
      _log.addLog(
        '[VpnController] REALITY dial ${relay.endpoint} (${relay.countryCode}) '
        'hello ${relay.fingerprint} attempt $attempts/$_maxRealityAttempts',
      );
      final failure = await _startReality(relay, blockedApps);
      if (generation != _rotationGeneration || _manualDisconnect) {
        await RealityEngine.instance.stop();
        return false;
      }
      if (failure != null) {
        _log.addLog(
          '[VpnController] REALITY failed ${relay.endpoint} '
          '(hello ${relay.fingerprint}): $failure',
        );
        if (lastDialForHost[relay.host] == thisDial) {
          unawaited(
            RelayMemory.recordProbes({relay.host: false}, network: network),
          );
        }
        continue;
      }

      // CONNECTED only proves the native service started. On a network that
      // throttles the relay's IP after the handshake the session sits on
      // "connected" while every byte after the first few kilobytes is lost.
      // A transfer through the live TUN is the only proof that the session
      // the user would see actually works; a relay that fails it is recorded
      // as failed and the next one is dialled.
      _publishTrace(
        engine: 'REALITY',
        attempt: attempts,
        total: traceTotal,
        relay: relay.displayName,
        verifying: true,
      );
      final probe = await RealityEngine.instance.probeTunnel();
      if (generation != _rotationGeneration || _manualDisconnect) {
        await RealityEngine.instance.stop();
        return false;
      }
      if (probe == null || !probe.ok) {
        _log.addLog(
          '[VpnController] REALITY ${relay.endpoint} '
          '(hello ${relay.fingerprint}) up but the tunnel did '
          'not carry data (${probe?.bytes ?? 0}B in '
          '${probe?.elapsedMs ?? 0}ms, rtt ${probe?.traceMs ?? 0}ms, '
          '${probe?.error ?? 'no probe'}); trying the next relay',
        );
        try {
          _container?.read(vpnTelemetryProvider.notifier).state = VpnTelemetry(
            fingerprint: relay.fingerprint,
            relay: relay.endpoint,
            bytes: probe?.bytes ?? 0,
            latencyMs: probe?.elapsedMs ?? 0,
            result: 'blocked',
          );
        } catch (_) {}
        await RealityEngine.instance.stop();
        // Android needs a moment to release the previous interface; starting
        // the next relay against a half-torn-down service is what produced
        // INVALID_CONFIG on the relay after a failed data gate.
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (lastDialForHost[relay.host] == thisDial) {
          unawaited(
            RelayMemory.recordProbes({relay.host: false}, network: network),
          );
        }
        continue;
      }
      final rtt = probe.rttMs;
      _log.addLog(
        '[VpnController] CONNECTED via REALITY ${relay.endpoint} '
                '(hello ${relay.fingerprint}, ${probe.bytes}B in '
                '${probe.elapsedMs}ms, rtt ${rtt}ms, exit '
                '${probe.exitIp ?? 'unknown'} ${probe.exitCountry ?? ''})'
            .trimRight(),
      );
      try {
        _container?.read(vpnTelemetryProvider.notifier).state = VpnTelemetry(
          fingerprint: relay.fingerprint,
          relay: relay.endpoint,
          bytes: probe.bytes,
          latencyMs: probe.elapsedMs,
          result: 'connected',
        );
      } catch (_) {}
      await _markRealityConnected(
        container,
        connectionNotifier,
        relay,
        rttMs: rtt,
      );
      // The data gate carried a real transfer through this relay, so the UI
      // may say traffic is confirmed before the first steady-state probe.
      _markDataProof(
        TunnelProtocol.reality,
        bytesPerSecond: probe.elapsedMs > 0
            ? (probe.bytes * 1000) ~/ probe.elapsedMs
            : 0,
      );
      unawaited(
        RelayMemory.recordSessionProof(
          relay.toTarget(pingMs: rtt),
          engine: 'reality',
          bytesPerSecond: probe.elapsedMs > 0
              ? (probe.bytes * 1000) ~/ probe.elapsedMs
              : 0,
          network: network,
        ),
      );
      unawaited(
        RelayMemory.recordEngineOutcome('reality', true, network: network),
      );
      unawaited(
        RelayMemory.recordProbes(
          {relay.host: true},
          network: network,
          rttMs: {relay.host: rtt},
        ),
      );
      return true;
    }
    if (attempts > 0) {
      unawaited(
        RelayMemory.recordEngineOutcome('reality', false, network: network),
      );
    }
    return false;
  }

  Future<void> reconnect() async {
    final container = _container;
    if (container == null) return;
    _rotationGeneration++;
    _manualDisconnect = false;
    _recoveryGeneration++;
    _recoveryTimer?.cancel();
    _recoveryTimer = null;
    _log.addLog('[VpnController] Switching relay to ${_serverHost ?? 'auto'}');
    container.read(connectionStateProvider.notifier).holdEngineEvents(false);
    container.read(connectionStateProvider.notifier).releaseRealityTunnel();
    container.read(softEtherHostProvider.notifier).state = null;
    container.read(connectedRelayProvider.notifier).state = null;
    await RealityEngine.instance.stop();
    await SoftEtherVpn.disconnect();
    // Tear down any tunnel left up so a new dial never races an old session
    // for the interface.
    try {
      await _vpnService.disconnect();
    } catch (_) {}
    await _connect();
  }

  void _cancelRecovery() {
    _manualDisconnect = true;
    _connectQueued = false;
    _recoveryGeneration++;
    _recoveryTimer?.cancel();
    _recoveryTimer = null;
  }

  Future<void> _stopVpn() async {
    final container = _container;
    if (container == null) return;
    final connectionNotifier = container.read(connectionStateProvider.notifier);
    _log.addLog('[VpnController] Stopping VPN...');
    _rotationGeneration++;
    _cancelRecovery();
    _cancelConnectBudget();
    connectionNotifier.holdEngineEvents(false);
    connectionNotifier.releaseRealityTunnel();
    connectionNotifier.setDisconnecting();
    container.read(softEtherHostProvider.notifier).state = null;
    container.read(connectedRelayProvider.notifier).state = null;
    await RealityEngine.instance.stop();
    await SoftEtherVpn.disconnect(reason: 'user');
    if (Platform.isAndroid) await SoftEtherVpn.releaseLockdown();
    await _vpnService.disconnect();
    await VpnSessionStore.clear();
    _clearData(container);
    connectionNotifier.setDisconnected();
  }

  Future<void> _disconnect() async {
    final container = _container;
    if (container == null) return;
    final connectionNotifier = container.read(connectionStateProvider.notifier);
    final vpnData = await container.read(vpnDataProvider.future);
    _log.addLog('[VpnController] Disconnecting VPN...');
    _rotationGeneration++;
    _cancelRecovery();
    _cancelConnectBudget();
    connectionNotifier.holdEngineEvents(false);
    connectionNotifier.releaseRealityTunnel();
    connectionNotifier.setDisconnecting();
    container.read(softEtherHostProvider.notifier).state = null;
    container.read(connectedRelayProvider.notifier).state = null;
    await RealityEngine.instance.stop();
    await SoftEtherVpn.disconnect(reason: 'user');
    if (Platform.isAndroid) await SoftEtherVpn.releaseLockdown();
    await _vpnService.disconnect();
    await VpnSessionStore.clear();
    _clearData(container);
    vpnData.disableVPN();
    connectionNotifier.setDisconnected();
    _analyticsService.logVpnDisconnected();
  }

  void _clearData(ProviderContainer container) {
    final groupNotifier = container.read(groupStateProvider.notifier);
    groupNotifier.setGroupName('');
    container.read(flowLineStepProvider.notifier).setTotalSteps(0);
    container.read(flowLineStepProvider.notifier).setStep(0);
  }

  void dispose() {
    _log.addLog('[VpnController] Disposing...');
    _rotationGeneration++;
    _recoveryTimer?.cancel();
    _networkWatchTimer?.cancel();
    _networkReconnectTimer?.cancel();
    _realityStatusSub?.cancel();
    _realityStatusSub = null;
    unawaited(RealityEngine.instance.stop());
    _vpnService.dispose();
    _initialized = false;
  }
}
