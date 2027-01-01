/// Published catalog URLs refreshed by `.github/workflows/vpngate-servers.yml`.
///
/// The app never hits www.vpngate.net on-device. GitHub Actions pulls the
/// public CSV hourly and commits `data/vpngate.json`; clients read that file
/// from raw.githubusercontent / jsDelivr.
///
/// The first URL that returns rows wins, so the branch this build ships from
/// is listed first. The older entries stay as fallbacks for a device that can
/// reach one host but not the other; a frozen roster from an old branch must
/// never come ahead of the current one.
const List<String> vpnGatePublishedLists = <String>[
  // The active production branch: its cron workflows write this file, so it
  // is the freshest published copy. Measured 2027-01-02: answers 200.
  'https://raw.githubusercontent.com/hasanabbassorathiya/BULBVPN/feat/bulbvpn-production-rebuild/data/vpngate.json',
  'https://cdn.jsdelivr.net/gh/hasanabbassorathiya/BULBVPN@feat/bulbvpn-production-rebuild/data/vpngate.json',
  // Fallbacks, in descending freshness. The titan-rebuild pair and both main
  // pair answer 404 (measured 2027-01-02): those branches carry no data/.
  // greatest-vpn still answers but is frozen at an old roster.
  'https://raw.githubusercontent.com/hasanabbassorathiya/BULBVPN/feat/greatest-vpn/data/vpngate.json',
  'https://cdn.jsdelivr.net/gh/hasanabbassorathiya/BULBVPN@feat/greatest-vpn/data/vpngate.json',
];
