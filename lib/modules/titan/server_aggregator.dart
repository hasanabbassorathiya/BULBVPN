import 'package:bulbvpn/modules/core/trust_tier.dart';

/// Protocols the TITAN engine can dial.
///
/// Order matters: the first value is the most survivable on a censored
/// network. Ranking uses this order, so a REALITY relay beats a SoftEther
/// relay with the same trust tier.
enum TitanProtocol { reality, xhttp, hysteria2, softEther, openVpn }

extension TitanProtocolX on TitanProtocol {
  String get label => switch (this) {
    TitanProtocol.reality => 'REALITY',
    TitanProtocol.xhttp => 'XHTTP',
    TitanProtocol.hysteria2 => 'Hysteria2',
    TitanProtocol.softEther => 'SoftEther',
    TitanProtocol.openVpn => 'OpenVPN',
  };

  int get survivability => index;
}

/// One relay as seen by one source.
class TitanRelay {
  const TitanRelay({
    required this.host,
    required this.port,
    required this.protocols,
    this.countryCode = '',
    this.countryName = '',
    this.trustTier = TrustTier.bootstrap,
    this.sources = const <String>[],
    this.rankHint = 0,
  });

  final String host;
  final int port;
  final Set<TitanProtocol> protocols;
  final String countryCode;
  final String countryName;
  final TrustTier trustTier;

  /// Names of every source that offered this endpoint.
  final List<String> sources;

  /// Lower is better. A source uses this for its own latency or load score.
  final int rankHint;

  String get key => '$host:$port';

  bool get isDialable =>
      host.trim().isNotEmpty && port > 0 && port <= 65535;

  TitanProtocol get bestProtocol {
    var best = TitanProtocol.openVpn;
    for (final protocol in protocols) {
      if (protocol.survivability < best.survivability) best = protocol;
    }
    return best;
  }

  /// Merges the same endpoint reported by another source.
  ///
  /// A relay is one endpoint. Two sources that name it must not create two
  /// rows, and the merged row must keep the best trust claim and every
  /// protocol either source reported.
  TitanRelay merge(TitanRelay other) {
    return TitanRelay(
      host: host,
      port: port,
      protocols: {...protocols, ...other.protocols},
      countryCode: countryCode.isEmpty ? other.countryCode : countryCode,
      countryName: countryName.isEmpty ? other.countryName : countryName,
      trustTier: trustTier.index <= other.trustTier.index
          ? trustTier
          : other.trustTier,
      sources: [...sources, ...other.sources],
      rankHint: rankHint <= other.rankHint ? rankHint : other.rankHint,
    );
  }

  @override
  String toString() => '$host:$port ${protocols.map((p) => p.label).join('/')}';
}

/// A provider of relays. One source must never be able to fail the whole list.
abstract interface class RelaySource {
  String get name;

  Future<List<TitanRelay>> load();
}

class SourceReport {
  const SourceReport({required this.name, required this.count, this.error});

  final String name;
  final int count;
  final String? error;

  bool get failed => error != null;
}

class AggregationResult {
  const AggregationResult({required this.relays, required this.reports});

  final List<TitanRelay> relays;
  final List<SourceReport> reports;
}

/// Merges every relay source into one ranked, de-duplicated list.
///
/// Rules:
/// - Sources load in parallel. A slow source cannot delay a fast one.
/// - A failed source is reported and skipped. The other sources still count.
/// - The same endpoint from two sources becomes one row.
/// - The list is ranked by trust, then protocol survivability, then the
///   source's rank hint, then host name.
/// - A single `/24` contributes at most [maxPerSubnet] relays, so one host
///   block cannot fill the whole list.
class TitanServerAggregator {
  const TitanServerAggregator({
    required this.sources,
    this.maxPerSubnet = 2,
  });

  final List<RelaySource> sources;
  final int maxPerSubnet;

  Future<AggregationResult> aggregate() async {
    final loaded = await Future.wait(
      sources.map((source) => _loadOne(source)),
    );

    final reports = <SourceReport>[];
    final merged = <String, TitanRelay>{};
    final order = <String>[];

    for (final entry in loaded) {
      reports.add(entry.report);
      for (final relay in entry.relays) {
        if (!relay.isDialable) continue;
        final existing = merged[relay.key];
        if (existing == null) {
          merged[relay.key] = relay;
          order.add(relay.key);
        } else {
          merged[relay.key] = existing.merge(relay);
        }
      }
    }

    final ranked = order.map((key) => merged[key]!).toList()..sort(_compare);
    return AggregationResult(
      relays: _spread(ranked),
      reports: reports,
    );
  }

  Future<_LoadedSource> _loadOne(RelaySource source) async {
    try {
      final relays = await source.load();
      return _LoadedSource(
        report: SourceReport(name: source.name, count: relays.length),
        relays: relays,
      );
    } catch (error) {
      return _LoadedSource(
        report: SourceReport(
          name: source.name,
          count: 0,
          error: error.toString(),
        ),
        relays: const <TitanRelay>[],
      );
    }
  }

  static int _compare(TitanRelay a, TitanRelay b) {
    final trust = a.trustTier.index.compareTo(b.trustTier.index);
    if (trust != 0) return trust;
    final protocol = a.bestProtocol.survivability.compareTo(
      b.bestProtocol.survivability,
    );
    if (protocol != 0) return protocol;
    final rank = a.rankHint.compareTo(b.rankHint);
    if (rank != 0) return rank;
    return a.host.compareTo(b.host);
  }

  List<TitanRelay> _spread(List<TitanRelay> ranked) {
    if (maxPerSubnet <= 0) return ranked;
    final perSubnet = <String, int>{};
    final kept = <TitanRelay>[];
    for (final relay in ranked) {
      final subnet = _subnet(relay.host);
      final count = perSubnet[subnet] ?? 0;
      if (count >= maxPerSubnet) continue;
      perSubnet[subnet] = count + 1;
      kept.add(relay);
    }
    return kept;
  }

  static String _subnet(String host) {
    final parts = host.split('.');
    if (parts.length == 4 && parts.every((p) => int.tryParse(p) != null)) {
      return '${parts[0]}.${parts[1]}.${parts[2]}';
    }
    return host;
  }
}

class _LoadedSource {
  const _LoadedSource({required this.report, required this.relays});

  final SourceReport report;
  final List<TitanRelay> relays;
}
