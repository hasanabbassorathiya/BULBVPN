import 'dart:convert';

import 'package:bulbvpn/modules/core/vpn_server.dart';

/// The VPN Gate relay BULBVPN features for one-tap-ish setup.
///
/// public-vpn-71 is a long-lived VPN Gate (University of Tsukuba) volunteer
/// relay in Japan. It publishes SoftEther (TCP 443, used by the in-app Apple
/// tunnel) and L2TP/IPsec with the well-known published credentials used by
/// every VPN Gate transport (account `vpn`, password `vpn`, pre-shared key
/// `vpn`). It is a community relay, not BULBVPN infrastructure: traffic exits
/// through a third party and must never be presented as private.
class VpnGateRelay {
  const VpnGateRelay._();

  static const String host = 'public-vpn-71.opengw.net';
  static const String ip = '219.100.37.25';
  static const String countryCode = 'JP';
  static const String countryName = 'Japan';

  /// L2TP/IPsec pre-shared key published by VPN Gate for every relay's
  /// L2TP transport (see the VPN Gate how-to pages).
  static const String l2tpAccount = 'vpn';
  static const String l2tpPassword = 'vpn';
  static const String l2tpSecret = 'vpn';

  static const String howToL2tp = 'https://www.vpngate.net/en/howto_l2tp.aspx';

  /// Synthetic catalog row for the featured relay. The bundled catalog does
  /// not ship this row because it is pinned by the app, not scraped.
  ///
  /// The embedded profile is intentionally minimal: on Apple the controller
  /// only reads the `remote` line to dial the SoftEther tunnel, it is never
  /// handed to an OpenVPN engine.
  static VpnServer get featured => VpnServer(
        hostName: host,
        ip: ip,
        countryLong: countryName,
        countryShort: countryCode,
        score: 0,
        ping: 0,
        speed: 0,
        numVpnSessions: 0,
        uptime: 0,
        openVpnConfigBase64: base64Encode(utf8.encode(_profile)),
      );

  static const String _profile = '''
# BULBVPN featured relay — VPN Gate Japan (SoftEther over TCP 443).
# Used only for host extraction by the in-app tunnel. Not an OpenVPN profile.
client
dev tun
proto tcp
remote 219.100.37.25 443
nobind
verb 3
''';
}
