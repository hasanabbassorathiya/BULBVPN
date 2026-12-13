import 'package:bulbvpn/services/ip_who_is.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Provides the [IpWhoIsService] instance.
final ipWhoIsServiceProvider = Provider<IpWhoIsService>((ref) {
  return IpWhoIsService();
});

/// Async IP info for the current connection. Re-fetches when [ip] changes.
final ipWhoIsInfoProvider =
    FutureProvider.family<IpWhoIsInfo, String?>((ref, ip) async {
  final service = ref.read(ipWhoIsServiceProvider);
  return service.fetch(ip: ip);
});