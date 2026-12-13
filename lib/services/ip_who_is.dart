import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Rich IP information from https://ipwho.is/.
class IpWhoIsInfo {
  final String ip;
  final String city;
  final String region;
  final String country;
  final String countryCode;
  final String isp;
  final String asn;
  final double latitude;
  final double longitude;
  final String timezone;
  final bool success;

  const IpWhoIsInfo({
    required this.ip,
    required this.city,
    required this.region,
    required this.country,
    required this.countryCode,
    required this.isp,
    required this.asn,
    required this.latitude,
    required this.longitude,
    required this.timezone,
    required this.success,
  });

  factory IpWhoIsInfo.fromJson(Map<String, dynamic> json) {
    final ip = (json['ip'] as String?) ?? '';
    if (ip.isEmpty || json['success'] == false) {
      return const IpWhoIsInfo(
        ip: '',
        city: '',
        region: '',
        country: '',
        countryCode: '',
        isp: '',
        asn: '',
        latitude: 0,
        longitude: 0,
        timezone: '',
        success: false,
      );
    }

    final connection = json['connection'];
    final connMap = connection is Map<String, dynamic> ? connection : null;

    final countryName = json['country'];
    final country = countryName is String ? countryName : '';

    final countryCode = (json['country_code'] as String?) ?? '';

    final regionName = json['region'];
    final region = regionName is String ? regionName : '';

    final city = (json['city'] as String?) ?? '';

    final isp = connMap != null && connMap['isp'] is String
        ? connMap['isp'] as String
        : '';

    final asn = connMap != null && connMap['asn'] is String
        ? connMap['asn'] as String
        : (connMap != null && connMap['asn'] != null
            ? connMap['asn'].toString()
            : '');

    final lat = json['latitude'];
    final latitude = lat is num ? lat.toDouble() : 0.0;

    final lon = json['longitude'];
    final longitude = lon is num ? lon.toDouble() : 0.0;

    final timezoneMap = json['timezone'];
    final tz = timezoneMap is Map<String, dynamic>
        ? (timezoneMap['id'] as String? ?? '')
        : (timezoneMap is String ? timezoneMap : '');

    return IpWhoIsInfo(
      ip: ip,
      city: city,
      region: region,
      country: country,
      countryCode: countryCode,
      isp: isp,
      asn: asn,
      latitude: latitude,
      longitude: longitude,
      timezone: tz,
      success: true,
    );
  }
}

/// Service that fetches IP information from https://ipwho.is/.
class IpWhoIsService {
  IpWhoIsService({
    http.Client? client,
    Duration timeout = const Duration(seconds: 8),
  })  : _client = client ?? http.Client(),
        _timeout = timeout;

  final http.Client _client;
  final Duration _timeout;

  static const String _baseUrl = 'https://ipwho.is';

  /// Fetches IP info for the caller's current IP (no [ip] given) or for a
  /// specific [ip] address.
  Future<IpWhoIsInfo> fetch({String? ip}) async {
    final target = (ip == null || ip.isEmpty)
        ? _baseUrl
        : '$_baseUrl/$ip';
    try {
      final res = await _client.get(Uri.parse(target)).timeout(_timeout);
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        return IpWhoIsInfo.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>,
        );
      }
      return IpWhoIsInfo.fromJson(const {});
    } catch (_) {
      return const IpWhoIsInfo(
        ip: '',
        city: '',
        region: '',
        country: '',
        countryCode: '',
        isp: '',
        asn: '',
        latitude: 0,
        longitude: 0,
        timezone: '',
        success: false,
      );
    }
  }
}