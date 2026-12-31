import 'dart:convert';
import 'dart:io';

import 'package:bulbvpn/services/ip_who_is.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('IpWhoIsInfo.fromJson', () {
    test('parses a successful response', () {
      final json = <String, dynamic>{
        'ip': '203.0.113.5',
        'success': true,
        'city': 'Berlin',
        'region': 'Berlin',
        'country': 'Germany',
        'country_code': 'DE',
        'latitude': 52.52,
        'longitude': 13.405,
        'timezone': {'id': 'Europe/Berlin'},
        'connection': {'isp': 'Example ISP', 'asn': 'AS12345'},
      };
      final info = IpWhoIsInfo.fromJson(json);
      expect(info.success, isTrue);
      expect(info.ip, '203.0.113.5');
      expect(info.city, 'Berlin');
      expect(info.region, 'Berlin');
      expect(info.country, 'Germany');
      expect(info.countryCode, 'DE');
      expect(info.isp, 'Example ISP');
      expect(info.asn, 'AS12345');
      expect(info.latitude, 52.52);
      expect(info.longitude, 13.405);
      expect(info.timezone, 'Europe/Berlin');
    });

    test('returns failure when success is false', () {
      final json = <String, dynamic>{
        'ip': '203.0.113.5',
        'success': false,
      };
      final info = IpWhoIsInfo.fromJson(json);
      expect(info.success, isFalse);
      expect(info.ip, '');
    });

    test('returns failure when ip is empty', () {
      final json = <String, dynamic>{
        'ip': '',
        'success': true,
      };
      final info = IpWhoIsInfo.fromJson(json);
      expect(info.success, isFalse);
    });

    test('handles missing optional fields', () {
      final json = <String, dynamic>{
        'ip': '10.0.0.1',
        'success': true,
      };
      final info = IpWhoIsInfo.fromJson(json);
      expect(info.success, isTrue);
      expect(info.ip, '10.0.0.1');
      expect(info.city, '');
      expect(info.isp, '');
      expect(info.asn, '');
    });

    test('handles asn as number', () {
      final json = <String, dynamic>{
        'ip': '10.0.0.1',
        'success': true,
        'connection': {'isp': 'ISP', 'asn': 12345},
      };
      final info = IpWhoIsInfo.fromJson(json);
      expect(info.asn, '12345');
    });
  });

  test('the connected exit lookup retries after one slow answer', () {
    final source = File(
      'lib/shared/providers/ip_info_provider.dart',
    ).readAsStringSync();
    expect(
      source,
      contains('Future<void> _fetchExit({bool force = false, int retries = 2}) async'),
    );
    expect(
      source,
      contains('for (var attempt = 0; attempt < 3; attempt++)'),
      reason: 'one timed-out ipwho.is request must not leave the card bare',
    );
    expect(source, contains('unawaited(_fetchExit(force: true, retries: retries - 1));'));
    expect(source, contains('_afterRetryTimer?.cancel();'));
  });

  group('IpWhoIsService.fetch', () {
    test('fetches current IP when no ip given', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), 'https://ipwho.is');
        return http.Response(
          jsonEncode({
            'ip': '1.2.3.4',
            'success': true,
            'city': 'Tehran',
            'country': 'Iran',
            'country_code': 'IR',
          }),
          200,
        );
      });
      final service = IpWhoIsService(client: client);
      final info = await service.fetch();
      expect(info.success, isTrue);
      expect(info.ip, '1.2.3.4');
      expect(info.country, 'Iran');
    });

    test('fetches specific IP', () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), 'https://ipwho.is/8.8.8.8');
        return http.Response(
          jsonEncode({
            'ip': '8.8.8.8',
            'success': true,
            'city': 'Mountain View',
            'country': 'United States',
            'country_code': 'US',
          }),
          200,
        );
      });
      final service = IpWhoIsService(client: client);
      final info = await service.fetch(ip: '8.8.8.8');
      expect(info.success, isTrue);
      expect(info.ip, '8.8.8.8');
    });

    test('returns failure on non-200 status', () async {
      final client = MockClient((request) async {
        return http.Response('rate limited', 429);
      });
      final service = IpWhoIsService(client: client);
      final info = await service.fetch();
      expect(info.success, isFalse);
    });

    test('returns failure on timeout', () async {
      final client = MockClient((request) async {
        await Future<void>.delayed(const Duration(seconds: 10));
        return http.Response('{}', 200);
      });
      final service = IpWhoIsService(client: client, timeout: const Duration(milliseconds: 50));
      final info = await service.fetch();
      expect(info.success, isFalse);
    });

    test('returns failure on network error', () async {
      final client = MockClient((request) async {
        throw Exception('network error');
      });
      final service = IpWhoIsService(client: client);
      final info = await service.fetch();
      expect(info.success, isFalse);
    });
  });
}