import 'package:bulbvpn/modules/core/trust_tier.dart';
import 'package:bulbvpn/modules/titan/server_aggregator.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSource implements RelaySource {
  _FakeSource(this.name, this.relays, {this.fail = false});

  @override
  final String name;

  final List<TitanRelay> relays;
  final bool fail;

  @override
  Future<List<TitanRelay>> load() async {
    if (fail) throw StateError('$name is down');
    return relays;
  }
}

TitanRelay _relay(
  String host, {
  int port = 443,
  Set<TitanProtocol> protocols = const {TitanProtocol.reality},
  String country = 'JP',
  TrustTier trust = TrustTier.community,
  int rank = 0,
  String source = 'test',
}) {
  return TitanRelay(
    host: host,
    port: port,
    protocols: protocols,
    countryCode: country,
    countryName: country,
    trustTier: trust,
    sources: [source],
    rankHint: rank,
  );
}

void main() {
  test('merges the same endpoint from two sources into one row', () async {
    final aggregator = TitanServerAggregator(
      sources: [
        _FakeSource('vpngate', [
          _relay('1.1.1.1', protocols: {TitanProtocol.softEther}, source: 'vpngate'),
        ]),
        _FakeSource('reality', [
          _relay('1.1.1.1', protocols: {TitanProtocol.reality}, source: 'reality'),
        ]),
      ],
    );

    final result = await aggregator.aggregate();

    expect(result.relays, hasLength(1));
    expect(result.relays.single.protocols, {
      TitanProtocol.softEther,
      TitanProtocol.reality,
    });
    expect(result.relays.single.sources, ['vpngate', 'reality']);
    expect(result.relays.single.bestProtocol, TitanProtocol.reality);
  });

  test('a failed source does not remove the other sources', () async {
    final aggregator = TitanServerAggregator(
      sources: [
        _FakeSource('dead', const [], fail: true),
        _FakeSource('alive', [_relay('2.2.2.2')]),
      ],
    );

    final result = await aggregator.aggregate();

    expect(result.relays, hasLength(1));
    expect(result.reports.firstWhere((r) => r.name == 'dead').failed, isTrue);
    expect(result.reports.firstWhere((r) => r.name == 'alive').count, 1);
  });

  test('ranks private and REALITY relays before public OpenVPN relays', () async {
    final aggregator = TitanServerAggregator(
      sources: [
        _FakeSource('list', [
          _relay('9.9.9.9', protocols: {TitanProtocol.openVpn}, trust: TrustTier.bootstrap),
          _relay('8.8.8.8', protocols: {TitanProtocol.reality}, trust: TrustTier.community),
          _relay('7.7.7.7', protocols: {TitanProtocol.softEther}, trust: TrustTier.owned),
        ]),
      ],
    );

    final result = await aggregator.aggregate();

    expect(result.relays.map((r) => r.host), ['7.7.7.7', '8.8.8.8', '9.9.9.9']);
  });

  test('limits one /24 block to two relays', () async {
    final aggregator = TitanServerAggregator(
      sources: [
        _FakeSource('list', [
          _relay('5.5.5.1', rank: 1),
          _relay('5.5.5.2', rank: 2),
          _relay('5.5.5.3', rank: 3),
          _relay('6.6.6.1', rank: 4),
        ]),
      ],
    );

    final result = await aggregator.aggregate();

    expect(result.relays.map((r) => r.host), ['5.5.5.1', '5.5.5.2', '6.6.6.1']);
  });

  test('drops relays with no host or a bad port', () async {
    final aggregator = TitanServerAggregator(
      sources: [
        _FakeSource('list', [
          _relay(''),
          _relay('1.2.3.4', port: 0),
          _relay('1.2.3.5'),
        ]),
      ],
    );

    final result = await aggregator.aggregate();

    expect(result.relays, hasLength(1));
    expect(result.relays.single.host, '1.2.3.5');
  });
}
