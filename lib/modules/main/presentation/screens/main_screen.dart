import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:bulbvpn/modules/core/log.dart';
import 'package:bulbvpn/modules/core/network_watch.dart';
import 'package:bulbvpn/modules/core/reality/reality_engine.dart';
import 'package:bulbvpn/modules/core/reality/reality_relay.dart';
import 'package:bulbvpn/modules/core/relay_memory.dart';
import 'package:bulbvpn/modules/core/relay_target.dart';
import 'package:bulbvpn/modules/core/server_catalog.dart';
import 'package:bulbvpn/modules/core/softether_vpn.dart';
import 'package:bulbvpn/modules/core/split_tunnel.dart';
import 'package:bulbvpn/modules/core/trust_tier.dart';
import 'package:bulbvpn/modules/core/tunnel_liveness.dart';
import 'package:bulbvpn/modules/core/auto_connect.dart';
import 'package:bulbvpn/modules/core/vpn_controller.dart';
import 'package:bulbvpn/modules/core/vpn_server.dart';
import 'package:bulbvpn/modules/core/vpn_service.dart';
import 'package:bulbvpn/modules/core/vpn_session_store.dart';
import 'package:bulbvpn/modules/core/vpngate_relay.dart';
import 'package:bulbvpn/modules/main/application/server_ping_provider.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_composition.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_screen.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/server_sheet.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/vpngate_sheet.dart';
import 'package:bulbvpn/modules/monetization/ad_banner.dart';
import 'package:bulbvpn/modules/monetization/ad_config.dart';
import 'package:bulbvpn/modules/monetization/ads_remote_config.dart';
import 'package:bulbvpn/modules/monetization/premium.dart';
import 'package:bulbvpn/modules/monetization/trial_prompt.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';
import 'package:bulbvpn/shared/air/air_phase_map.dart';
import 'package:bulbvpn/shared/providers/connection_state_provider.dart';
import 'package:bulbvpn/shared/providers/connect_trace_provider.dart';
import 'package:bulbvpn/shared/providers/data_proof_provider.dart';
import 'package:bulbvpn/shared/providers/ip_info_provider.dart';
import 'package:bulbvpn/shared/providers/exit_ip_provider.dart';
import 'package:bulbvpn/shared/widgets/staggered_in.dart';

export 'package:bulbvpn/modules/core/server_catalog.dart' show serversProvider;
export 'package:bulbvpn/modules/core/vpn_server.dart' show VpnServer;

final log = Log();

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen>
    with WidgetsBindingObserver {
  VpnController? _vpnController;
  bool _vpnInitialized = false;
  Timer? _ticker;

  DateTime? _connectedAt;
  String? _shownExitIp;

  /// The last few one-second counter readings, per direction.
  ///
  /// The native counters do not move in a steady stream: a multi-second jump
  /// arrives, then several flat seconds while the burst drains. A raw
  /// one-second delta therefore reads `0 Kbps` for most of a real download or
  /// upload, which is what made the gauge look broken. The window below reports
  /// the average over the samples it holds, so the figure stays truthful while
  /// traffic flows and still reaches zero within about five seconds of the last
  /// byte.
  final List<(DateTime, int)> _downSamples = [];
  final List<(DateTime, int)> _upSamples = [];

  void _pushSample(List<(DateTime, int)> samples, int bytes) {
    samples.add((DateTime.now(), bytes));
    if (samples.length > 5) samples.removeAt(0);
  }

  /// Bytes per second across the samples in [samples], or null while the
  /// window is too short to divide by.
  num? _windowRate(List<(DateTime, int)> samples, int bytes) {
    if (samples.length < 2) return null;
    final first = samples.first;
    final seconds =
        DateTime.now().difference(first.$1).inMilliseconds / 1000;
    if (seconds < 0.5) return null;
    final delta = bytes - first.$2;
    if (delta < 0) return null;
    return delta / seconds;
  }
  String _sessionLabel = '00:00:00';
  String _downRateLabel = '—';
  DateTime? _lastRateLogAt;
  String _upRateLabel = '—';
  String _clockLabel = _localClock();
  String _preparedLabel = '';

  static String _localClock() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(now.hour)}:${two(now.minute)}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    log.addLog('[MainScreen] initState');
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    Future.microtask(_loadPrepared);
  }

  /// The relay that last carried this network. Shown while idle so the first
  /// tap starts from a known-good endpoint instead of a blank slate.
  Future<void> _loadPrepared() async {
    try {
      final relay = await RelayMemory.recall();
      final name = relay?.displayName ?? '';
      if (!mounted || name == _preparedLabel) return;
      setState(() => _preparedLabel = name);
    } catch (_) {}
  }

  /// Carrier switched Wi-Fi ⇄ cellular while the app was open. Old latency
  /// numbers describe the previous path, so they are dropped instead of
  /// re-measured: the user came back to connect, not to watch a sweep.
  Future<void> _onNetworkChanged() async {
    log.addLog('[MainScreen] Network changed; dropping stale latency');
    unawaited(_loadPrepared());
    ref.read(serverPingProvider.notifier).invalidate();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_vpnInitialized) {
      _vpnInitialized = true;
      _initVpnController();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _restoreLiveTunnel();
      if (ref.read(connectionStateProvider).status ==
          ConnectionStatus.connected) {
        _vpnController?.verifyConnectionNow();
      } else {
        unawaited(ref.read(ipWhoProvider.notifier).refresh(before: true));
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _initVpnController() async {
    log.addLog('[MainScreen] Initializing VPN controller...');
    final container = ProviderScope.containerOf(context);
    _vpnController = VpnController();
    try {
      await _vpnController!.initialize(container);
      log.addLog('[MainScreen] VPN controller initialized successfully');
      // Resolve a server persisted from a previous launch against the freshly
      // loaded catalog so the user's pick survives restarts.
      if (ref.read(selectedServerProvider) == null) {
        final savedIp = await SelectedServerNotifier.savedIp();
        if (savedIp != null) {
          final catalog = ref.read(serversProvider).valueOrNull ??
              const <VpnServer>[];
          for (final server in catalog) {
            if (server.ip == savedIp) {
              unawaited(
                ref.read(selectedServerProvider.notifier).select(server),
              );
              break;
            }
          }
        }
      }
      final picked = ref.read(selectedServerProvider);
      if (picked != null) _applyServerConfig(picked);
      await _restoreLiveTunnel();
      await _connectIfLaunchRequested();
      // Auto-connect: if enabled and nothing is live, start a tunnel.
      if (ref.read(autoConnectProvider) &&
          ref.read(connectionStateProvider).status ==
              ConnectionStatus.disconnected) {
        log.addLog('[MainScreen] Auto-connect enabled; connecting');
        await _onConnectPressed();
      }
    } catch (e, stackTrace) {
      log.addLog('[MainScreen] VPN Controller init error: $e');
      log.addLog('[MainScreen] Stack trace: $stackTrace');
    }
  }

  bool _restoringTunnel = false;
  bool _restoreAgain = false;

  /// One restore at a time. This runs from launch initialisation and from
  /// every resume, and each pass awaits the session store and the platform
  /// channel; two overlapping passes let the older read publish the newer
  /// state, which is how the orb ends up contradicting Android's VPN key. A
  /// resume that arrives mid-pass is remembered and runs once the current one
  /// lands, so nothing is lost by serialising.
  Future<void> _restoreLiveTunnel() async {
    if (_restoringTunnel) {
      _restoreAgain = true;
      return;
    }
    _restoringTunnel = true;
    try {
      await _restoreLiveTunnelOnce();
    } finally {
      _restoringTunnel = false;
      if (_restoreAgain) {
        _restoreAgain = false;
        unawaited(_restoreLiveTunnel());
      }
    }
  }

  Future<void> _restoreLiveTunnelOnce() async {
    final current = ref.read(connectionStateProvider).status;
    if (current == ConnectionStatus.disconnecting) return;
    if (RealityEngine.instance.isSessionActive) {
      await _restoreRealityTunnel();
      return;
    }
    // This runs from a lifecycle callback, so a platform-channel exception
    // must never escape as an unhandled async error. If neither engine can be
    // asked, treat the tunnel as unverified rather than claiming it is up.
    var tunnel = SoftEtherStatus.down;
    try {
      tunnel = await SoftEtherVpn.status();
    } catch (e) {
      log.addLog('[MainScreen] SoftEther status failed on resume: $e');
    }
    var engine = ConnectionStatus.disconnected;
    try {
      engine = await VpnService().getStatus();
    } catch (e) {
      log.addLog('[MainScreen] Engine status failed on resume: $e');
    }
    final live =
        tunnel.isLive || engine == ConnectionStatus.connected;
    if (!mounted) return;
    if (!live) {
      // The UI process and the tunnel do not share a lifetime: XrayVPNService
      // runs in `:RunSoLibXrayDaemon` and keeps forwarding after Android
      // restarts the app, so "this process has no session" is not evidence
      // that the tunnel died. Ask the framework before contradicting the OS
      // status bar, and keep the relay record if the tunnel is still ours.
      final session = await VpnSessionStore.read();
      final system = await querySystemVpnState();
      if (!mounted) return;
      final orphan = TunnelLiveness.classify(
        system,
        realitySessionRecorded: session != null,
      );
      if (orphan == OrphanTunnel.reality && session != null) {
        await _adoptOrphanRealityTunnel(session);
        return;
      }
      final latest = ref.read(connectionStateProvider).status;
      if (latest == ConnectionStatus.connected) {
        if (orphan == OrphanTunnel.otherOwner) {
          log.addLog(
            '[MainScreen] Another app owns the active VPN; our tunnel is gone',
          );
        } else if (orphan == OrphanTunnel.ours) {
          // Ours, but not forwarding: the honest claim is still disconnected.
          // The interface stays installed (a deliberate kill switch must not be
          // lifted by a resume), and the session record survives so the next
          // connect retries the relay this network was already using.
          log.addLog(
            '[MainScreen] Our own TUN is still held but carrying no traffic; '
            'keeping the relay record',
          );
        }
        final notifier = ref.read(connectionStateProvider.notifier);
        notifier.holdEngineEvents(false);
        notifier.setDisconnected();
        ref.read(connectedRelayProvider.notifier).state = null;
        ref.read(softEtherHostProvider.notifier).state = null;
        _connectedAt = null;
        log.addLog('[MainScreen] Cleared stale connected state');
      } else if (latest == ConnectionStatus.disconnected ||
          latest == ConnectionStatus.error ||
          latest == ConnectionStatus.noInternet) {
        // The tunnel is really gone. Drop the persisted relay too, so a later
        // session cannot inherit the country of a dead one.
        if (TunnelLiveness.clearsSessionOnRestart(
          system,
          realitySessionRecorded: session != null,
        )) {
          await VpnSessionStore.clear();
        }
      }
      return;
    }
    if (ref.read(connectionStateProvider).status ==
        ConnectionStatus.disconnecting) {
      return;
    }
    final session = await VpnSessionStore.read();
    if (!mounted) return;
    final notifier = ref.read(connectionStateProvider.notifier);
    notifier.adoptLiveTunnel(holdEngine: tunnel.isLive);
    final label = session?.label.isNotEmpty == true
        ? session!.label
        : (tunnel.host.isNotEmpty ? tunnel.host : null);
    if (label != null) {
      ref.read(softEtherHostProvider.notifier).state = label;
    }
    if (session != null) {
      final relay = RelayTarget(
        dial: session.host,
        sni: tunnel.host,
        countryCode: session.countryCode,
        countryName: session.countryName,
        source: 'restored',
      );
      if (relay.countryCode.isNotEmpty || relay.countryName.isNotEmpty) {
        ref.read(connectedRelayProvider.notifier).state = relay;
      }
      _connectedAt = DateTime.fromMillisecondsSinceEpoch(session.startedMs);
      _updateSession();
    }
    if (ref.read(connectedRelayProvider) == null) {
      // A live tunnel with no persisted relay metadata is still live. Publish
      // an explicit unknown relay so the orb and the pill cannot disagree.
      ref.read(connectedRelayProvider.notifier).state = RelayTarget(
        dial: tunnel.host,
        sni: tunnel.host,
        source: 'restored',
      );
    }
    log.addLog('[MainScreen] Restored live tunnel ${label ?? tunnel.host}');
  }

  /// The REALITY engine still owns a native session (resume, or the app was
  /// backgrounded while connected). Its status stream is authoritative, so
  /// re-adopt it instead of asking SoftEther/OpenVPN, which are idle and
  /// would report the tunnel as dead.
  Future<void> _restoreRealityTunnel() async {
    final session = await VpnSessionStore.read();
    if (!mounted) return;
    final relays = await _realityRelaysSafe();
    final match = RealityCatalog.findByHost(relays, session?.host);
    ref.read(connectionStateProvider.notifier).adoptRealityTunnel();
    if (match != null) {
      ref.read(connectedRelayProvider.notifier).state = match.toTarget(
        source: 'restored',
      );
      ref.read(softEtherHostProvider.notifier).state =
          '${match.displayName} · ${match.host}';
    } else if (session != null) {
      ref.read(connectedRelayProvider.notifier).state = RelayTarget(
        dial: session.host,
        sni: session.host,
        countryCode: session.countryCode,
        countryName: session.countryName,
        source: 'restored',
        trustTier: TrustTier.community,
      );
      ref.read(softEtherHostProvider.notifier).state = session.label;
    }
    if (session != null) {
      _connectedAt = DateTime.fromMillisecondsSinceEpoch(session.startedMs);
      _updateSession();
    }
    log.addLog(
      '[MainScreen] Restored live REALITY tunnel '
      '${match?.endpoint ?? session?.host ?? ''}',
    );
  }

  /// Re-adopts a REALITY tunnel the daemon survived without us.
  ///
  /// Without this the app contradicts the OS: the key icon says connected, the
  /// orb says disconnected, and Disconnect cannot stop what it cannot see.
  Future<void> _adoptOrphanRealityTunnel(VpnSessionSnapshot session) async {
    final relays = await _realityRelaysSafe();
    if (!mounted) return;
    final match = RealityCatalog.findByHost(relays, session.host);
    await RealityEngine.instance.adoptDaemonSession(relay: match);
    if (!mounted) return;
    log.addLog(
      '[MainScreen] Adopted REALITY tunnel the daemon held across a restart',
    );
    await _restoreRealityTunnel();
    if (!mounted) return;
    _vpnController?.verifyConnectionNow();
  }

  Future<List<RealityRelay>> _realityRelaysSafe() async {
    final cached = ref.read(realityRelaysProvider).valueOrNull;
    if (cached != null) return cached;
    try {
      return await RealityCatalog.load();
    } catch (e) {
      log.addLog('[MainScreen] REALITY catalog unavailable: $e');
      return const <RealityRelay>[];
    }
  }

  void _applyServerConfig(VpnServer server) {
    final ctrl = _vpnController;
    if (ctrl == null) return;
    try {
      final config = utf8.decode(base64.decode(server.openVpnConfigBase64));
      ctrl.selectServerConfig(
        config,
        '${server.displayCountry} · ${server.ip}',
        hostName: server.hostName,
        ip: server.ip,
        countryCode: server.countryShort,
        countryName: server.displayCountry,
      );
    } catch (e) {
      log.addLog('[MainScreen] ERROR decoding server config: $e');
      unawaited(ref.read(selectedServerProvider.notifier).select(null));
      ctrl.clearServerConfig();
    }
  }

  void _tick() {
    if (!mounted) return;
    try {
      _updateSession();
    } on FlutterError {
      // Element deactivated mid route transition; the next tick catches up.
    }
  }

  void _updateSession() {
    final cs = ref.read(connectionStateProvider);
    final clock = _localClock();
    if (cs.status == ConnectionStatus.connected) {
      _connectedAt ??= DateTime.now();
      final session = formatDuration(DateTime.now().difference(_connectedAt!));
      final byteIn = cs.totalDownload;
      _pushSample(_downSamples, byteIn);
      final downRate = _windowRate(_downSamples, byteIn);
      final down = downRate == null ? _downRateLabel : formatMbps(downRate);
      final nowForLog = DateTime.now();
      final lastLog = _lastRateLogAt;
      if (lastLog == null ||
          nowForLog.difference(lastLog) >= const Duration(seconds: 10)) {
        _lastRateLogAt = nowForLog;
        log.addLog(
          '[MainScreen] rate in=${byteIn}B samples=${_downSamples.length} '
          'down=$down out=${cs.totalUpload}B hasUp=${cs.hasUpload} '
          'up=$_upRateLabel',
        );
      }

      String up;
      if (!cs.hasUpload) {
        up = '—';
        _upSamples.clear();
      } else {
        _pushSample(_upSamples, cs.totalUpload);
        final upRate = _windowRate(_upSamples, cs.totalUpload);
        up = upRate == null ? _upRateLabel : formatMbps(upRate);
      }

      if (session != _sessionLabel ||
          down != _downRateLabel ||
          up != _upRateLabel ||
          clock != _clockLabel) {
        setState(() {
          _sessionLabel = session;
          _downRateLabel = down;
          _upRateLabel = up;
          _clockLabel = clock;
        });
      }
    } else if (_connectedAt != null ||
        _sessionLabel != '00:00:00' ||
        _downRateLabel != '—' ||
        _upRateLabel != '—' ||
        _clockLabel != clock) {
      _connectedAt = null;
      _downSamples.clear();
      _upSamples.clear();
      setState(() {
        _sessionLabel = '00:00:00';
        _downRateLabel = '—';
        _upRateLabel = '—';
        _clockLabel = clock;
      });
    }
  }

  /// Set only when the process is launched with `--bulb-connect`.
  Future<void> _connectIfLaunchRequested() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('bulb_autoconnect') != true) return;
    await prefs.setBool('bulb_autoconnect', false);
    log.addLog('[MainScreen] Launch requested connect');
    if (!mounted) return;
    await _onConnectPressed();
  }

  /// The moment of value: the tunnel just came up for the first time.
  /// Premium state may still be loading, so wait briefly for RevenueCat to
  /// settle before deciding to show the trial prompt.
  Future<void> _maybePromptTrial() async {
    for (var i = 0; i < 5; i++) {
      final premium = ref.read(premiumProvider);
      if (premium.isSettled) {
        // Prompt only when the paywall can actually sell a trial. Otherwise
        // the user lands on a screen that says the store is not connected.
        if (!premium.isActive &&
            premium.isConfigured &&
            premium.hasProducts) {
          await maybeShowTrialPrompt(context);
        }
        return;
      }
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) return;
    }
  }

  Future<void> _onConnectPressed() async {
    log.addLog('[MainScreen] Orb pressed');
    if (_vpnController == null) {
      await _initVpnController();
    }
    if (_vpnController == null) {
      log.addLog('[MainScreen] ERROR: VPN controller still null after init');
      return;
    }
    try {
      await _vpnController!.handleConnectionButton();
    } catch (e, stackTrace) {
      log.addLog('[MainScreen] ERROR in handleConnectionButton: $e');
      log.addLog('[MainScreen] Stack trace: $stackTrace');
    }
  }

  String _ipLocationLabel(PublicIpInfo info) {
    final parts = [
      info.city,
      info.region,
      info.country,
    ].where((s) => s.trim().isNotEmpty);
    if (parts.isEmpty) return info.isp;
    return info.isp.trim().isEmpty
        ? parts.join(', ')
        : '${parts.join(', ')} · ${info.isp}';
  }

  void _openVpnGate() {
    final selected = ref.read(selectedServerProvider)?.ip ==
        VpnGateRelay.featured.ip;
    showVpnGateSheet(
      context,
      onConnectInApp: _connectVpnGate,
      onSelectInApp: _selectVpnGate,
      selected: selected,
    );
  }

  void _selectVpnGate() {
    unawaited(ref.read(selectedServerProvider.notifier).select(VpnGateRelay.featured));
  }

  void _connectVpnGate() {
    unawaited(ref.read(selectedServerProvider.notifier).select(VpnGateRelay.featured));
    _onConnectPressed();
  }

  @override
  Widget build(BuildContext context) {
    final cs = ref.watch(connectionStateProvider);
    final selected = ref.watch(selectedServerProvider);
    final pingState = ref.watch(serverPingProvider);
    // Watching also boots the Remote Config fetch; ads stay off by default and
    // disappear for Premium accounts.
    final adsEnabled =
        ref.watch(adsEnabledProvider) && ref.watch(adsVisibleProvider);
    final catalog =
        ref.watch(serversProvider).valueOrNull ?? const <VpnServer>[];
    final fastest = _fastestServer(catalog, pingState.byIp);
    final connectedRelay = ref.watch(connectedRelayProvider);
    final exitIp = ref.watch(exitIpProvider);
    final beforeIp = ref.watch(
      ipWhoProvider.select((state) => state.before?.ip),
    );
    // Both engines keep this app inside its own TUN (the SoftEther session
    // socket is exempted through protect()), so the in-app lookup travels
    // through the tunnel and reports the real exit. The pre-tunnel address
    // must never be labelled as the exit.
    final visibleExit =
        exitIp != null && exitIp.ip.isNotEmpty && exitIp.ip != beforeIp
        ? exitIp
        : null;
    // Evidence trail for the row the user sees: log it once per value so a
    // stale pre-tunnel address cannot hide behind an unlogged build.
    if (visibleExit != null && visibleExit.ip != _shownExitIp) {
      _shownExitIp = visibleExit.ip;
      log.addLog('[MainScreen] Showing exit IP ${visibleExit.ip}');
    }
    final ipWho = ref.watch(ipWhoProvider);
    final status = cs.status;
    final live = status == ConnectionStatus.connected;
    final afterInfo = ipWho.after;
    final afterMatches =
        visibleExit != null &&
        afterInfo != null &&
        afterInfo.ip == visibleExit.ip;
    // With no tunnel the row shows the address this device already uses. The
    // old copy ("IP not available yet") read like a broken lookup even when the
    // lookup was fine and there was simply no exit to report.
    final beforeInfo = ipWho.before;
    final shownIp = live ? (visibleExit?.ip ?? '') : (beforeInfo?.ip ?? '');
    final shownLocation = live
        ? (visibleExit == null
              ? 'checking exit…'
              : (afterMatches ? _ipLocationLabel(afterInfo) : visibleExit.loc))
        : (beforeInfo == null ? '' : _ipLocationLabel(beforeInfo));
    final shownIsp = live
        ? (afterMatches ? afterInfo.isp : '')
        : (beforeInfo?.isp ?? '');

    // Push server picks into the controller.
    ref.listen(selectedServerProvider, (prev, next) {
      if (next == null) {
        _vpnController?.clearServerConfig();
      } else {
        _applyServerConfig(next);
      }
      final live = ref.read(connectionStateProvider).status;
      if (prev?.ip != next?.ip &&
          (live == ConnectionStatus.connected ||
              live == ConnectionStatus.connecting)) {
        _vpnController?.reconnect();
      }
    });
    // Track session start/stop precisely on transitions.
    ref.listen(connectionStateProvider.select((s) => s.status), (prev, next) {
      if (next == ConnectionStatus.analyzing &&
          prev != ConnectionStatus.analyzing) {
        HapticFeedback.selectionClick();
      }
      if (next == ConnectionStatus.connected &&
          prev != ConnectionStatus.connected) {
        HapticFeedback.mediumImpact();
        // An adopted or restored tunnel already stamped the real session start
        // from the persisted record. The status edge lands after that write,
        // so overwriting here would restart the clock on every resume and show
        // a session that never began.
        _connectedAt ??= DateTime.now();
        _downSamples.clear();
        _upSamples.clear();
        unawaited(_maybePromptTrial());
      } else if (prev == ConnectionStatus.connected &&
          next != ConnectionStatus.connected) {
        _connectedAt = null;
        _shownExitIp = null;
        _downSamples.clear();
        _upSamples.clear();
        setState(() {
          _sessionLabel = '00:00:00';
          _downRateLabel = '—';
          _upRateLabel = '—';
        });
      }
      if (next == ConnectionStatus.disconnected ||
          next == ConnectionStatus.error ||
          next == ConnectionStatus.noInternet) {
        ref.read(connectTraceProvider.notifier).state = null;
        unawaited(_loadPrepared());
      }
    });
    // Latency belongs to the carrier path, not to the app session.
    ref.listen(networkFingerprintProvider, (prev, next) {
      final before = prev?.valueOrNull;
      final after = next.valueOrNull;
      if (before == null || after == null || before == after) return;
      unawaited(_onNetworkChanged());
    });

    final phase = airPhaseFor(status);
    final stage = connectStageFor(phase);
    final trace = ref.watch(connectTraceProvider);
    final witness = stage == null ? null : trace?.witness;
    // "Connected" is an engine claim. The label may say traffic is confirmed
    // only while a probe through the TUN succeeded recently; otherwise it
    // says what is actually happening (the watchdog is checking).
    final proof = ref.watch(dataProofProvider);
    final proofAge = proof == null ? null : DateTime.now().difference(proof.at);
    final proofFresh =
        proofAge != null && !proofAge.isNegative && proofAge.inSeconds <= 45;
    // In allow mode only the selected packages enter the tunnel, so this app's
    // own probe leaves through the carrier and a byte proof can never arrive.
    // The native flags the engine reconciles every second are the authority on
    // that configuration, so the line names the route instead of promising a
    // check that cannot happen.
    final allowOnly =
        ref.watch(splitTunnelProvider).appliedMode == TunnelMode.allow;
    // While live, the row must name the place traffic actually leaves from.
    // The relay's catalog country is a claim of the operator, not the exit: a
    // Romania relay can forward to a Japanese address. When the ipwho.is record
    // matches the measured exit IP, that lookup is the answer.
    final exitPlace = afterMatches
        ? [
            afterInfo.country.trim(),
            afterInfo.city.trim(),
          ].where((part) => part.isNotEmpty).join(' · ')
        : '';
    // While live, only the relay that the native session reports may be shown.
    // The picker and the "fastest" hint are not evidence of where traffic exits.
    final relayLabel = live
        ? (exitPlace.isNotEmpty
              ? exitPlace
              : (connectedRelay?.displayName ?? 'Connected relay'))
        : (selected?.publicLabel ??
              (fastest != null
                  ? 'Auto · ${fastest.publicLabel}'
                  // The catalog is still loading. Saying "Auto" with no relay
                  // behind it reads like a setting; this reads like work.
                  : 'Finding a fast relay…'));
    final connectedServer = live
        ? _serverForDial(connectedRelay?.dial, catalog)
        : null;
    final tierServer = live ? connectedServer : (selected ?? fastest);
    // A community REALITY host is never in the VPN Gate catalog, so the relay
    // itself is the only source that can say who operates the exit.
    final liveTier = connectedRelay?.trustTier ?? connectedServer?.trustTier;
    final pingServer = live ? connectedServer : (selected ?? fastest);
    final measured = pingServer == null ? null : pingState.byIp[pingServer.ip];
    final flagCode =
        (live && afterMatches ? afterInfo.countryCode : null) ??
        (live ? connectedRelay?.code : null) ??
        _countryCode(selected ?? fastest) ??
        '';
    final detail = switch (status) {
      ConnectionStatus.disconnected => 'Ready when you are.',
      ConnectionStatus.loading => 'Getting ready…',
      ConnectionStatus.connecting => 'Finding a fast path…',
      ConnectionStatus.analyzing => 'Almost there…',
      ConnectionStatus.connected =>
        proofFresh
            ? "You're protected"
            : allowOnly
            ? 'Protected · selected apps only'
            : 'Checking your traffic…',
      ConnectionStatus.disconnecting => 'Disconnecting…',
      ConnectionStatus.error =>
        cs.errorDetail ?? "Couldn't connect on this network. Try again.",
      ConnectionStatus.noInternet => "You're offline",
    };

    final state = HomeViewState(
      phase: phase,
      statusTitle: phase.word,
      statusDetail: detail,
      networkLabel: _networkLabel(
        ref.watch(networkFingerprintProvider).valueOrNull ?? '',
      ),
      clockLabel: live ? _sessionLabel : _clockLabel,
      pingLabel: measured?.status == PingStatus.ok ? '${measured!.ms}' : '—',
      downLabel: live ? _downRateLabel : '—',
      upLabel: live && cs.hasUpload ? _upRateLabel : '—',
      trafficLabel: formatVolume(live ? cs.totalDownload : 0),
      protocolLabel: live ? cs.protocol.label : 'Automatic',
      relayLabel: relayLabel,
      exitIp: shownIp,
      exitLocation: shownLocation,
      exitIsp: shownIsp,
      ipLoading: !live && beforeInfo == null,
      flagCode: flagCode,
      trustTier: live ? liveTier : tierServer?.trustTier,
      live: live,
      proven: proofFresh,
      proofAge: proofAge,
      measuring: false,
      tight: MediaQuery.sizeOf(context).height < 740,
      connectStage: stage,
      busyWitness: witness,
    );

    // Iranian ISPs blackhole Google's ad hosts, so the request is retried
    // whenever the tunnel goes live. The strip is only asked for when it is
    // both enabled and loadable; when it is not, the tariff sheet keeps its
    // third line.
    final sponsored = adsEnabled && AdConfig.canRequestAds
        ? AdBanner(key: ValueKey('ad-$live'), horizontalInset: 0)
        : null;

    return HomeScreen(
      state: state,
      onConnect: _onConnectPressed,
      onOpenRelays: () => showServerSheet(context),
      onOpenVpnGate: _openVpnGate,
      banner: sponsored,
    );
  }

  VpnServer? _serverForDial(String? dial, List<VpnServer> catalog) {
    if (dial == null || dial.isEmpty) return null;
    for (final server in catalog) {
      if (server.ip == dial) return server;
    }
    return null;
  }

  String? _countryCode(VpnServer? server) {
    if (server == null) return null;
    final code = server.countryShort.trim().toLowerCase();
    return code.length == 2 ? code : null;
  }

  String _networkLabel(String fingerprint) {
    if (fingerprint.startsWith('wifi:')) {
      final parts = fingerprint.split(':');
      return parts.length >= 3 && parts[2].isNotEmpty
          ? 'Wi-Fi · ${parts[2]}'
          : 'Wi-Fi';
    }
    if (fingerprint.startsWith('cell:')) return 'Mobile';
    if (fingerprint.startsWith('eth:')) return 'Ethernet';
    if (fingerprint == 'offline') return 'Offline';
    return 'Network';
  }

  VpnServer? _fastestServer(
    List<VpnServer> servers,
    Map<String, ServerPing> byIp,
  ) {
    final ranked = sortByMeasuredPing(servers, byIp);
    for (final server in ranked) {
      final ping = byIp[server.ip];
      if (ping != null && ping.status == PingStatus.ok) return server;
    }
    return ranked.isEmpty ? null : ranked.first;
  }
}
