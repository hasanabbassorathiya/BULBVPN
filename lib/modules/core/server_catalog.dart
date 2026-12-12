import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:bulbvpn/modules/core/log.dart';
import 'package:bulbvpn/modules/core/vpn_server.dart';
import 'package:bulbvpn/modules/core/vpngate_health.dart';
import 'package:bulbvpn/modules/core/vpngate_source.dart';
import 'package:bulbvpn/modules/titan/server_aggregator.dart';

/// Servers the home screen and the connect path share.
///
/// The bundled catalog is returned first so the list is on screen before any
/// network call. A refresh then merges newer rows from our GitHub Actions
/// published JSON — never from www.vpngate.net on-device.
final serversProvider =
    AsyncNotifierProvider<ServerCatalog, List<VpnServer>>(ServerCatalog.new);

class ServerCatalog extends AsyncNotifier<List<VpnServer>> {
  CatalogSource? _bundled;

  @override
  Future<List<VpnServer>> build() async {
    final health = await VpnGateHealthStore.load();
    final bundled = _bundled = CatalogSource(
      'bundled',
      ServerCatalogLoader.bundled,
      health: health,
    );
    final rows = await _aggregate([bundled]);
    Future<void>.delayed(Duration.zero, refresh);
    return rows;
  }

  Future<void> refresh() async {
    final bundled = _bundled;
    if (bundled == null) return;
    // Fresh handshake measurements land before the list is ranked again, so a
    // relay a volunteer host stopped answering sinks in the same refresh.
    await VpnGateHealthStore.refresh();
    final health = await VpnGateHealthStore.load();
    final local = CatalogSource(
      'bundled',
      ServerCatalogLoader.bundled,
      health: health,
    );
    final remote = CatalogSource(
      'published',
      ServerCatalogLoader.remote,
      health: health,
    );
    final rows = await _aggregate([local, remote]);
    // Every source failing is not a reason to blank a list already on screen.
    if (rows.isEmpty && (state.valueOrNull?.isNotEmpty ?? false)) return;
    state = AsyncData(rows);
  }

  /// One merge and one rank order for every catalog row, whatever the source.
  ///
  /// The per-`/24` cap is off here: this list is a country list the user
  /// picks from, and the connect path applies its own subnet cap when it
  /// builds a dial plan.
  Future<List<VpnServer>> _aggregate(List<CatalogSource> sources) async {
    final result = await TitanServerAggregator(
      sources: sources,
      maxPerSubnet: 0,
    ).aggregate();

    for (final report in result.reports) {
      if (report.failed) {
        Log().addLog('[Catalog] Source ${report.name} failed: ${report.error}');
      } else {
        Log().addLog('[Catalog] Source ${report.name}: ${report.count} relays');
      }
    }

    // The aggregator works on endpoints, not rows. Map each ranked endpoint
    // back to the row that described it; a later source wins, as before.
    final byKey = <String, VpnServer>{};
    for (final source in sources) {
      byKey.addAll(source.rowsByKey);
    }
    return [
      for (final relay in result.relays)
        if (byKey[relay.key] case final row?) row,
    ];
  }
}

/// One catalog list adapted to the aggregator.
///
/// A catalog row is one endpoint on 443 that offers SoftEther. Its score
/// decides its rank hint, so the aggregator's order matches the old
/// highest-score-first order.
class CatalogSource implements RelaySource {
  CatalogSource(this.name, this._load, {this.health});

  @override
  final String name;

  final Future<List<VpnServer>> Function() _load;

  /// Measured handshake health. A relay that did not answer sinks below the
  /// ones that did, and below a relay nobody has measured yet.
  final VpnGateHealth? health;

  /// The row behind each endpoint this source offered.
  final Map<String, VpnServer> rowsByKey = <String, VpnServer>{};

  /// Health first, then the published score.
  ///
  /// Lower is better. An unmeasured relay scores 0, so it keeps its place
  /// between the relays that answered and the ones measured dead: a new
  /// roster entry must still be dialled once.
  int _compare(VpnServer a, VpnServer b) {
    final ha = health?.scoreFor(a.ip) ?? 0;
    final hb = health?.scoreFor(b.ip) ?? 0;
    if (ha != hb) return ha.compareTo(hb);
    return b.score.compareTo(a.score);
  }

  @override
  Future<List<TitanRelay>> load() async {
    final rows = (await _load()).toList()..sort(_compare);
    final relays = <TitanRelay>[];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (row.ip.isEmpty) continue;
      final relay = TitanRelay(
        host: row.ip,
        port: 443,
        protocols: const {TitanProtocol.softEther},
        countryCode: row.countryShort.toUpperCase(),
        countryName: row.displayCountry,
        trustTier: row.trustTier,
        sources: [name],
        rankHint: i,
      );
      if (!relay.isDialable) continue;
      // Two rows for one address are one endpoint; the higher score comes
      // first because the list is already sorted.
      rowsByKey.putIfAbsent(relay.key, () => row);
      relays.add(relay);
    }
    return relays;
  }
}

class ServerCatalogLoader {
  static const _asset = 'data/vpngate.json';

  static Future<List<VpnServer>> bundled() async {
    try {
      final raw = await rootBundle.loadString(_asset);
      final servers = _fromJsonList(raw);
      Log().addLog('[Catalog] Bundled ${servers.length} servers');
      return servers;
    } catch (e) {
      Log().addLog('[Catalog] Bundled catalog failed');
      return const [];
    }
  }

  /// Loads only our Actions-published lists (see [vpnGatePublishedLists]).
  static Future<List<VpnServer>> remote() async {
    final collected = <VpnServer>[];
    for (final url in vpnGatePublishedLists) {
      collected.addAll(await _getJson(url));
      if (collected.isNotEmpty) break;
    }
    if (collected.isEmpty) return const [];
    Log().addLog('[Catalog] Refreshed ${collected.length} servers');
    return collected;
  }

  static Future<List<VpnServer>> _getJson(String url) async {
    try {
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200 || response.body.isEmpty) return const [];
      return _fromJsonList(response.body);
    } catch (_) {
      return const [];
    }
  }

  static List<VpnServer> _fromJsonList(String body) {
    final decoded = json.decode(body);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map>()
        .map((row) => VpnServer.fromJson(Map<String, dynamic>.from(row)))
        .where((server) => server.ip.isNotEmpty && server.hostName.isNotEmpty)
        .toList();
  }
}
