import 'dart:convert';

import 'package:bulbvpn/modules/core/reality/reality_health.dart';
import 'package:bulbvpn/modules/core/reality/reality_relay.dart';
import 'package:bulbvpn/modules/core/reality/reality_selection.dart';
import 'package:bulbvpn/modules/core/relay_target.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The connect path picks one relay first, and every other relay exists only
/// as a fallback. These tests pin that order offline; the live suite in
/// `tool/live` then proves a first pick actually carries traffic.
RealityRelay _relay(String id, {String country = 'DE'}) => RealityRelay(
  id: id,
  host: '203.0.113.${id.hashCode.abs() % 200}',
  port: 443,
  uuid: 'u',
  publicKey: 'k',
  serverName: 'www.example.com',
  countryCode: country,
);

RealityHealth _health(Map<String, bool> alive) {
  return RealityHealth.parse(
    jsonEncode({
      'schema': RealityHealth.schema,
      'generated_at': DateTime.now().toUtc().toIso8601String(),
      'probes': [
        for (final entry in alive.entries)
          {
            'id': entry.key,
            'ok': entry.value,
            'bytes': entry.value ? 65536 : 0,
            'ms': entry.value ? 900 : 0,
          },
      ],
    }),
  )!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('a measured-dead relay is never first, even when the list starts with it',
      () async {
    final dead = _relay('dead-1');
    final alive = _relay('alive-1');
    final health = _health({'dead-1': false, 'alive-1': true});

    final queue = await realityDialQueue(
      catalog: [dead, alive],
      vault: const [],
      health: health,
    );

    expect(queue.map((relay) => relay.id), ['alive-1', 'dead-1']);
    expect(RealityRelay.dialPlan(queue).first.id, 'alive-1');
  });

  test('an unmeasured relay sorts between a live one and a dead one', () async {
    final health = _health({'dead-1': false, 'alive-1': true});
    final queue = await realityDialQueue(
      catalog: [_relay('dead-1'), _relay('fresh-1'), _relay('alive-1')],
      vault: const [],
      health: health,
    );

    expect(queue.map((relay) => relay.id), ['alive-1', 'fresh-1', 'dead-1']);
  });

  test('the user pick and their own servers lead the community pool', () async {
    final health = _health({'alive-1': true});
    final picked = _relay('picked-1');
    final mine = _relay('mine-1');
    final queue = await realityDialQueue(
      catalog: [_relay('alive-1'), picked, mine],
      vault: [mine],
      selectedId: 'picked-1',
      health: health,
    );

    expect(queue.take(2).map((relay) => relay.id), ['picked-1', 'mine-1']);
    expect(queue, hasLength(3));
  });

  test('this network\'s anchor is dialled before the pool', () async {
    final health = _health({'alive-1': true});
    final catalog = [_relay('alive-1'), _relay('anchor-1')];
    final queue = await realityDialQueue(
      catalog: catalog,
      vault: const [],
      anchor: RelayTarget(dial: catalog[1].host, sni: '', port: 443),
      health: health,
    );

    // A relay that worked on this network last time is the best guess it will
    // work again, so it leads even though health ranks the other one alive.
    expect(queue.first.id, 'anchor-1');
  });

  test('no health file leaves the published order alone', () async {
    final queue = await realityDialQueue(
      catalog: [_relay('a'), _relay('b')],
      vault: const [],
    );

    expect(queue.map((relay) => relay.id), ['a', 'b']);
  });
}
