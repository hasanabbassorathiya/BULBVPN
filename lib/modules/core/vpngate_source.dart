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
  'https://raw.githubusercontent.com/hasanabbassorathiya/BULBVPN/feat/titan-rebuild/data/vpngate.json',
  'https://cdn.jsdelivr.net/gh/hasanabbassorathiya/BULBVPN@feat/titan-rebuild/data/vpngate.json',
  // The default branch is the only one GitHub runs the hourly cron on, so its
  // file is the freshest there once the workflow is merged. Measured
  // 2026-11-06 both of these answer 404, because `origin/main` is at a
  // 2026-07-18 tip that carries neither `.github/workflows/` nor `data/`.
  'https://cdn.jsdelivr.net/gh/hasanabbassorathiya/BULBVPN@main/data/vpngate.json',
  'https://raw.githubusercontent.com/hasanabbassorathiya/BULBVPN/main/data/vpngate.json',
  'https://raw.githubusercontent.com/hasanabbassorathiya/BULBVPN/feat/greatest-vpn/data/vpngate.json',
  'https://cdn.jsdelivr.net/gh/hasanabbassorathiya/BULBVPN@feat/greatest-vpn/data/vpngate.json',
];
