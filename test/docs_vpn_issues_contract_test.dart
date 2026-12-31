import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Source-level regression tests for the rules recorded in `docs/vpn-issues.md`
/// and `docs/connection-solutions.md`.
///
/// Those catalogs close with a list of things that must never come back: an
/// 8s SoftEther cancel, a `sslDebug=3` shipping build, a SoftEther dial
/// outside the published 443 contract, a second engine racing the first.
/// The OpenVPN engine itself was removed (AGPL-3.0 vs closed-source
/// distribution); the dial-order tests now pin REALITY first with the
/// native SoftEther tunnel as the only fallback. None of them
/// are visible to a Dart unit test — they live in Kotlin, Swift, an Xcode
/// project and an Android manifest — so nothing was actually enforcing them
/// except the prose. Each rule below is one assertion against the shipped
/// source, and each names the failure it prevents so a red test points at the
/// incident rather than the string.
///
/// These are deliberately cheap substring/shape checks, not parses. They will
/// fail on a legitimate refactor that moves a constant; that is the intended
/// cost, because the alternative is discovering the regression on an Iranian
/// carrier at 3am.
void main() {
  String read(String path) {
    final file = File(path);
    expect(file.existsSync(), isTrue, reason: '$path disappeared');
    return file.readAsStringSync();
  }

  late final String softEtherKt;
  late final String mainActivityKt;
  late final String controller;
  late final String manifest;
  late final String appGradle;
  late final String iosProvider;
  late final String macosProvider;
  late final String iosSession;
  late final String macosSession;
  late final String softetherDart;

  setUpAll(() {
    softEtherKt = read(
      'android/app/src/main/kotlin/app/bulbvpn/com/SoftEtherVpnService.kt',
    );
    mainActivityKt = read(
      'android/app/src/main/kotlin/app/bulbvpn/com/MainActivity.kt',
    );
    controller = read('lib/modules/core/vpn_controller.dart');
    manifest = read('android/app/src/main/AndroidManifest.xml');
    appGradle = read('android/app/build.gradle.kts');
    iosProvider = read('ios/PacketTunnel/PacketTunnelProvider.swift');
    macosProvider = read('macos/PacketTunnel/PacketTunnelProvider.swift');
    iosSession = read('ios/PacketTunnel/SoftEtherSession.swift');
    macosSession = read('macos/PacketTunnel/SoftEtherSession.swift');
    softetherDart = read('lib/modules/core/softether_vpn.dart');
  });

  group('budgets that were shortened into a bug', () {
    // Android LTE: a budget capped at 8s cancelled the handshake at ~8.0s
    // (`SOFTETHER_ERR_CANCELLED`, -12) while DHCP alone needed ~9s.
    test('SoftEther dials with the full 28s, never an 8s cap', () {
      final calls = RegExp(
        r'connectWithDeadline\([^,]+,\s*(\d+)_?(\d*)\)',
      ).allMatches(softEtherKt).toList();
      expect(calls, isNotEmpty, reason: 'no deadline-bounded dial found');
      for (final call in calls) {
        final ms = int.parse('${call.group(1)}${call.group(2)}');
        expect(
          ms,
          greaterThanOrEqualTo(16_000),
          reason: 'SoftEther budget dropped to ${ms}ms — the 8s cancel bug',
        );
      }
    });

    test('the deadline helper itself does not impose a shorter budget', () {
      final body = softEtherKt.substring(
        softEtherKt.indexOf('private fun connectWithDeadline'),
      );
      expect(
        body.substring(0, 900),
        contains('budgetMs'),
        reason: 'connectWithDeadline ignores its caller budget',
      );
    });

    // The 8s cut killed live REALITY handshakes on Android. Android dials
    // REALITY only now; the per-dial watchdog lives in the engine.
    test('the REALITY dial watchdog is at least 10s', () {
      final engine = read('lib/modules/core/reality/reality_engine.dart');
      final match = RegExp(
        r'connectTimeout\s*=\s*Duration\(seconds:\s*(\d+)\)',
      ).firstMatch(engine);
      expect(match, isNotNull);
      expect(int.parse(match!.group(1)!), greaterThanOrEqualTo(10));
    });

    // The press-level ceiling must outlive a full dial loop, not one dial.
    test('the Android connect budget is at least 60s', () {
      final match = RegExp(
        r'_androidConnectBudget\s*=\s*Duration\(seconds:\s*(\d+)\)',
      ).firstMatch(controller);
      expect(match, isNotNull);
      expect(int.parse(match!.group(1)!), greaterThanOrEqualTo(60));
    });

    // Docs: "Tuned; do not reintroduce 8s SoftEther cancel." The Apple dial
    // is bounded by the native stack now, not a Dart watchdog: the se library
    // gets a 20s connect budget and the DHCP wait ends at 12s.
    test(
      'the Apple SoftEther dial is bounded natively, above the DHCP wait',
      () {
        final match = RegExp(
          r'softether_set_connect_timeout\(created,\s*(\d+)\)',
        ).firstMatch(iosSession);
        expect(match, isNotNull);
        expect(int.parse(match!.group(1)!), greaterThanOrEqualTo(12000));
        // The Dart side of the connect call must not undercut the native
        // budget either (the file has other, shorter timeouts for probes).
        final at = softetherDart.indexOf("invokeMethod<dynamic>('connect'");
        expect(at, greaterThan(-1));
        final window = softetherDart.substring(at, at + 600);
        final dart = RegExp(
          r'\.timeout\(const Duration\(seconds:\s*(\d+)\)\)',
        ).firstMatch(window);
        expect(dart, isNotNull);
        expect(int.parse(dart!.group(1)!), greaterThanOrEqualTo(20));
      },
    );
  });

  group('dial order', () {
    // Fresh installs on 19 Oct: only the Mac reached the SoftEther session,
    // because everything else spent the whole budget on OpenVPN timeouts.
    // OpenVPN is gone entirely (AGPL-3.0 vs closed-source distribution).
    // Apple dials REALITY first, with the native SoftEther tunnel as the
    // single fallback before the press fails.
    // The macOS REALITY engine rejects the loopback SOCKS inbound
    // (INCOMPATIBLE_LOCAL_PROXY) on every dial, so macOS now skips it and
    // dials the native SoftEther tunnel directly. iOS keeps REALITY first.
    test('macOS dials SoftEther directly; iOS dials REALITY first', () {
      final macos = controller.indexOf(
        'if (Platform.isMacOS) {\n      // The macOS REALITY engine',
      );
      final ios = controller.indexOf('} else if (Platform.isIOS) {');
      expect(macos, greaterThan(-1), reason: 'the macOS branch disappeared');
      expect(ios, greaterThan(macos));
      final macosBranch = controller.substring(macos, ios);
      expect(
        macosBranch.contains('_tryAppleSoftEther(container'),
        isTrue,
        reason: 'macOS no longer dials SoftEther',
      );
      expect(
        macosBranch.contains('_tryReality(container'),
        isFalse,
        reason: 'the macOS REALITY retry storm came back',
      );
      final android = controller.indexOf('if (Platform.isAndroid)', ios);
      expect(android, greaterThan(ios));
      final iosBranch = controller.substring(ios, android);
      final reality = iosBranch.indexOf('_tryReality(container');
      final softEther = iosBranch.indexOf('_tryAppleSoftEther(container');
      expect(reality, greaterThan(-1));
      expect(softEther, greaterThan(reality));
      expect(controller.contains('openvpn_dart'), isFalse);
      expect(controller.contains('_attemptCandidate'), isFalse);
    });

    /// Android's failure mode was spending the whole 100s budget on one
    /// engine, then reporting that engine's error as if no other path
    /// existed. VPN Gate (SoftEther) is back: it is the path that carried
    /// real bytes on Iranian carriers, and it runs first unless this network
    /// already proved it throttles it.
    test('Android dials SoftEther and REALITY, never OpenVPN', () {
      final android = controller.indexOf('[VpnController] Android dial order:');
      final windows = controller.indexOf('if (Platform.isWindows)', android);
      expect(android, greaterThan(-1));
      expect(windows, greaterThan(android));
      final branch = controller.substring(android, windows);
      expect(branch.indexOf('_tryReality(container'), greaterThan(-1));
      expect(
        branch.contains('_tryAppleSoftEther'),
        isTrue,
        reason: 'Android lost its VPN Gate path again',
      );
      expect(branch.contains('openvpn'), isFalse);
      expect(
        branch.contains("'[VpnController] No tunnel on Android:"),
        isTrue,
        reason: 'Android can still fall out of both engines unreported',
      );
    });

    test(
      'a user stop during a handshake cannot hand the session to another engine',
      () {
        final gate = controller.indexOf(
          'if (_manualDisconnect) {\n      _log.addLog(\'[VpnController] Connect cancelled by user\');',
        );
        expect(
          gate,
          greaterThan(-1),
          reason: 'post-handshake intent re-check gone',
        );
      },
    );
  });

  group('OpenVPN 2.6 compatibility lines', () {
    final candidates = 'lib/modules/core/vpn_gate_candidates.dart';

    test('the 2.6 lines are injected for engines that need them', () {
      final src = read(candidates);
      for (final line in [
        'compat-mode 2.4.0',
        'data-ciphers AES-128-CBC',
        'provider legacy default',
      ]) {
        expect(
          src,
          contains(line),
          reason: '$line was dropped — AUTH stalls forever',
        );
      }
    });

    test('the same lines are stripped again for the Apple OpenVPN 3 stack', () {
      final src = read(candidates);
      expect(
        RegExp(
              r"^\s\*(compat-mode|data-ciphers|provider)\b",
              multiLine: true,
            ).hasMatch(src) ||
            src.contains(r"^\s*(compat-mode|data-ciphers|provider)\b"),
        isTrue,
        reason: 'the Apple strip regex is gone; 2.6 lines break OpenVPN 3',
      );
    });

    // No config text is built in Dart anymore; the VPN Gate credentials
    // live in the native dialers where the extension can read them.
    test(
      'credentials are compiled into the native engines, never prompted',
      () {
        expect(controller, isNot(contains('<auth-user-pass>')));
        expect(iosSession, contains('"VPNGATE", "vpn", "vpn"'));
        expect(macosSession, contains('"VPNGATE", "vpn", "vpn"'));
        expect(softEtherKt, contains('"VPNGATE", "vpn", "vpn"'));
      },
    );
  });

  group('Apple markers and extension hygiene', () {
    // The config-text marker flow is gone with the OpenVPN engine removal:
    // the Dart controller no longer builds profiles. The Apple extensions
    // still honour the markers for the config-driven path, and the Dart
    // dial sends the same host/sni/port keys the Android service reads.
    test('the Apple providers still read the bulb-host/bulb-sni markers', () {
      expect(iosProvider, contains('name: "bulb-host"'));
      expect(iosProvider, contains('name: "bulb-sni"'));
      expect(macosProvider, contains('name: "bulb-host"'));
      expect(macosProvider, contains('name: "bulb-sni"'));
    });

    test('the Dart side sends the exact keys the Android service reads', () {
      expect(softetherDart, contains("'host': dial"));
      expect(softetherDart, contains("'sni': sni"));
      expect(softetherDart, contains("'port': port"));
      expect(mainActivityKt, contains('argument<String>("host")'));
      expect(mainActivityKt, contains('argument<String>("sni")'));
      expect(mainActivityKt, contains('argument<Int>("port")'));
    });

    // sslDebug=3 jetsammed the iOS 16 packet tunnel extension.
    test('no shipping provider leaves sslDebug above 1', () {
      for (final src in [iosProvider, macosProvider]) {
        expect(
          src,
          contains('sslDebugLevel = 1'),
          reason: 'sslDebug dropped to a debug-only value',
        );
        expect(src, isNot(contains('sslDebugLevel = 3')));
      }
    });

    // A failed connect left the app-side socketpair ends open before the
    // plain retry, leaking two fds per attempt.
    test('a failed Apple attempt closes its socketpairs before retrying', () {
      expect(
        RegExp(
          r'softether_request_stop\(created\)[\s\S]{0,400}?closeTunnelFds\(\)',
        ).hasMatch(iosSession),
        isTrue,
        reason: 'the retry path leaked four fds per attempt again',
      );
      final partial = iosSession.substring(
        iosSession.indexOf('guard let download = Self.socketPair'),
      );
      expect(
        partial.substring(0, 400),
        contains('close(upload.0)'),
        reason: 'a partial socketpair failure leaked the half it opened',
      );
      expect(
        iosSession,
        contains('softether_set_default_route(created, false)'),
        reason: 'the library is installing routes into the sandbox again',
      );
    });
  });

  group('Android packaging and lifecycle', () {
    test(
      'native libs are extracted, or SoftEther/OpenVPN have nothing to load',
      () {
        expect(manifest, contains('android:extractNativeLibs="true"'));
        expect(appGradle, contains('useLegacyPackaging = true'));
      },
    );

    // Android: a second service instance used to null out the first one's
    // static handle and tear down a live tunnel.
    test('service teardown is identity-checked', () {
      final onDestroy = softEtherKt.substring(
        softEtherKt.indexOf('override fun onDestroy()'),
      );
      expect(
        onDestroy.substring(0, 600),
        contains('if (instance === this)'),
        reason: 'onDestroy clobbers a newer service instance again',
      );
    });

    // The Dart side gave up at 45s but left the native handshake running, so
    // a late success installed a tunnel Dart had already recorded as failed.
    test('the activity timeout stops native work', () {
      expect(mainActivityKt, contains('requestStop("timeout")'));
    });

    // Disconnecting while nativeConnect was in flight produced a SIGSEGV in
    // libsoftether_jni.so; handle/fd access must stay under the lock.
    test('session state is guarded and deferred destroy still runs', () {
      expect(softEtherKt, contains('private val sessionLock'));
      expect(softEtherKt, contains('@Volatile private var client'));
      expect(softEtherKt, contains('@Volatile private var tunFd'));
      expect(softEtherKt, contains('releaseAfterHandshake('));
      expect(
        softEtherKt,
        contains('nativeRequestStop'),
        reason: 'teardown is back to killing nativeConnect mid-flight',
      );
    });
  });

  group('exit IP honesty', () {
    // The app is deliberately *not* excluded from its own TUN any more (docs
    // D7), so an exit lookup that fails must never fall back to the carrier
    // address.
    test('the carrier address can never be presented as the exit', () {
      final main = read(
        'lib/modules/main/presentation/screens/main_screen.dart',
      );
      expect(
        main,
        contains('exitIp.ip != beforeIp'),
        reason: 'a BEFORE address can be labelled as the exit again',
      );
    });

    test('a split-tunnel session is not claimed as a measured exit', () {
      final main = read(
        'lib/modules/main/presentation/screens/main_screen.dart',
      );
      expect(
        main,
        contains('appliedMode'),
        reason:
            'the UI is back to trusting the editor intent over what applied',
      );
    });
  });

  group('relay selection', () {
    test('the SoftEther dial carries the probed port, 443 by default', () {
      expect(softetherDart, contains('int port = 443'));
      expect(controller, contains('port: target.port'));
    });

    // A country pick with 0 reachable listeners used to burn the whole budget
    // dialling known-dead hosts.
    test('a country pick with nothing reachable fails fast and says so', () {
      expect(controller, contains('No reachable SoftEther relay for'));
      expect(controller, contains('skipping SoftEther'));
    });

    test('a country pick still gets proven escape relays', () {
      expect(controller, contains("source: 'escape'"));
    });

    test('the VPN Gate catalog still carries the proven JP relays', () {
      final catalog = read('data/vpngate.json');
      expect(catalog, contains('219.100.37.105'));
      expect(catalog, contains('public-vpn-139.opengw.net'));
    });
  });

  group('liveness and the connected claim', () {
    test('the watchdog drops a session on 2 misses, not on a hunch', () {
      expect(
        RegExp(
          r'_watchdogMissesToDrop = (\d+)',
        ).firstMatch(controller)?.group(1),
        '2',
      );
    });

    test('an unanswered liveness query is never read as live', () {
      final liveness = read('lib/modules/core/tunnel_liveness.dart');
      expect(liveness, contains('querySystemVpnState'));
      expect(liveness, contains('OrphanTunnel'));
    });

    test('a network change while connected forces a clean redial', () {
      // The 20 Oct Irancell handover kept a session that was already routed
      // on the dead carrier; a green Connected with no egress followed.
      final handler = RegExp(
        r'if \(status == ConnectionStatus\.connected\) {\s*'
        r'_scheduleNetworkRedial\(\);\s*return;',
      );
      expect(
        handler.hasMatch(controller),
        isTrue,
        reason: 'a handover can adopt the old default route again',
      );
      final redial = RegExp(
        r'_scheduleNetworkRedial\(\{[\s\S]{0,1800}?'
        r'RealityEngine\.instance\.stop\(\)[\s\S]{0,600}?'
        r'SoftEtherVpn\.disconnect\(\)[\s\S]{0,600}?'
        r'_vpnService\.disconnect\(\)',
      );
      expect(
        redial.hasMatch(controller),
        isTrue,
        reason: 'the redial stopped tearing down all three engines first',
      );
    });

    test('the data-plane proof is cleared when the watchdog disarms', () {
      // A stale proof would let a later "adopted" session claim throughput
      // it never measured.
      expect(
        RegExp(
          r'void _disarmWatchdog\(\) \{[\s\S]{0,400}?'
          r'dataProofProvider\.notifier\)\.state = null;',
        ).hasMatch(controller),
        isTrue,
        reason: 'the disarm path no longer clears the proof',
      );
    });

    test('relay picks still spread across subnets', () {
      expect(
        controller,
        contains('final subnetCap = premium ? 3 : 2;'),
        reason:
            'the /24 cap was tightened back to one host, re-filling the '
            'budget with a single dead operator cluster',
      );
    });

    test('a dropped SoftEther tunnel releases the process VPN pin', () {
      // Emulator, 14 Dec: after a VPN Gate session dropped, the process stayed
      // bound to the VPN network SoftEtherVpnService.openTun() pinned. The TLS
      // sweep then reported 0 relays alive and nothing dialled until the app
      // process was restarted while the device still had working TCP.
      expect(
        RegExp(
          r'private fun openTun[\s\S]{0,4000}?bindProcessToNetwork\(vpnNetwork\)',
        ).hasMatch(softEtherKt),
        isTrue,
        reason: 'openTun no longer pins the process; the pin test is stale',
      );
      expect(
        RegExp(
          r'private fun releaseProcessPin\(\) \{[\s\S]{0,1600}?'
          r'bindProcessToNetwork\(null\)',
        ).hasMatch(softEtherKt),
        isTrue,
        reason: 'nothing clears the VPN network pin on teardown',
      );
      expect(
        RegExp(
          r'override fun onDestroy\(\)[\s\S]{0,900}?releaseProcessPin\(\)',
        ).hasMatch(softEtherKt),
        isTrue,
        reason: 'onDestroy can still leave the process pinned to a dead VPN',
      );
      expect(
        RegExp(
          r'disengageLockdown\(\)\s*releaseProcessPin\(\)\s*'
          r'stopForeground',
        ).hasMatch(softEtherKt),
        isTrue,
        reason: 'shutdown no longer releases the pin before stopping',
      );
      expect(
        RegExp(
          r'clearProcessBinding\(\);\s*'
          r'// One TUN only: a REALITY session',
        ).hasMatch(controller),
        isTrue,
        reason: 'a new dial does not clear a stale pin before probing',
      );
      expect(
        RegExp(
          r'static Future<void> clearProcessBinding\(\) async \{[\s\S]{0,500}?'
          r"invokeMethod<dynamic>\('unbindProcessFromVpn'\)",
        ).hasMatch(softetherDart),
        isTrue,
        reason: 'the Dart helper no longer calls unbindProcessFromVpn',
      );
    });

    test(
      'a kill-switch block is lifted before the dial measures the network',
      () {
        // Physical phone, 15 Dec: after a dropped dial, the kill-switch TUN
        // blocked the app's own connectivity check, TLS probes and TLS sweep,
        // so every retry measured 0 relays reachable and the UI showed
        // "Not connected" over a phone with no internet.
        expect(
          RegExp(
            r"invokeMethod<dynamic>\('releaseLockdown'\)",
          ).hasMatch(softetherDart),
          isTrue,
          reason: 'the Dart helper no longer calls releaseLockdown',
        );
        expect(
          mainActivityKt,
          contains('"releaseLockdown" ->'),
          reason: 'the activity no longer exposes releaseLockdown',
        );
        expect(
          softEtherKt,
          contains('fun releaseLockdown(context: Context)'),
          reason: 'the service has no static releaseLockdown',
        );
        final inConnect = RegExp(
          r'await SoftEtherVpn\.releaseLockdown\(\);[\s\S]{0,80}?'
          r'final networkIsConnected = await NetworkStatus\.checkConnectivity\(\);',
        );
        expect(
          inConnect.hasMatch(controller),
          isTrue,
          reason: 'a connect can still start probing behind a stale block',
        );
        expect(
          controller,
          contains('Releasing stale kill-switch block: no tunnel is up'),
          reason: 'an idle app can leave the phone blocked with no tunnel up',
        );
      },
    );

    test('an engine handover neither locks down nor drops the next relay', () {
      // Physical phone, 15 Dec: the SoftEther phase was cut mid-handshake;
      // shutdown("fallback") engaged the kill-switch TUN, which blocked the
      // REALITY data probes, and the capped dial ended the phase even though
      // the proven RO relay was still waiting for its turn.
      expect(
        softEtherKt,
        contains('val effectiveReason = when {'),
        reason: 'a stopped handshake can still re-arm the blocking TUN',
      );
      expect(
        softEtherKt,
        contains('else -> "connect_failed"'),
        reason: 'a handshake that never came up is treated as a live drop',
      );
      expect(
        controller,
        contains('final ordered = _foreignFirst(_anchorFirst(usable, rtt));'),
        reason: 'relays dialled in this press are dropped before the dial loop',
      );
      expect(
        controller,
        contains('Kill switch armed after failed connect'),
        reason: 'a fully failed press leaves the phone open with kill switch on',
      );
      expect(
        RegExp(
          r"SoftEtherVpn\.disconnect\(reason: 'fallback'\);[\s\S]{0,500}?"
          r'await SoftEtherVpn\.releaseLockdown\(\);',
        ).hasMatch(controller),
        isTrue,
        reason: 'REALITY starts its data probes behind the failed phase lock',
      );
      expect(
        controller,
        contains('if (cap != null && cap < AndroidDialPolicy.minimumDialWindow)'),
        reason: 'a dial is still cut under the measured handshake window',
      );
      expect(
        RegExp(
          r"result\.detail == 'phase cap'\)[\s\S]{0,900}?"
          r'if \(phaseBudget != null && watch\.elapsed >= phaseBudget\) return false;'
          r'[\s\S]{0,500}?continue(?: targetsLoop)?;',
        ).hasMatch(controller),
        isTrue,
        reason: 'a dial cap still abandons the phase with time left',
      );
      expect(
        controller,
        contains("int anchorRank(RelayTarget t) =>"),
        reason: 'a merely TLS-reachable relay outranks a proven one again',
      );
    });

    test('the tunnel resolves through public DNS, not the dead hub proxy', () {
      // Physical phone, 15 Dec: the tunnel handed Android the hub gateway DNS
      // 10.211.254.254, which did not answer through the relay. Every in-app
      // HTTP probe hung for its whole deadline while traffic flowed, so the
      // data gate threw away a working RO tunnel as dead.
      expect(softEtherKt, contains('builder.addDnsServer("8.8.8.8")'));
      expect(softEtherKt, contains('builder.addDnsServer("1.1.1.1")'));
      expect(
        RegExp(
          r'if \(gatewayDns\.isNotEmpty[^}]*?builder\.addDnsServer\(gatewayDns\)',
        ).hasMatch(softEtherKt),
        isFalse,
        reason: 'the hub DNS proxy is back as a resolver',
      );
      expect(
        controller,
        contains('static const _softEtherProbeTimeout = Duration(seconds: 3);'),
        reason: 'a 1s TLS probe marks a distant working relay dead',
      );
      expect(
        controller,
        contains("if (!pinnedReality && fallback.softEtherDials > 0) {"),
        reason: 'a failed REALITY phase never falls back to VPN Gate',
      );
    });

    test('recovery never redials over a session that is up or being judged', () {
      // Emulator, 2 Nov: OpenVPN reached Connected with 64 KiB proven and the
      // pending recovery timer tore it down anyway. The throughput probe is
      // unawaited, so `_connect` returned while the claim was still `analyzing`
      // and counted that as a failed press.
      final entry = RegExp(
        r'void _scheduleRecovery\(\) \{[\s\S]{0,700}?holdsLiveSession\(',
      );
      expect(
        entry.hasMatch(controller),
        isTrue,
        reason: 'a live session opened a recovery ladder',
      );
      final fire = RegExp(
        r'_recoveryTimer = Timer[\s\S]{0,3000}?'
        r'final nowStatus = container\.read\(connectionStateProvider\)\.status;'
        r'[\s\S]{0,400}?holdsLiveSession\(nowStatus\)[\s\S]{0,500}?'
        r'Auto-reconnect \$attempt',
      );
      expect(
        fire.hasMatch(controller),
        isTrue,
        reason: 'the guard is read before the awaits and never re-taken',
      );
      final afterDial = RegExp(
        r'if \(holdsLiveSession\(status\)\) \{\s*'
        r'_autoReconnects = 0;',
      );
      expect(
        afterDial.hasMatch(controller),
        isTrue,
        reason: 'an unjudged handshake was treated as a failed attempt',
      );
    });
  });
}
