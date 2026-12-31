import 'dart:convert';
import 'dart:io';

import 'package:bulbvpn/modules/core/server_catalog.dart';
import 'package:bulbvpn/modules/core/vpn_server.dart';
import 'package:bulbvpn/modules/core/vpngate_health.dart';
import 'package:flutter_test/flutter_test.dart';

/// On 2026-12-12 a real handshake probe of the bundled roster found 22 of 106
/// relays answering. The catalog used to rank by the CSV score, which lists
/// dead volunteer hosts next to live ones, so a connect press spent its budget
/// on relays that never answer. These tests pin the ranking that the published
/// measurements now drive.
VpnGateHealth _health(
  Map<String, ({bool ok, int ms})> relays, {
  Duration age = Duration.zero,
}) {
  return VpnGateHealth.parse(
    jsonEncode({
      'schema': VpnGateHealth.schema,
      'generated_at': DateTime.now().toUtc().subtract(age).toIso8601String(),
      'probes': [
        for (final entry in relays.entries)
          {
            'ip': entry.key,
            'ok': entry.value.ok,
            'ms': entry.value.ms,
            'port': entry.value.ok ? 443 : 0,
            'error': entry.value.ok ? '' : '443:timeout',
          },
      ],
    }),
  )!;
}

VpnServer _server(
  String ip, {
  int score = 1000,
  int speed = 100,
  int port = 443,
}) {
  return VpnServer(
    hostName: 'relay.opengw.net',
    ip: ip,
    countryLong: 'Japan',
    countryShort: 'JP',
    score: score,
    ping: 10,
    speed: speed,
    numVpnSessions: 1,
    uptime: 1,
    openVpnConfigBase64: '',
    port: port,
  );
}

void main() {
  group('reading the published measurements', () {
    test('a relay that did not answer scores below one nobody measured', () {
      final health = _health({
        '203.0.113.7': (ok: false, ms: 0),
      });

      expect(health.scoreFor('203.0.113.7'), greaterThan(0));
      expect(health.scoreFor('203.0.113.8'), isNull);
    });

    test('an answering relay scores below a dead one and an unmeasured one', () {
      final health = _health({
        '203.0.113.7': (ok: true, ms: 900),
        '203.0.113.8': (ok: false, ms: 0),
      });

      final alive = health.scoreFor('203.0.113.7')!;
      expect(alive, lessThan(0));
      expect(alive, lessThan(health.scoreFor('203.0.113.8')!));
      expect(health.healthyCount, 1);
    });

    test('a faster handshake outranks a slower one', () {
      final health = _health({
        '203.0.113.7': (ok: true, ms: 3200),
        '203.0.113.8': (ok: true, ms: 700),
      });

      expect(
        health.scoreFor('203.0.113.8')!,
        lessThan(health.scoreFor('203.0.113.7')!),
      );
    });

    test('a dead verdict outlives the freshness window, a live one does not',
        () {
      // A volunteer host can come back at any time, so an old "dead" only
      // costs one wasted dial; an old "alive" is a guess about a machine that
      // may have vanished, so it must not outrank an unmeasured relay.
      final stale = _health({
        '203.0.113.7': (ok: true, ms: 900),
        '203.0.113.8': (ok: false, ms: 0),
      }, age: const Duration(hours: 20));

      expect(stale.usable, isFalse);
      expect(stale.scoreFor('203.0.113.7'), greaterThan(-40000));
      expect(stale.scoreFor('203.0.113.8'), greaterThan(0));
    });

    test('a bundle older than a week stops vouching for a live relay', () {
      final ancient = _health({
        '203.0.113.7': (ok: true, ms: 900),
      }, age: const Duration(days: 9));

      expect(ancient.usableAsBundledPrior, isFalse);
      expect(ancient.scoreFor('203.0.113.7'), isNull);
    });

    test('a payload that cannot be trusted is refused', () {
      expect(VpnGateHealth.parse('not json'), isNull);
      expect(
        VpnGateHealth.parse(
          jsonEncode({'schema': 2, 'generated_at': '', 'probes': []}),
        ),
        isNull,
      );
      expect(
        VpnGateHealth.parse(
          jsonEncode({
            'schema': VpnGateHealth.schema,
            'generated_at': DateTime.now().toUtc().toIso8601String(),
            'probes': [],
          }),
        ),
        isNull,
      );
      // A millisecond value outside any real handshake is dropped, not trusted.
      expect(
        VpnGateHealth.parse(
          jsonEncode({
            'schema': VpnGateHealth.schema,
            'generated_at': DateTime.now().toUtc().toIso8601String(),
            'probes': [
              {'ip': '203.0.113.7', 'ok': true, 'ms': 999999999, 'port': 443},
            ],
          }),
        ),
        isNull,
      );
    });

    test('scores are only returned for the addresses asked for', () {
      final health = _health({
        '203.0.113.7': (ok: true, ms: 900),
        '203.0.113.8': (ok: false, ms: 0),
      });

      final scores = health.scoresFor(['203.0.113.7', '198.51.100.9']);
      expect(scores.keys, ['203.0.113.7']);
      expect(scores.values.single, lessThan(0));
    });
  });

  group('listener and capacity', () {
    test('a relay measured alive on 992 is dialled on 992', () async {
      final health = VpnGateHealth.parse(
        jsonEncode({
          'schema': VpnGateHealth.schema,
          'generated_at': DateTime.now().toUtc().toIso8601String(),
          'probes': [
            {'ip': '203.0.113.7', 'ok': true, 'ms': 700, 'port': 992},
            {'ip': '203.0.113.8', 'ok': false, 'ms': 0, 'port': 0},
          ],
        }),
      )!;

      expect(health.portFor('203.0.113.7'), 992);
      // A dead or unmeasured row keeps the primary listener.
      expect(health.portFor('203.0.113.8'), 443);
      expect(health.portFor('203.0.113.200'), 443);

      final source = CatalogSource(
        'test',
        () async => [_server('203.0.113.7'), _server('203.0.113.8')],
        health: health,
      );
      final relays = await source.load();

      expect(relays.first.port, 992);
      expect(relays.first.host, '203.0.113.7');
      expect(relays.last.port, 443);
    });

    test('a dead relay is reported dead, an unmeasured one is not', () {
      final health = _health({'203.0.113.7': (ok: false, ms: 0)});

      expect(health.isDead('203.0.113.7'), isTrue);
      expect(health.isDead('203.0.113.8'), isFalse);
      expect(health.msFor('203.0.113.7'), isNull);
    });

    test('inside one latency bucket the faster pipe is listed first', () async {
      // 700 ms and 760 ms describe the same path; the volunteer that
      // publishes ten times the bandwidth is the faster connection.
      final health = _health({
        '203.0.113.7': (ok: true, ms: 760),
        '203.0.113.8': (ok: true, ms: 700),
      });
      final source = CatalogSource(
        'test',
        () async => [
          _server('203.0.113.7', score: 10, speed: 2 * 1024 * 1024),
          _server('203.0.113.8', score: 10, speed: 200 * 1024),
        ],
        health: health,
      );

      final relays = await source.load();

      expect(relays.map((relay) => relay.host).toList(), [
        '203.0.113.7',
        '203.0.113.8',
      ]);
    });

    test('a much lower handshake timeout still wins over bandwidth', () async {
      final health = _health({
        '203.0.113.7': (ok: true, ms: 2400),
        '203.0.113.8': (ok: true, ms: 300),
      });
      final source = CatalogSource(
        'test',
        () async => [
          _server('203.0.113.7', score: 10, speed: 900 * 1024 * 1024),
          _server('203.0.113.8', score: 10, speed: 100 * 1024),
        ],
        health: health,
      );

      final relays = await source.load();

      expect(relays.first.host, '203.0.113.8');
    });
  });

  group('catalog order from measurements', () {
    test('an answering relay is listed before a dead and an unmeasured one',
        () async {
      final health = _health({
        '203.0.113.7': (ok: true, ms: 800),
        '203.0.113.8': (ok: false, ms: 0),
      });
      final source = CatalogSource(
        'test',
        () async => [
          _server('203.0.113.8', score: 9000),
          _server('203.0.113.9', score: 5000),
          _server('203.0.113.7', score: 1),
        ],
        health: health,
      );

      final relays = await source.load();

      expect(relays.map((relay) => relay.host), [
        '203.0.113.7',
        '203.0.113.9',
        '203.0.113.8',
      ]);
    });

    test('the shipped files list every answering relay first', () async {
      final health = VpnGateHealth.parse(
        File('data/vpngate_health.json').readAsStringSync(),
      );
      expect(health, isNotNull);
      final rows = (jsonDecode(File('data/vpngate.json').readAsStringSync())
              as List)
          .whereType<Map>()
          .map((row) => VpnServer.fromJson(Map<String, dynamic>.from(row)))
          .toList();
      expect(rows, isNotEmpty);

      final source = CatalogSource(
        'bundled',
        () async => rows,
        health: health,
      );
      final order = await source.load();
      final alive = [
        for (final relay in order)
          if ((health!.scoreFor(relay.host) ?? 0) < 0) relay.host,
      ];

      // The live-first guarantee holds only while the measurements are inside
      // bundledMaxAge: past that, scoreFor() withholds the negative bonus and
      // only the dead verdict is still believed (a volunteer host can come
      // back at any time). A stale shipped file must not fail the build; the
      // hourly refresh workflow is what keeps the data young.
      if (health!.usableAsBundledPrior) {
        // Safe to ship only if the lead of the list is the measured-live set.
        expect(alive, hasLength(health.healthyCount));
        expect(
          order.take(alive.length).map((relay) => relay.host).toSet(),
          alive.toSet(),
        );
      } else {
        expect(
          alive,
          isEmpty,
          reason: 'stale measurements must not reorder the catalog',
        );
        // Dead relays still sink even when stale: that verdict never expires.
        final dead = order
            .where((relay) => health.isDead(relay.host))
            .map((relay) => relay.host)
            .toList();
        expect(dead, isNotEmpty);
        expect(
          order.take(dead.length).map((relay) => relay.host).toSet(),
          dead.toSet(),
          reason: 'dead relays must still sort to the tail',
        );
      }
    });

    test('without measurements the published score still decides', () async {
      final source = CatalogSource(
        'test',
        () async => [
          _server('203.0.113.8', score: 100),
          _server('203.0.113.9', score: 9000),
        ],
      );

      final relays = await source.load();

      expect(relays.map((relay) => relay.host), [
        '203.0.113.9',
        '203.0.113.8',
      ]);
    });
  });
}
