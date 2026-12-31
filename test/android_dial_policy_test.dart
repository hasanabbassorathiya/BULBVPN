import 'dart:async';
import 'dart:io';

import 'package:bulbvpn/modules/core/android_dial_policy.dart';
import 'package:bulbvpn/modules/core/tunnel_proof.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pins the Android two-engine timing policy.
///
/// The regression this guards: a fixed 38 s SoftEther phase ran before
/// REALITY on every press, so a network that blocks VPN Gate made the user
/// watch ~38 s of nothing before the engine that might work was even tried.
/// The policy shortens that phase as the network keeps failing it, and at
/// three failures it stops leading at all. The shortest dial window stays
/// above the measured 14-21 s handshake on LTE (a 16 s cap cut working
/// dials), and a dial that our own timer cut is not recorded as an engine
/// failure.
void main() {
  AndroidDialPolicy decide({
    int softEtherStreak = 0,
    int realityStreak = 0,
    int seconds = 120,
    bool imported = false,
  }) {
    return AndroidDialPolicy.decide(
      importedProfile: imported,
      softEtherStreak: softEtherStreak,
      realityStreak: realityStreak,
      remaining: Duration(seconds: seconds),
    );
  }

  test('a fresh network gives SoftEther two honest, bounded dials', () {
    final policy = decide();
    expect(policy.softEtherFirst, isTrue);
    expect(policy.softEtherDials, 2);
    expect(policy.softEtherPhase, const Duration(seconds: 52));
    expect(policy.softEtherDialTimeout, const Duration(seconds: 24));
    expect(policy.realityAllowed, isTrue);
  });

  test('each recorded failure shortens the blocked phase', () {
    expect(decide(softEtherStreak: 1).softEtherPhase, const Duration(seconds: 28));
    expect(decide(softEtherStreak: 1).softEtherDials, 1);
    expect(decide(softEtherStreak: 2).softEtherPhase, const Duration(seconds: 26));
    expect(decide(softEtherStreak: 2).softEtherDials, 1);
    final shortFallback = AndroidDialPolicy.fallback(
      importedProfile: false,
      softEtherStreak: 3,
      remaining: const Duration(seconds: 120),
    );
    expect(shortFallback.softEtherDials, 1);
    expect(shortFallback.softEtherPhase, const Duration(seconds: 26));
  });

  test('after three failures REALITY leads on that network', () {
    final policy = decide(softEtherStreak: 3, realityStreak: 0);
    expect(policy.softEtherFirst, isFalse);
    expect(policy.softEtherDials, 0);
    expect(policy.softEtherPhase, Duration.zero);
    expect(policy.realityAllowed, isTrue);
  });

  test('when REALITY also fails, SoftEther leads and REALITY is skipped', () {
    final policy = decide(softEtherStreak: 3, realityStreak: 3);
    expect(policy.softEtherFirst, isTrue);
    expect(policy.softEtherPhase, const Duration(seconds: 26));
    expect(policy.softEtherDials, 1);
    expect(
      policy.realityAllowed,
      isFalse,
      reason: 'REALITY carried 0 B three times here; do not spend 25 s again',
    );
  });

  test('REALITY stays allowed until it has failed three times', () {
    expect(decide(realityStreak: 2).realityAllowed, isTrue);
    expect(decide(realityStreak: 3).realityAllowed, isFalse);
  });

  test('simulated blocked network: dead time collapses across presses', () {
    var streak = 0;
    final deadSeconds = <int>[];
    for (var press = 0; press < 5; press++) {
      final policy = decide(softEtherStreak: streak, realityStreak: 0);
      deadSeconds.add(
        policy.softEtherFirst ? policy.softEtherPhase.inSeconds : 0,
      );
      // The dial failed, so the next press sees a longer streak.
      if (policy.softEtherFirst) streak++;
    }
    expect(deadSeconds, [52, 28, 26, 0, 0]);
    // The old fixed phase cost 38 s on every press.
    expect(deadSeconds.reduce((a, b) => a + b), lessThan(5 * 38));
    expect(deadSeconds.last, 0, reason: 'a blocked engine still serializes');
  });

  test('the fresh phase stays under 60 s and blocked phases stay short', () {
    expect(decide(softEtherStreak: 0).softEtherPhase.inSeconds, lessThan(60));
    for (var streak = 1; streak < 8; streak++) {
      expect(
        decide(softEtherStreak: streak).softEtherPhase.inSeconds,
        lessThanOrEqualTo(28),
      );
    }
  });

  test('the phase always leaves one REALITY dial of budget', () {
    for (final remaining in [23, 25, 30, 40, 60, 100]) {
      final policy = decide(seconds: remaining);
      if (!policy.softEtherFirst) continue;
      expect(
        policy.softEtherPhase + AndroidDialPolicy.minimumRealityWindow,
        lessThanOrEqualTo(Duration(seconds: remaining)),
      );
    }
  });

  test('a short remaining budget skips SoftEther instead of eating REALITY', () {
    // 30 s leaves only 8 s after the REALITY reserve: too little for one
    // honest dial, so the phase is skipped rather than cut.
    expect(decide(seconds: 30).softEtherFirst, isFalse);
    expect(decide(seconds: 20).softEtherFirst, isFalse);
    expect(decide(seconds: 36).softEtherFirst, isFalse);
    expect(decide(seconds: 38).softEtherFirst, isFalse);
    final policy = decide(seconds: 46);
    expect(policy.softEtherFirst, isTrue);
    expect(policy.softEtherPhase, const Duration(seconds: 24));
  });

  test('no cap is shorter than a handshake can take', () {
    // The 17 Dec phone test measured 14-21 s from dial start to CONNECTED on
    // Iranian LTE. A shorter cap could only ever cut a dial that was still
    // progressing.
    for (var streak = 0; streak < 8; streak++) {
      for (final policy in [
        decide(softEtherStreak: streak, realityStreak: streak),
        AndroidDialPolicy.fallback(
          importedProfile: false,
          softEtherStreak: streak,
          remaining: const Duration(seconds: 120),
        ),
      ]) {
        if (policy.softEtherDials == 0) continue;
        expect(
          policy.softEtherPhase,
          greaterThanOrEqualTo(AndroidDialPolicy.minimumDialWindow),
        );
        expect(
          policy.softEtherDialTimeout,
          greaterThanOrEqualTo(AndroidDialPolicy.minimumDialWindow),
        );
      }
    }
    expect(
      AndroidDialPolicy.minimumDialWindow,
      greaterThanOrEqualTo(const Duration(seconds: 24)),
      reason: 'the measured dial took up to 21 s on LTE',
    );
  });

  test('an imported REALITY profile is never dialled as SoftEther', () {
    final policy = decide(imported: true);
    expect(policy.softEtherFirst, isFalse);
    expect(policy.softEtherDials, 0);
    expect(policy.realityAllowed, isTrue);
    final fallback = AndroidDialPolicy.fallback(
      importedProfile: true,
      softEtherStreak: 0,
      remaining: const Duration(seconds: 120),
    );
    expect(fallback.softEtherDials, 0);
  });

  test('the fallback phase never overruns the time that is left', () {
    final fallback = AndroidDialPolicy.fallback(
      importedProfile: false,
      softEtherStreak: 0,
      remaining: const Duration(seconds: 30),
    );
    expect(fallback.softEtherDials, 1);
    expect(fallback.softEtherPhase, const Duration(seconds: 30));
    expect(fallback.softEtherDialTimeout, const Duration(seconds: 24));

    // 18 s left is less than one honest dial: skip, do not cut.
    final none = AndroidDialPolicy.fallback(
      importedProfile: false,
      softEtherStreak: 0,
      remaining: const Duration(seconds: 18),
    );
    expect(none.softEtherDials, 0);
    final exact = AndroidDialPolicy.fallback(
      importedProfile: false,
      softEtherStreak: 0,
      remaining: const Duration(seconds: 24),
    );
    expect(exact.softEtherDials, 1);
    expect(exact.softEtherDialTimeout, const Duration(seconds: 24));
  });

  test('one dial cannot outlive the phase it was given', () {
    for (var streak = 0; streak < 5; streak++) {
      final policy = decide(softEtherStreak: streak);
      expect(policy.softEtherDialTimeout, lessThanOrEqualTo(policy.softEtherPhase));
    }
  });

  test('the controller wires the policy and enforces the cap inside a dial', () {
    final source = File(
      'lib/modules/core/vpn_controller.dart',
    ).readAsStringSync();
    expect(source, contains('AndroidDialPolicy.decide('));
    expect(source, contains('dialTimeout: policy.softEtherDialTimeout'));
    expect(source, contains('AndroidDialPolicy.fallback('));
    expect(source, contains('connectFuture.timeout('));
    expect(source, contains('policy.realityAllowed'));
    expect(
      source,
      contains('softEtherStreak: pinnedSoftEther ? 0 : softEtherStreak'),
      reason: 'a pinned SoftEther must not be skipped by the network streak',
    );
    expect(
      source,
      contains("unawaited(SoftEtherVpn.disconnect(reason: 'fallback'))"),
      reason: 'a capped dial could leave the native handshake running',
    );
    expect(
      source,
      isNot(contains('phaseBudget: const Duration(seconds: 38)')),
      reason: 'the fixed 38s serial phase came back',
    );
  });

  test('a dial the timer cut is not scored as an engine failure', () {
    final source = File(
      'lib/modules/core/vpn_controller.dart',
    ).readAsStringSync();
    expect(source, contains("_softEtherHonestFailures++"));
    expect(source, contains("result.detail == 'phase cap'"));
    expect(source, contains('_recordSoftEtherPhaseOutcome('));
    expect(source, contains('_softEtherHonestFailures == 0'));
  });

  test('a dead carrier cannot wedge native teardown on the caller', () {
    final kt = File(
      'android/app/src/main/kotlin/app/bulbvpn/com/SoftEtherVpnService.kt',
    ).readAsStringSync();
    expect(kt, contains('private fun teardownNative'));
    expect(kt, contains('worker.join(4_000)'));
    expect(kt, contains('if (toTeardown != 0L) teardownNative(toTeardown)'));
    final dart = File('lib/modules/core/softether_vpn.dart').readAsStringSync();
    expect(
      dart,
      contains(".timeout(const Duration(seconds: 8));\n    } catch (_) {}\n  }\n\n  /// Clears a VPN process pin"),
      reason: 'the Dart disconnect await must not hang forever',
    );
  });

  test('a press rotates through fresh relays, including sweep survivors', () {
    final source = File(
      'lib/modules/core/vpn_controller.dart',
    ).readAsStringSync();
    expect(source, contains('_softEtherTriedThisPress.clear()'));
    expect(source, contains('_softEtherSweepSurvivors.clear()'));
    expect(source, contains('untriedTargets(allTargets, _softEtherTriedThisPress)'));
    expect(
      source,
      contains('_softEtherTriedThisPress.add(targetKey)'),
      reason: 'a relay dialled once in a press must not head the next phase',
    );
    expect(
      source,
      contains('_softEtherSweepSurvivors[relayReachabilityKey('),
      reason: 'TLS-sweep survivors must reach the plan of the next phase',
    );
    expect(source, contains('withSweepSurvivors(plan, _softEtherSweepSurvivors.values)'));
    expect(
      source,
      contains("target.source == 'sweep'"),
      reason: 'a relay just TLS-probed alive must skip the re-probe',
    );
  });

  test('connect probe races the bulk and small proofs', () {
    final source = File(
      'lib/modules/core/vpn_controller.dart',
    ).readAsStringSync();
    expect(
      source,
      contains('static const _throughputProbeDeadline = Duration(seconds: 6);'),
    );
    expect(
      source,
      contains('static const _smallProbeDeadline = Duration(seconds: 10);'),
      reason: 'a cold TLS round over a lossy link must not mark a relay dead',
    );
    expect(
      source,
      contains('_smallBodyThroughTunnel(_smallProbeDeadline)'),
      reason: 'the small lookup runs while the bulk probe is still going',
    );
    expect(
      source,
      contains('_exitIpProof(container, _smallProbeDeadline)'),
      reason: 'an exit IP that answered through the tunnel proves data flows',
    );
    expect(source, contains('for (final url in _smallProbeUrls)'));
    expect(
      source,
      contains('firstTunnelProof(bulk: bulkFuture, small: smallFuture)'),
      reason: 'the first HTTP answer must claim the tunnel at once',
    );
    expect(
      source,
      isNot(contains('smallFuture.ignore();')),
      reason: 'a slow bulk probe must not delay a small lookup that answered',
    );
    expect(
      source,
      isNot(contains('Probe payload empty, but the tunnel carried')),
      reason:
          'connect-time claim must require an HTTP answer, not TUN down bytes',
    );
  });

  test('firstTunnelProof promotes the first probe that answers', () async {
    final bulk = Completer<int>();
    final small = Completer<int>();
    final proofFuture = firstTunnelProof(
      bulk: bulk.future,
      small: small.future,
    );
    small.complete(312);
    final proof = await proofFuture.timeout(const Duration(seconds: 1));
    expect(proof.bytes, 312);
    expect(proof.smallLookup, isTrue);
    bulk.complete(0);
  });

  test('firstTunnelProof waits for both probes before naming the tunnel empty', () async {
    final bulk = Completer<int>();
    final small = Completer<int>();
    final proofFuture = firstTunnelProof(
      bulk: bulk.future,
      small: small.future,
    );
    small.complete(0);
    bulk.complete(0);
    final proof = await proofFuture.timeout(const Duration(seconds: 1));
    expect(proof.bytes, 0);
    expect(proof.smallLookup, isFalse);
  });

  test('firstPositiveBytes returns the first answer without waiting for slow hosts', () async {
    final slow = Completer<int>();
    final fast = Completer<int>();
    final resultFuture = firstPositiveBytes([slow.future, fast.future]);
    fast.complete(2048);
    final bytes = await resultFuture.timeout(const Duration(seconds: 1));
    expect(bytes, 2048);
    slow.complete(0);
  });

  test('firstPositiveBytes reports zero only when every probe is empty', () async {
    final a = Completer<int>();
    final b = Completer<int>();
    final resultFuture = firstPositiveBytes([a.future, b.future]);
    a.complete(0);
    b.complete(0);
    expect(await resultFuture.timeout(const Duration(seconds: 1)), 0);
  });

  test('a bulk probe host error is not treated as a dead tunnel', () async {
    final bulk = Completer<int>();
    final small = Completer<int>();
    final proofFuture = firstTunnelProof(
      bulk: bulk.future,
      small: small.future,
    );
    bulk.complete(-1);
    final proof = await proofFuture.timeout(const Duration(seconds: 1));
    expect(proof.bytes, -1);
    small.complete(0);
  });

  test('the exit lookup starts with the tunnel proof, not after it', () {
    final source = File(
      'lib/shared/providers/exit_ip_provider.dart',
    ).readAsStringSync();
    expect(
      source,
      contains('status == ConnectionStatus.analyzing'),
      reason: 'analyzing means the handshake is up, so the lookup can race',
    );
    expect(source, contains('if (!_lookupStarted)'));
    expect(
      source,
      isNot(contains('isUp && !wasUp')),
      reason: 'the analyzing to connected step must not restart the lookup',
    );
  });

  test('the exit ipwho.is lookup does not wait out the BEFORE rate window', () {
    final source = File(
      'lib/shared/providers/ip_info_provider.dart',
    ).readAsStringSync();
    expect(source, contains('final sameTarget = _lastAttemptTarget == ip;'));
    expect(source, contains("if (!force && sameTarget && since < _minInterval)"));
    expect(source, contains("_lastAttemptTarget = 'before';"));
  });

  test('an unexpected drop blames the relay so recovery skips it first', () {
    final source = File(
      'lib/modules/core/vpn_controller.dart',
    ).readAsStringSync();
    expect(source, contains('unawaited(_blameDroppedRelay(container));'));
    expect(source, contains('_lastLiveRelay = container.read(connectedRelayProvider);'));
    expect(source, contains("reason == 'network_lost'"));
    expect(
      source,
      contains('recovery will not dial it first'),
      reason: 'a dropped relay must not lead the recovery plan',
    );
  });

  test('a failed relay releases the native client before the next dial', () {
    final source = File(
      'lib/modules/core/vpn_controller.dart',
    ).readAsStringSync();
    expect(source, contains('retrying the same relay'));
    expect(source, contains('_softEtherTriedThisPress.remove(targetKey);'));
    expect(source, contains('final hasAnotherDial ='));
    expect(
      source,
      contains('static const _watchdogInterval = Duration(seconds: 15);'),
      reason: 'a dead relay must drop sooner than the old 20 s cadence',
    );
  });

  test('a reachable relay already dialled in this press is not returned again', () {
    final source = File(
      'lib/modules/core/vpn_controller.dart',
    ).readAsStringSync();
    expect(
      source,
      contains('final usable = untriedTargets(reachable, _softEtherTriedThisPress);'),
      reason: 'the dial loop must not be handed a target it will skip',
    );
    expect(source, contains('...triedDials,'));
    expect(
      source,
      contains('untriedTargets(swept, _softEtherTriedThisPress)'),
    );
  });

  test('the watchdog accepts a tunnel that keeps receiving down bytes', () {
    final source = File(
      'lib/modules/core/vpn_controller.dart',
    ).readAsStringSync();
    expect(
      source,
      contains('static const _watchdogProbeDeadline = Duration(seconds: 10);'),
    );
    expect(source, contains('static const _watchdogAliveDownBytes = 8 * 1024;'));
    expect(source, contains('final carried = downDelta >= _watchdogAliveDownBytes;'));
    expect(
      source,
      contains('final ok = probed || carried;'),
      reason: 'a probe miss must not drop a tunnel that just carried megabytes',
    );
    expect(source, contains('KiB down since the last check; keeping it'));
  });

  test('the exit IP baseline is not captured while the tunnel is analyzing', () {
    final source = File(
      'lib/shared/providers/exit_ip_provider.dart',
    ).readAsStringSync();
    expect(
      source,
      contains('status == ConnectionStatus.analyzing'),
      reason: 'the TUN is already up during analyzing, so that answer is the relay',
    );
  });

  test('a stale handshake result cannot complete a newer dial', () {
    final kt = File(
      'android/app/src/main/kotlin/app/bulbvpn/com/SoftEtherVpnService.kt',
    ).readAsStringSync();
    expect(kt, contains('private val connectAttempt'));
    expect(kt, contains('private val workerAttempt = ThreadLocal'));
    expect(kt, contains('ignoring stale result'));
    final activity = File(
      'android/app/src/main/kotlin/app/bulbvpn/com/MainActivity.kt',
    ).readAsStringSync();
    expect(activity, contains('if (token == pendingToken && pending === result)'));
    final dart = File('lib/modules/core/vpn_controller.dart').readAsStringSync();
    expect(dart, contains("result.detail == 'busy'"));
    expect(dart, contains('_waitForNativeIdle'));
  });

  test('the native handshake deadline outlives the measured 21 s dial', () {
    final kt = File(
      'android/app/src/main/kotlin/app/bulbvpn/com/SoftEtherVpnService.kt',
    ).readAsStringSync();
    final calls = RegExp(
      r'connectWithDeadline\([^,]+,\s*(\d+)_?(\d*)\)',
    ).allMatches(kt).toList();
    expect(calls, isNotEmpty);
    for (final call in calls) {
      final ms = int.parse('${call.group(1)}${call.group(2)}');
      expect(
        ms,
        greaterThanOrEqualTo(24_000),
        reason: 'a 16 s native deadline cut a working dial on LTE',
      );
    }
  });

  test('the Android budget fits the fresh phase, REALITY and the fallback', () {
    final source = File(
      'lib/modules/core/vpn_controller.dart',
    ).readAsStringSync();
    final match = RegExp(
      r'_androidConnectBudget\s*=\s*Duration\(seconds:\s*(\d+)\)',
    ).firstMatch(source);
    expect(match, isNotNull);
    final budget = int.parse(match!.group(1)!);
    final fresh = decide(seconds: budget);
    expect(fresh.softEtherPhase.inSeconds, 52);
    expect(
      budget,
      greaterThanOrEqualTo(
        fresh.softEtherPhase.inSeconds +
            AndroidDialPolicy.minimumRealityWindow.inSeconds +
            30,
      ),
      reason: 'the press must fit SoftEther, one REALITY dial and the fallback',
    );
  });

  test('an empty first proof round gets one delayed retry before judgment', () {
    final source = File(
      'lib/modules/core/vpn_controller.dart',
    ).readAsStringSync();
    expect(
      source,
      contains('if (proof.bytes == 0 && !proof.smallLookup)'),
      reason: 'only the empty-and-no-small-proof path retries; a positive or '
          'negative first answer must judge at once',
    );
    expect(
      source,
      contains('retrying once before judging'),
      reason: 'the retry must be logged so a redial savings is visible in '
          'field traces',
    );
    // The retry re-runs the same probe helpers with the same deadlines, so a
    // settling interface gets a second chance without changing the probe
    // budget or the small-proof semantics.
    expect(
      source,
      contains('_downloadThroughTunnel(\n        _throughputProbeBytes,\n        _throughputProbeDeadline,\n      )'),
      reason: 'the retry bulk probe uses the same bytes and deadline',
    );
    expect(
      source,
      contains('firstTunnelProof(bulk: retryBulk, small: retrySmall)'),
      reason: 'the retry races bulk and small exactly like the first round',
    );
  });
}
