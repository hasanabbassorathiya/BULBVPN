import 'dart:convert';
import 'dart:io';

/// Resolves a hostname to an IP address using DNS over HTTPS (DoH).
/// Uses Cloudflare's DoH endpoint, which is reachable through the VPN proxy.
class DohResolver {
  static const _dohUrl = 'https://1.1.1.1/dns-query';

  /// Resolves [hostname] to a list of IP addresses using DoH.
  /// Returns an empty list on failure.
  static Future<List<String>> resolve(String hostname) async {
    try {
      final client = HttpClient();
      final request = await client.getUrl(
        Uri.parse('$_dohUrl?name=$hostname&type=A'),
      );
      request.headers.set('Accept', 'application/dns-json');
      request.headers.set('Host', 'cloudflare-dns.com');
      final response = await request.close();
      if (response.statusCode != 200) {
        await response.drain<void>();
        client.close(force: true);
        return [];
      }
      final body = await response.transform(utf8.decoder).join();
      client.close(force: true);
      final json = jsonDecode(body) as Map<String, dynamic>;
      final answers = json['Answer'] as List<dynamic>?;
      if (answers == null) return [];
      return answers
          .where((a) => a is Map<String, dynamic> && a['type'] == 1)
          .map((a) => (a as Map<String, dynamic>)['data'] as String)
          .toList();
    } catch (_) {
      return [];
    }
  }
}