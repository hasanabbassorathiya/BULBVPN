import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bulbvpn/modules/core/relay_target.dart';
import 'package:bulbvpn/modules/core/split_tunnel.dart';
import 'package:bulbvpn/modules/core/vpn_server.dart';
import 'package:bulbvpn/modules/core/softether_vpn.dart';
import 'package:bulbvpn/modules/core/vpn_gate_candidates.dart';

/// The live catalog, captured with:
///
///   curl -sS https://www.vpngate.net/api/iphone/ \
///     -o test/fixtures/vpngate_live.csv
///
/// on 2026-12-13. It is the raw response: a `*vpn_servers` banner, the
/// `#HostName,...` header, 95 relay rows, and each row's base64 SoftEther
/// `.ovpn` profile. Nothing in it was edited, so a parse bug shows up here
/// before it shows up on a phone.
const _fixture = 'test/fixtures/vpngate_live.csv';

/// The alternate JSON mirror the docs list, captured the same day with:
///
///   curl -sS \
///     https://raw.githubusercontent.com/alihusains/apigate/main/response.json \
///     -o test/fixtures/vpngate_mirror.json
///
/// It answers with the same columns as the CSV, as a list of objects.
const _mirrorFixture = 'test/fixtures/vpngate_mirror.json';

/// One row of the captured response, for the exact-shape assertions below.
const _capturedFirstRowIp = '219.100.37.55';
const _capturedFirstRowSni = 'public-vpn-90.opengw.net';
const _capturedFirstRowCountry = 'JP';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String raw;

  setUpAll(() {
    raw = File(_fixture).readAsStringSync();
  });

  group('the captured catalog parses with the shipped parser', () {
    test('the capture is the real response shape', () {
      expect(raw, startsWith('*vpn_servers'));
      expect(raw, contains('#HostName,IP,Score,Ping,Speed'));
      expect(raw, contains('OpenVPN_ConfigData_Base64'));
      expect(raw.split('\n').length, greaterThan(50));
    });

    test('the relay rows that carry a profile become candidates', () {
      final candidates = VpnGateCandidates.parseCsv(raw);

      // The capture holds 95 relay rows. The shipped list keeps the 40 fastest
      // preferred endpoints plus their TCP/443 clones, so the count sits above
      // 40. Zero here was the live bug: the CRLF header hid the base64 column
      // and the parser returned nothing while the catalog looked loaded.
      expect(candidates, isNotEmpty);
      expect(candidates.length, greaterThanOrEqualTo(40));
      expect(
        candidates.where((c) => c.ip == _capturedFirstRowIp),
        isNotEmpty,
      );
    });

    test('each candidate carries a dialable address, port and protocol', () {
      final candidates = VpnGateCandidates.parseCsv(raw);
      final ipv4 = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');

      for (final candidate in candidates) {
        expect(candidate.ip, matches(ipv4), reason: 'address');
        expect(candidate.port, inInclusiveRange(1, 65535), reason: 'port');
        expect(candidate.protocol, anyOf('tcp', 'udp'), reason: 'protocol');
        expect(candidate.config, contains('<ca>'), reason: 'profile body');
      }
      // The public pool answers SoftEther on 443; at least one candidate must
      // be on it or the dial plan asks for a listener nobody serves.
      expect(candidates.where((c) => c.port == 443), isNotEmpty);
    });

    test('the profile keeps the credentials and the TLS name', () {
      final candidates = VpnGateCandidates.parseCsv(raw);
      final first = candidates.firstWhere((c) => c.ip == _capturedFirstRowIp);

      expect(first.sni, _capturedFirstRowSni);
      expect(first.countryCode, _capturedFirstRowCountry);
      expect(first.countryName, 'Japan');
      // VPN Gate publishes the transport account `vpn`/`vpn` for every relay.
      // A profile handed to a client without it sits in AUTH forever.
      expect(first.config, contains('<auth-user-pass>'));
      expect(first.config, contains('vpn\nvpn'));
      // The parser must not leave the comment that disables credentials.
      expect(first.config, isNot(contains('#auth-user-pass')));
    });

    test('the profile engine lines follow the platform, not the capture', () {
      final candidates = VpnGateCandidates.parseCsv(raw);
      final first = candidates.firstWhere((c) => c.ip == _capturedFirstRowIp);

      if (Platform.isAndroid || Platform.isWindows) {
        expect(first.config, contains('compat-mode 2.4.0'));
        expect(first.config, contains('data-ciphers AES-128-CBC'));
      } else {
        // iOS/iPadOS/macOS reject those directives.
        expect(first.config, isNot(contains('compat-mode')));
        expect(first.config, isNot(contains('provider')));
      }
    });
  });

  group('the parser reads columns by name, not by position', () {
    test('a reordered header still yields the right address', () {
      final raw = File(_fixture).readAsStringSync();
      final row = raw
          .split(RegExp(r'\r?\n'))
          .firstWhere((l) => l.contains(',$_capturedFirstRowIp,'));
      final cells = row.split(',');
      final b64 = cells.last;
      // Same relay, same profile, columns in a different order.
      final reordered = [
        '*vpn_servers',
        '#IP,HostName,CountryShort,CountryLong,OpenVPN_ConfigData_Base64',
        '$_capturedFirstRowIp,public-vpn-90,JP,Japan,$b64',
      ].join('\r\n');

      final candidates = VpnGateCandidates.parseCsv(reordered);

      expect(candidates, isNotEmpty);
      expect(candidates.first.ip, _capturedFirstRowIp);
      expect(candidates.first.countryCode, 'JP');
      expect(candidates.first.sni, _capturedFirstRowSni);
    });
  });

  group('the alternate mirror parses too', () {
    test('the mirror rows become the same kind of candidate', () {
      final body = File(_mirrorFixture).readAsStringSync();
      final candidates = VpnGateCandidates.parseJsonMirror(body);

      expect(candidates, isNotEmpty);
      expect(candidates.length, greaterThanOrEqualTo(40));
      final first = candidates.first;
      expect(first.ip, isNotEmpty);
      expect(first.port, inInclusiveRange(1, 65535));
      expect(first.protocol, anyOf('tcp', 'udp'));
      expect(first.config, contains('<auth-user-pass>'));
    });
  });

  group('the published catalog row also reaches a dial target', () {
    test('a shipped catalog row builds the same request the parser builds', () {
      // This is the path the app takes when the bundled list already exists:
      // the row is a VpnServer, and the connect path turns it into a target.
      final rows = (jsonDecode(File('data/vpngate.json').readAsStringSync())
              as List)
          .whereType<Map>()
          .map((row) => VpnServer.fromJson(Map<String, dynamic>.from(row)))
          .where((server) => server.ip.isNotEmpty && server.hostName.isNotEmpty)
          .toList();
      expect(rows, isNotEmpty);

      final row = rows.first;
      final target = RelayTarget(
        dial: row.ip,
        sni: SoftEtherVpn.fqdn(row.hostName),
        port: row.port,
        countryCode: row.countryShort.toUpperCase(),
        countryName: row.displayCountry,
        pingMs: row.ping,
        source: 'selected',
      );

      expect(target.dial, matches(RegExp(r'^\d{1,3}(\.\d{1,3}){3}$')));
      expect(target.sni, endsWith('.opengw.net'));
      expect(target.port, 443);

      final args = SoftEtherVpn.connectArgs(
        dial: target.dial,
        sni: target.sni,
        port: target.port,
        mode: TunnelMode.all,
      );
      expect(args['host'], row.ip);
      expect(args['sni'], target.sni);
    });
  });

  group('auto-pick turns the catalog into dial targets', () {
    test('the first target is a real relay on the primary listener', () {
      final candidates = VpnGateCandidates.parseCsv(raw);
      final targets = candidateDialTargets(
        candidates,
        seen: <String>{},
        limit: 8,
      );

      expect(targets, hasLength(8));
      final first = targets.first;
      expect(first.dial, matches(RegExp(r'^\d{1,3}(\.\d{1,3}){3}$')));
      expect(first.sni, endsWith('.opengw.net'));
      expect(first.port, 443);
      expect(first.countryCode, hasLength(2));
      expect(first.source, 'fresh');
      // The dial address and the certificate name must not be swapped: the
      // tunnel dials the IP and verifies the name.
      expect(first.dial, isNot(first.sni));
    });

    test('one address is dialled once, even with its clones', () {
      final candidates = VpnGateCandidates.parseCsv(raw);
      final targets = candidateDialTargets(
        candidates,
        seen: <String>{},
        limit: 40,
      );

      final dials = targets.map((t) => t.dial).toList();
      expect(dials.toSet(), hasLength(dials.length));
    });

    test('a filter keeps the pick inside the chosen country', () {
      final candidates = VpnGateCandidates.parseCsv(raw);
      final targets = candidateDialTargets(
        candidates,
        seen: <String>{},
        limit: 4,
        accept: (candidate) => candidate.countryCode == 'JP',
      );

      expect(targets, isNotEmpty);
      expect(targets.every((t) => t.countryCode == 'JP'), isTrue);
    });
  });

  group('the picked relay reaches the tunnel layer well-formed', () {
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SoftEtherVpn.channel, (call) async {
            calls.add(call);
            if (call.method == 'connect') {
              return <String, Object>{'ok': true, 'detail': 'connected'};
            }
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SoftEtherVpn.channel, null);
    });

    test('pick-then-connect sends host, sni, port and route', () async {
      final candidates = VpnGateCandidates.parseCsv(raw);
      final target = candidateDialTargets(
        candidates,
        seen: <String>{},
        limit: 1,
      ).single;

      final result = await SoftEtherVpn.connect(
        dial: target.dial,
        sni: target.sni,
        port: target.port,
      );

      expect(result.ok, isTrue, reason: 'no error path may be taken');
      expect(result.detail, 'connected');
      expect(calls, hasLength(1));

      final call = calls.single;
      expect(call.method, 'connect');
      final args = Map<String, Object?>.from(call.arguments as Map);
      expect(args['host'], target.dial);
      expect(args['sni'], target.sni);
      expect(args['port'], 443);
      expect(args['mode'], TunnelMode.all.name);
      expect(args['apps'], isEmpty);
      // The tunnel dials an address and verifies a name; neither may be blank.
      expect((args['host'] as String).trim(), isNotEmpty);
      expect((args['sni'] as String).trim(), isNotEmpty);
    });

    test('a native rejection comes back as a failure with its reason', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SoftEtherVpn.channel, (call) async {
            return <String, Object>{'ok': false, 'detail': 'AUTH failed'};
          });

      final result = await SoftEtherVpn.connect(
        dial: _capturedFirstRowIp,
        sni: _capturedFirstRowSni,
      );

      expect(result.ok, isFalse);
      expect(result.detail, 'AUTH failed');
    });

    test('a per-app route carries the package list, all-traffic does not', () {
      final all = SoftEtherVpn.connectArgs(
        dial: _capturedFirstRowIp,
        sni: _capturedFirstRowSni,
        mode: TunnelMode.all,
        apps: const ['com.example.app'],
      );
      expect(all['apps'], isEmpty);

      final only = SoftEtherVpn.connectArgs(
        dial: _capturedFirstRowIp,
        sni: _capturedFirstRowSni,
        mode: TunnelMode.allow,
        apps: const ['com.example.app'],
      );
      expect(only['apps'], ['com.example.app']);
      expect(only['mode'], 'allow');
    });
  });

  group('a target without a catalog row is still dialable', () {
    test('a missing SNI falls back to the address, never to an empty name', () {
      final args = SoftEtherVpn.connectArgs(
        dial: _capturedFirstRowIp,
        sni: '',
        mode: TunnelMode.all,
      );

      expect(args['sni'], _capturedFirstRowIp);
    });

    test('an address with no candidate still builds a complete request', () {
      final target = RelayTarget(dial: '203.0.113.9', sni: '');
      final args = SoftEtherVpn.connectArgs(
        dial: target.dial,
        sni: target.sni,
        port: target.port,
        mode: TunnelMode.all,
      );

      expect(args['host'], '203.0.113.9');
      expect(args['port'], 443);
      expect(args['mode'], 'all');
    });
  });
}
