import 'package:bulbvpn/modules/core/relay_target.dart';

/// SoftEther listeners VPN Gate relays answer on besides 443.
///
/// Measured against public relays: 443, 992 and 1194 complete a TLS handshake
/// with the hub certificate (CN=opengw.net); 995 closes on a POP3S listener
/// instead. 992/1194 are mail and OpenVPN ports, so a middlebox that filters
/// VPN endpoints by HTTPS port often leaves them alone.
const List<int> softEtherAlternatePorts = <int>[992, 1194];

/// Reachability is a property of a listener, not a host: a relay can be
/// blocked on 443 and still answer on 992, so the probe cache keys both.
String relayReachabilityKey(String dial, int port) => '$dial:$port';

/// Drops relays that this press already dialled.
///
/// A fallback phase must spend its dial on a fresh relay instead of the one
/// that failed, or was cut by the dial cap, in the first phase.
List<RelayTarget> untriedTargets(
  List<RelayTarget> targets,
  Set<String> triedKeys,
) {
  if (triedKeys.isEmpty) return targets;
  return [
    for (final target in targets)
      if (!triedKeys.contains(relayReachabilityKey(target.dial, target.port)))
        target,
  ];
}

/// Adds TLS-sweep survivors that are not in [plan] to the end of the plan.
///
/// The sweep runs over the whole catalog when the shortlist is dead. A relay
/// that answered the TLS probe must stay reachable for the fallback phase:
/// rebuilding the plan from the shortlist alone meant sweep survivors like
/// HR 150.40.105.25 and KR 222.118.238.58 were logged alive and never dialled.
List<RelayTarget> withSweepSurvivors(
  List<RelayTarget> plan,
  Iterable<RelayTarget> survivors,
) {
  final seen = {
    for (final target in plan) relayReachabilityKey(target.dial, target.port),
  };
  return [
    ...plan,
    for (final survivor in survivors)
      if (survivor.dial.isNotEmpty &&
          seen.add(relayReachabilityKey(survivor.dial, survivor.port)))
        survivor,
  ];
}

/// Re-dials the leading relays on [ports], at most [perPort] of each.
///
/// Only called once the whole shortlist failed on its primary port: probing
/// alternates first would double the probe cost of every normal connect.
List<RelayTarget> alternatePortTargets(
  List<RelayTarget> targets,
  List<int> ports, {
  int perPort = 6,
}) {
  final existing = <String>{
    for (final target in targets)
      relayReachabilityKey(target.dial, target.port),
  };
  // A row measured on an alternate listener must still get its 443 fallback:
  // the healthy port can die while the primary one comes back.
  final ordered = <int>[...ports];
  if (targets.any((target) => target.port != 443) && !ordered.contains(443)) {
    ordered.add(443);
  }
  final alternates = <RelayTarget>[];
  for (final port in ordered) {
    var taken = 0;
    for (final target in targets) {
      if (taken >= perPort) break;
      if (target.dial.isEmpty) continue;
      final alternate = target.copyWith(port: port);
      if (!existing.add(
        relayReachabilityKey(alternate.dial, alternate.port),
      )) {
        continue;
      }
      alternates.add(alternate);
      taken++;
    }
  }
  return alternates;
}
