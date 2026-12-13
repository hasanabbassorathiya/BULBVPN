import 'dart:io';

import 'package:bulbvpn/modules/core/android_dial_policy.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pins the Android two-engine timing policy.
///
/// The regression this guards: a fixed 38 s SoftEther phase ran before
/// REALITY on every press, so a network that blocks VPN Gate made the user
/// watch ~38 s of nothing before the engine that might work was even tried.
/// The policy shortens that phase as the network keeps failing it, and at
/// three failures it stops leading at all. The shortest phase stays above the
/// ~12 s handshake the docs measured, and a dial that our own timer cut is not
/// recorded as an engine failure.
void main() {
  AndroidDialPolicy decide({
    int softEtherStreak = 0,
    int realityStreak = 0,
    int seconds = 100,
    bool imported = false,
  }) {
    return AndroidDialPolicy.decide(
      importedProfile: imported,
      softEtherStreak: softEtherStreak,
      realityStreak: realityStreak,
      remaining: Duration(seconds: seconds),
    );
  }

  test('a fresh network gives SoftEther one honest, bounded chance', () {
    final policy = decide();
    expect(policy.softEtherFirst, isTrue);
    expect(policy.softEtherDials, 2);
    expect(policy.softEtherPhase, const Duration(seconds: 30));
  });

  test('each recorded failure shortens the blocked phase', () {
    expect(decide(softEtherStreak: 1).softEtherPhase, const Duration(seconds: 16));
    expect(decide(softEtherStreak: 1).softEtherDials, 1);
    expect(decide(softEtherStreak: 2).softEtherPhase, const Duration(seconds: 14));
    expect(decide(softEtherStreak: 2).softEtherDials, 1);
    final shortFallback = AndroidDialPolicy.fallback(
      importedProfile: false,
      softEtherStreak: 3,
      remaining: const Duration(seconds: 100),
    );
    expect(shortFallback.softEtherDials, 1);
    expect(shortFallback.softEtherPhase, const Duration(seconds: 14));
  });

  test('after three failures REALITY leads on that network', () {
    final policy = decide(softEtherStreak: 3, realityStreak: 0);
    expect(policy.softEtherFirst, isFalse);
    expect(policy.softEtherDials, 0);
    expect(policy.softEtherPhase, Duration.zero);
  });

  test('when REALITY also fails, SoftEther leads again with a short probe', () {
    final policy = decide(softEtherStreak: 3, realityStreak: 3);
    expect(policy.softEtherFirst, isTrue);
    expect(policy.softEtherPhase, const Duration(seconds: 14));
    expect(policy.softEtherDials, 1);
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
    expect(deadSeconds, [30, 16, 14, 0, 0]);
    // The old fixed phase cost 38 s on every press.
    expect(deadSeconds.reduce((a, b) => a + b), lessThan(5 * 38));
    expect(deadSeconds.last, 0, reason: 'a blocked engine still serializes');
  });

  test('no phase can reach the old 38 s serial ceiling', () {
    for (var streak = 0; streak < 8; streak++) {
      expect(
        decide(softEtherStreak: streak).softEtherPhase.inSeconds,
        lessThan(38),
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
    final policy = decide(seconds: 36);
    expect(policy.softEtherFirst, isTrue);
    expect(policy.softEtherPhase, const Duration(seconds: 14));
  });

  test('no cap is shorter than a handshake can take', () {
    // The docs measure about 12 s from handshake start to an assigned IP.
    // A shorter cap could only ever cut a dial that was still progressing.
    for (var streak = 0; streak < 8; streak++) {
      for (final policy in [
        decide(softEtherStreak: streak, realityStreak: streak),
        AndroidDialPolicy.fallback(
          importedProfile: false,
          softEtherStreak: streak,
          remaining: const Duration(seconds: 100),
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
      greaterThan(const Duration(seconds: 12)),
      reason: 'the measured handshake is about 12 s',
    );
  });

  test('an imported REALITY profile is never dialled as SoftEther', () {
    final policy = decide(imported: true);
    expect(policy.softEtherFirst, isFalse);
    expect(policy.softEtherDials, 0);
    final fallback = AndroidDialPolicy.fallback(
      importedProfile: true,
      softEtherStreak: 0,
      remaining: const Duration(seconds: 100),
    );
    expect(fallback.softEtherDials, 0);
  });

  test('the fallback phase never overruns the time that is left', () {
    final fallback = AndroidDialPolicy.fallback(
      importedProfile: false,
      softEtherStreak: 0,
      remaining: const Duration(seconds: 18),
    );
    expect(fallback.softEtherDials, 1);
    expect(fallback.softEtherPhase, const Duration(seconds: 18));
    expect(fallback.softEtherDialTimeout, const Duration(seconds: 18));

    // 12 s left is one handshake with nothing to spare: skip, do not cut.
    final none = AndroidDialPolicy.fallback(
      importedProfile: false,
      softEtherStreak: 0,
      remaining: const Duration(seconds: 12),
    );
    expect(none.softEtherDials, 0);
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
}
