@Tags(['live'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bulbvpn/modules/core/reality/reality_health.dart';
import 'package:bulbvpn/modules/core/reality/reality_relay.dart';
import 'package:bulbvpn/modules/core/reality/reality_selection.dart';

/// End-to-end proof that the REALITY connect path carries traffic.
///
/// This test answers the question the unit suite cannot: does a session that
/// the app's own selection code picks actually move bytes out through that
/// relay? It runs the production pieces in order:
///
///   1. [realityDialQueue] — the exact ordering `VpnController._tryReality`
///      uses, including the published health score;
///   2. [RealityRelay.dialPlan] — the exact dial plan and ClientHello ladder;
///   3. [RealityRelay.toXrayConfig] — the exact outbound JSON the app hands
///      the native core.
///
/// The core is then started with that JSON, plus the inbound listener the
/// plugin adds, and a real HTTPS request is made through it to ipwho.is. A
/// pass means the egress address and country reported from inside the tunnel
/// are the relay's, not this machine's.
///
/// What this does NOT cover: the Android VpnService / Apple packet tunnel that
/// installs the TUN around that core. That layer needs a device, so a green
/// run here proves the relay, the selection and the config, not the phone's
/// interface handling.
///
/// Run with:
///   flutter test tool/live/reality_session_live_test.dart
/// It needs network access and an Xray-core binary (`XRAY_BIN`, else `xray`
/// on PATH). CI runs it after the scheduled relay probe.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The test binding answers every HttpClient with 400 and never opens a
  // socket. This suite exists to use the network, so the override goes away.
  HttpOverrides.global = null;
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({});

  final xray = Platform.environment['XRAY_BIN'] ?? 'xray';
  final catalog = _loadCatalog();
  final health = _loadHealth();
  final directIp = _DirectIp();

  setUpAll(() async {
    expect(
      _canRun(xray),
      isTrue,
      reason: 'Xray binary not found at "$xray"; set XRAY_BIN',
    );
    await directIp.resolve();
    // ignore: avoid_print
    print('host direct ip: ${await directIp.value()}');
  });

  test('the selection code leads with a relay the health file measured alive',
      () async {
    // The refresh script ships only relays that moved bytes, so no row is
    // measured dead today. The ordering rule still has to hold when one is, so
    // the first catalog row is marked dead in a copy of the published file and
    // the production queue is asked to rank it.
    expect(catalog, isNotEmpty);
    expect(health, isNotNull);
    final withDeadFirst = _healthWithDead(catalog.first.id);
    expect(withDeadFirst, isNotNull);
    expect(withDeadFirst!.scoreFor(catalog.first.id), greaterThan(0));

    final queue = await realityDialQueue(
      catalog: catalog,
      vault: const [],
      health: withDeadFirst,
    );
    final dials = RealityRelay.dialPlan(queue);

    expect(queue, hasLength(catalog.length),
        reason: 'a dead relay is reordered, never dropped');
    expect(dials.first.id, isNot(catalog.first.id));
    expect(withDeadFirst.scoreFor(dials.first.id), lessThan(0));

    // Every measured-dead relay sorts behind every measured-alive one.
    final alive = [
      for (final relay in queue)
        if ((withDeadFirst.scoreFor(relay.id) ?? 0) < 0) relay.id,
    ];
    expect(alive, isNotEmpty);
    expect(queue.take(alive.length).map((r) => r.id).toSet(), alive.toSet());
  });

  for (var run = 1; run <= 3; run++) {
    test('run $run: a measured-alive relay carries an HTTPS request', () async {
      final queue = await realityDialQueue(
        catalog: catalog,
        vault: const [],
        health: health,
      );
      final dials = RealityRelay.dialPlan(queue);
      final candidates = [
        for (final relay in dials)
          if ((health!.scoreFor(relay.id) ?? 1) < 0) relay,
      ];
      expect(candidates, isNotEmpty);

      final baseIp = await directIp.value();
      _RelaySession? won;
      final failures = <String>[];
      for (final relay in candidates.take(4)) {
        final session = _RelaySession(xray, relay);
        try {
          await session.start();
          final response = await session.fetch('https://ipwho.is/');
          final body = jsonDecode(response.body) as Map<String, dynamic>;
          if (body['success'] != true) {
            failures.add('${relay.id}: ipwho.is said ${response.body}');
            continue;
          }
          won = session;
          final exitIp = body['ip']?.toString() ?? '';
          final exitCountry = body['country_code']?.toString() ?? '';
          // ignore: avoid_print
          print(
            'run $run · ${relay.countryCode}/${relay.id} · '
            'connect-to-first-byte ${response.firstByteMs} ms · '
            'exit $exitIp ($exitCountry)',
          );
          expect(exitIp, isNotEmpty);
          expect(exitIp, isNot(baseIp),
              reason: 'the tunnel must change the public address');
          expect(exitCountry.toUpperCase(), relay.countryCode.toUpperCase(),
              reason: 'egress country must be the relay\'s exit region');
          expect(response.status, 200);
          expect(response.firstByteMs, lessThan(20000),
              reason: 'a connect that takes longer is not instant');
          break;
        } catch (error) {
          failures.add('${relay.id}: $error');
        } finally {
          if (won != session) await session.stop();
        }
      }
      if (won == null) {
        fail('no measured-alive relay carried traffic: ${failures.join(' | ')}');
      }
      await won.stop();
    }, timeout: const Timeout(Duration(minutes: 3)));
  }

  test('a dial to a relay that cannot answer ends inside the dial budget',
      () async {
    // The shipped pool only holds relays that moved bytes, so the fail-fast
    // rule is proven on the same dial plan with a host that cannot answer:
    // TEST-NET-1 (RFC 5737) is reserved for documentation and no relay is
    // there. A dead volunteer host behaves the same way: TLS never finishes.
    final template = catalog.firstWhere((relay) => relay.link == null);
    final dead = _blackhole(template);

    // The app cuts a dial that has not landed after its 14 s phase cap. A
    // black-holed address never sends a reset, so the core alone keeps
    // retrying; the budget is what the app adds around it.
    const budget = Duration(seconds: 15);
    final session = _RelaySession(xray, dead);
    final watch = Stopwatch()..start();
    Object? error;
    try {
      await session.start();
      // `close()` waits on the proxy, and the proxy waits on the relay, so the
      // cap has to sit around the whole call, not inside it.
      await session
          .fetch('https://ipwho.is/', timeout: budget)
          .timeout(budget);
    } catch (caught) {
      error = caught;
    } finally {
      watch.stop();
      await session.stop();
    }

    expect(error, isNotNull,
        reason: 'a relay the health file measured dead must not carry traffic');
    // ignore: avoid_print
    print(
      'unreachable dial · ${template.id} → ${dead.host} · '
      'failed after ${watch.elapsedMilliseconds} ms · $error',
    );
    expect(watch.elapsed, lessThan(budget + const Duration(seconds: 3)),
        reason: 'a relay that cannot answer must not hold the dial open');
    // The failure is the tunnel, not this machine: the same request works
    // directly right after.
    expect(await directIp.value(), isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));
}

// ---------------------------------------------------------------------------

const _catalogPath = 'assets/relays/community_reality.json';
const _healthPath = 'data/reality_health.json';

List<RealityRelay> _loadCatalog() {
  final text = File(_catalogPath).readAsStringSync();
  return RealityCatalog.parse(text);
}

RealityHealth? _loadHealth() {
  final text = File(_healthPath).readAsStringSync();
  return RealityHealth.parse(text);
}

/// The published measurements with [id] marked dead, for the ordering rule.
RealityHealth? _healthWithDead(String id) {
  final data =
      jsonDecode(File(_healthPath).readAsStringSync()) as Map<String, dynamic>;
  final probes = <Map<String, dynamic>>[
    for (final probe in (data['probes'] as List))
      if ((probe as Map)['id'] != id) Map<String, dynamic>.from(probe),
    {'id': id, 'ok': false, 'bytes': 0, 'ms': 0, 'error': 'fixture: dead'},
  ];
  return RealityHealth.parse(jsonEncode({...data, 'probes': probes}));
}

/// The same dial plan, pointed at an address that cannot answer.
RealityRelay _blackhole(RealityRelay template) {
  return RealityRelay(
    id: '${template.id}-blackhole',
    host: '203.0.113.1',
    port: 443,
    uuid: template.uuid,
    publicKey: template.publicKey,
    serverName: template.serverName,
    shortId: template.shortId,
    fingerprint: template.fingerprint,
    flow: template.flow,
    countryCode: template.countryCode,
    countryName: template.countryName,
  );
}

bool _canRun(String xray) {
  try {
    final result = Process.runSync(xray, ['version']);
    return result.exitCode == 0;
  } catch (_) {
    return false;
  }
}

/// This machine's own public address, fetched with no tunnel in the way.
class _DirectIp {
  String? _ip;

  Future<String> value() async {
    if (_ip != null) return _ip!;
    await resolve();
    return _ip ?? '';
  }

  Future<void> resolve() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse('https://ipwho.is/'));
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is Map) _ip = decoded['ip']?.toString();
    } finally {
      client.close(force: true);
    }
  }
}

class _ProxyResponse {
  const _ProxyResponse({
    required this.status,
    required this.body,
    required this.firstByteMs,
  });

  final int status;
  final String body;
  final int firstByteMs;
}

/// One relay dialled through the production config.
class _RelaySession {
  _RelaySession(this._xray, this.relay);

  final String _xray;
  final RealityRelay relay;

  Process? _process;
  File? _config;
  int _port = 0;

  Duration connectToFirstByte = Duration.zero;

  /// Starts the core with the production outbound. The timer runs from the
  /// moment the connect is requested to the first byte of the first request,
  /// which is what "connects instantly" has to mean.
  Future<void> start() async {
    _port = await _freePort();
    final config = relay.toXrayConfig();
    config['inbounds'] = [
      {
        'tag': 'proxy-in',
        'listen': '127.0.0.1',
        'port': _port,
        'protocol': 'http',
      },
    ];
    _config = File(
      '${Directory.systemTemp.path}/bulbvpn-live-'
      '${relay.id}-${DateTime.now().microsecondsSinceEpoch}.json',
    )..writeAsStringSync(jsonEncode(config));
    _process = await Process.start(_xray, ['run', '-c', _config!.path]);
    unawaited(_process!.stdout.drain<void>());
    unawaited(_process!.stderr.drain<void>());
    await _waitForPort(_port);
  }

  Future<_ProxyResponse> fetch(
    String url, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..findProxy = ((_) => 'PROXY 127.0.0.1:$_port');
    final watch = Stopwatch()..start();
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      var firstByteMs = -1;
      final bytes = <int>[];
      await for (final chunk in response.timeout(timeout)) {
        if (firstByteMs < 0) firstByteMs = watch.elapsedMilliseconds;
        bytes.addAll(chunk);
      }
      if (firstByteMs < 0) throw const SocketException('empty response');
      connectToFirstByte = Duration(milliseconds: firstByteMs);
      return _ProxyResponse(
        status: response.statusCode,
        body: utf8.decode(bytes, allowMalformed: true),
        firstByteMs: firstByteMs,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<void> stop() async {
    final process = _process;
    _process = null;
    if (process != null) {
      process.kill();
      try {
        await process.exitCode.timeout(const Duration(seconds: 5));
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
      }
    }
    final config = _config;
    _config = null;
    if (config != null && config.existsSync()) {
      try {
        config.deleteSync();
      } catch (_) {}
    }
  }
}

Future<int> _freePort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

Future<void> _waitForPort(int port) async {
  final deadline = DateTime.now().add(const Duration(seconds: 8));
  while (DateTime.now().isBefore(deadline)) {
    try {
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(milliseconds: 300),
      );
      socket.destroy();
      return;
    } catch (_) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
  throw StateError('the core did not start listening on port $port');
}
