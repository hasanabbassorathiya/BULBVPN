import 'package:bulbvpn/modules/core/reality/reality_health.dart';
import 'package:bulbvpn/modules/core/reality/reality_relay.dart';
import 'package:bulbvpn/modules/core/relay_memory.dart';
import 'package:bulbvpn/modules/core/relay_target.dart';

/// The order the REALITY engine dials relays in.
///
/// This is the connect path's whole decision, kept out of the controller so a
/// test can ask the same question the app asks. Four facts decide it, strongest
/// first:
///
/// 1. the relay the user picked;
/// 2. every server the user imported;
/// 3. this network's proven anchor, then relays proven in any earlier session;
/// 4. the published end-to-end health, then this network's own history.
///
/// A relay the health file measured dead therefore sits below one nobody has
/// measured: it can be dialled when nothing better exists, never before it.
Future<List<RealityRelay>> realityDialQueue({
  /// Relays this connect may dial: the vault first, then the community pool.
  required List<RealityRelay> catalog,

  /// The user's own servers, in the order the vault stored them.
  required List<RealityRelay> vault,

  /// The relay the user pinned, when one is pinned.
  String? selectedId,

  /// This network's last working relay, when one is remembered.
  RelayTarget? anchor,

  /// Relays that already carried a verified session.
  Set<String> proven = const <String>{},

  /// Published measurements, or null when none are usable.
  RealityHealth? health,

  /// The physical network this decision is for.
  String network = '',
}) async {
  final head = <RealityRelay>[];
  final headHosts = <String>{};
  void push(RealityRelay? relay) {
    if (relay != null && headHosts.add(relay.host)) head.add(relay);
  }

  RealityRelay? findBy(bool Function(RealityRelay relay) test) {
    for (final relay in catalog) {
      if (test(relay)) return relay;
    }
    return null;
  }

  push(findBy((relay) => relay.id == selectedId));
  // The user's own servers go next, ahead of anything remembered: an imported
  // address is the one the user chose to trust, and a community relay that
  // happened to be faster last week is not a reason to route around it.
  for (final relay in vault) {
    push(relay);
  }
  if (anchor != null) {
    push(findBy((relay) => relay.host == anchor.dial));
  }
  for (final relay in catalog) {
    if (proven.contains(relay.host)) push(relay);
  }

  // Measured end-to-end health from the scheduled GitHub Action. It orders
  // relays this phone has never tried; a relay that failed here recently
  // still sinks because the local failure penalty is larger.
  final extraScore = <String, double>{};
  if (health != null) {
    for (final relay in catalog) {
      if (headHosts.contains(relay.host)) continue;
      final score = health.scoreFor(relay.id);
      if (score != null) extraScore[relay.host] = score;
    }
  }
  final tail = await RelayMemory.orderByHistory(
    [
      for (final relay in catalog)
        if (!headHosts.contains(relay.host)) relay.toTarget(),
    ],
    network: network,
    proven: proven,
    extraScore: extraScore,
  );
  final byDial = {for (final relay in catalog) relay.host: relay};
  // Relays this phone has no history with are tried on their port first.
  // 443 is the only port a carrier can quietly throttle without also breaking
  // ordinary web browsing. The split is a partition rather than a sort so the
  // measured health order inside each group survives.
  final tailRelays = tail
      .map((target) => byDial[target.dial])
      .whereType<RealityRelay>()
      .toList();
  return <RealityRelay>[
    ...head,
    ...tailRelays.where((relay) => relay.port == 443),
    ...tailRelays.where((relay) => relay.port != 443),
  ];
}
