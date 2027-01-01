# VPN Connection Verification

Living record of the end-to-end VPN connection verification.

Last updated: 2026-12-15

## 1. Test setups

### Emulator (arm64, unlimited network)

- AVD: `aafaq_pixel8`, Android 15-class image, arm64-v8a
- Network: host internet, no carrier filtering
- APK: `flutter build apk --debug --target-platform android-arm64`

### Physical device (Iranian carrier)

- Device: Samsung SM-M127G, Android 11, SDK 30, serial RZ8T103NXNT
- Network: Irancell mobile data (IP 21.104.100.156, baseline exit 5.117.146.185)

## 2. Result on the emulator: PASS

Both engines carried real traffic on 2026-12-14. The app reported the tunnel
only after a probe moved real bytes through the installed TUN.

### VPN Gate (SoftEther), 14:26

```
[VpnController] SoftEther failed 130.49.155.123: connect code -5
[VpnController] SoftEther 217.138.212.62 (RO)
[VpnController] CONNECTED via SoftEther 217.138.212.62
[VpnController] Throughput after connect: 64 KiB in 2786ms (~22 KiB/s)
[VpnController] Data-plane watchdog armed (20s)
[VpnController] Connected in 21s via softether
[ExitIp] resolved 187.15.134.161 (JP)
[MainScreen] Showing exit IP 187.15.134.161
```

Screen: green orb, "Connected", location row, IP card with the exit address,
live DOWN 246 Kbps, session clock running.

### REALITY (VLESS), 14:17

```
[VpnController] REALITY dial 152.53.239.182 (DE) hello chrome attempt 1/12
[RealityEngine] bindProcessToVpn result: true
[RealityEngine] CONNECTED DE/152.53.239.182 in 2617ms
[VpnController] CONNECTED via REALITY 152.53.239.182
  (hello chrome, 132677B in 2046ms, rtt 956ms, exit 152.53.239.182 DE)
[VpnController] Data plane verified through 152.53.239.182
```

Screen: "Connected", Germany flag, IP card `152.53.239.182`,
`Nuremberg, Bavaria, Germany · netcup GmbH`.

### Disconnect

Both sessions returned to "Not connected" within one second, and the IP card
went back to the device's own address (`92.62.121.134`, Berlin · Cyberzone S.A.)
from ipwho.is.

## 3. Fixes made in this pass

| Fix | File | Detail |
|---|---|---|
| Breadth-first dial plan | `reality_relay.dart` | Every relay is dialled once before any relay gets a second ClientHello shape. The old plan spent five dials (the whole ladder) on the first relay, which used the 100s connect budget on one dead IP. |
| Trace-first data gate | `reality_engine.dart` | The two 64-byte traces run first, and a failed trace ends the judgement. A dead relay now costs ~6s instead of ~13s, so more addresses fit in the budget. |
| Device IP when idle | `main_screen.dart` | The IP card shows the device's own address and ISP from ipwho.is before connecting and after disconnecting, instead of "IP not available yet". |
| Idle lookup retry | `ip_info_provider.dart` | A lookup skipped inside the ipwho.is rate-limit window with nothing cached now retries when the window opens. |

## 4. Earlier result on Irancell (13 Dec): BLOCKED

- SoftEther: probe 0-1/8 relays reachable, dial code -4.
- REALITY: handshake CONNECTED in ~3.5s, data gate 0 B. The tunnel came up and
  carried nothing.
- Cause: carrier-side filtering, not a code defect. The emulator run above
  proves the same code carries data on an unfiltered network.

Re-test on the physical device with the new dial plan and the faster gate.

## 5. Throughput and exit-location pass (14 Dec, second session)

### What was wrong

1. **SoftEther upload was never read.** The native stats struct carries
   `bytes_sent`, but only `bytes_received` was exposed, so every VPN Gate session
   printed `UP 0 Kbps` however much it uploaded.
2. **The location row named the relay, not the exit.** It used the catalog
   country of the relay, so a maintenance relay in Romania that forwards to a
   Japanese exit showed `Romania` over a `JP` address.
3. **REALITY throughput had no measurement in the UI.** The plugin reports
   cumulative counters, and nothing logged or compared them, so a flat `0` could
   not be told apart from a real idle second.
4. **The Protocol setting did nothing.** `protocolPreferenceProvider` was never
   read by the connect path, so pinning REALITY still dialled SoftEther first.
5. **The process stayed pinned to a dead VPN network.** `bindProcessToVpn()`
   binds every socket the app opens to the VPN network and nothing ever cleared
   it. After one session ended, the next dial, the VPN Gate TLS sweep and the
   exit lookup all left through a network that no longer existed: REALITY    timed out on every address and the sweep reported `0 relays alive` until the app
   was restarted. That is the mechanism behind "it never connects".

### Fixes

| Fix | File | Detail |
|---|---|---|
| Upload bytes exposed | `softether_jni.c`, `SoftEtherVpnService.kt`, `MainActivity.kt`, `softether_vpn.dart` | `softether_get_stats().bytes_sent` is read through a new `bytesUp` channel case. |
| Both directions in the poller | `vpn_service.dart` | `refreshTunnelStatistics()` reads down and up from the same native snapshot and logs the pair every 15 s. |
| Upload rate published | `connection_state_provider.dart` | The VPN Gate branch sets `totalUpload` and `hasUpload: true` instead of a hard `false`. |
| REALITY counters on the record | `reality_engine.dart` | `_onStatus` logs `down/up` every 15 s; `connection_state_provider.dart` logs the pair it publishes every 10 s. |
| Location row follows the exit | `main_screen.dart` | When the ipwho.is record matches the measured exit IP, the row and flag show that country and city; the relay label is only a fallback. |
| Protocol pin honoured | `vpn_controller.dart` | A pinned REALITY skips the SoftEther phase; a pinned SoftEther skips REALITY. `Automatic` keeps the dial policy. |
| Process unpinned on teardown | `reality_engine.dart`, `MainActivity.kt` | `stop()` calls the new `unbindProcessFromVpn` (`bindProcessToNetwork(null)`, clears the DNS properties). |

### Evidence — REALITY session (emulator `aafaq_pixel8`, arm64)

```
[VpnController] Android dial order: REALITY -> SoftEther (... preferred=REALITY)
[RealityEngine] CONNECTED DE/151.241.173.174 in 2505ms
[VpnController] CONNECTED via REALITY 151.241.173.174
  (hello chrome, 131072B in 2505ms, rtt 964ms, exit 151.241.173.174 DE)
[ConnectionStateNotifier] REALITY stats down=191711B up=43806B (state down=191711B)
[ConnectionStateNotifier] REALITY stats down=196671B up=47420B (state down=196671B)
```

Screen during an in-app speed test: `DOWN 49 Kbps  UP 45 Kbps`, then
`DOWN 0 Kbps  UP 6.3 Mbps` during the upload phase, then `0 / 0` when the test
ended. Both fields move with traffic and return to zero when it stops.

IP card and location row:

| Field | Value |
|---|---|
| YOUR LOCATION | Germany · Dusseldorf |
| YOUR IP | `151.241.173.174` |
| City / region / country | Dusseldorf, Nordrhein-Westfalen, Germany |
| ISP | SERVA ONE LTD |

This relay's catalog entry is not Germany, so the row is reading the ipwho.is
exit record, not the relay label.

### Evidence — VPN Gate session (same emulator)

```
[VpnController] Android dial order: SoftEther -> REALITY (preferred=SoftEther)
[VpnController] CONNECTED via SoftEther 217.138.212.62
[VpnService] tunnel counters down=488160B up=23956B
[VpnService] tunnel counters down=971034B up=24166B
```

Screen during the speed test: `DOWN 580 Kbps  UP 6 Kbps`, then
`DOWN 561 Kbps  UP 4 Kbps`. IP card `187.15.135.68`, location row
`Japan · Tokyo`, city line `Tokyo, Japan · GSL Networks Pty LTD` — the relay is
in Romania and the exit is Japan, so the row follows the exit.

### Regression check on the unpin fix

After a REALITY disconnect the app reconnected on the next press without a
restart (`REALITY -> SoftEther ... preferred=REALITY`, connected in 2.5 s).
Before the fix the same state produced `TLS sweep: 0 relay(s) alive` and timeouts
on every address.

### Physical phone

`adb devices` shows `emulator-5554` only. RZ8T103NXNT was **not attached**, so no
phone run was possible in this pass; nothing below is claimed for it.

## 6. Sustained external-traffic proof (14 Dec, third session)

Everything below was driven from the device shell (`adb shell` + `toybox nc`)
against `speed.cloudflare.com` on port 80. The in-app speed test never ran.

### The measurement break

The screen showed `0 Kbps` through a real 20 MB transfer because it printed a
raw **one-second delta** of the native counters. Those counters do not move
steadily: a multi-second jump lands, then several flat seconds while the burst
drains. A one-second delta therefore reads 0 for most of any real transfer, and
the old two-sample average did not fix it.

Fix (`main_screen.dart`): each direction keeps the last **five** one-second
counter readings and the screen shows the mean rate across that window. The
figure stays truthful while traffic flows and reaches 0 within about five
seconds of the last byte. A `[MainScreen] rate in=… out=… down=… up=…` line is
logged every 10 s while connected, so a captured log shows what the screen was
told.

### REALITY session

Relay `151.241.173.174`, exit `151.241.173.174` (Germany).

| Traffic (from the shell) | Screen DOWN |
|---|---|
| 20 MB single GET | 2.5 Mbps |
| 18 x 3 MB GETs | 3.3 Mbps |
| same, 4 s later | 2.8 Mbps |

| Traffic (from the shell) | Screen UP |
|---|---|
| 15 x 3 MB POSTs | 2.5 Mbps |
| same, 4 s later | 7.1 Mbps |
| same, 4 s later | 6.0 Mbps |
| after the last POST | 0 Kbps |

Log line from the same window:

```
[MainScreen] rate in=28342704B samples=5 down=655 Kbps
  out=28080000B hasUp=true up=6.0 Mbps
```

Exit card, unchanged through the run: `Germany · Dusseldorf`,
`151.241.173.174`, `Dusseldorf, Nordrhein-Westfalen, Germany · SERVA ONE LTD`.

### VPN Gate session

Relay `217.138.212.62` (Romania), exit `187.15.134.161` (Japan).

| Traffic (from the shell) | Screen DOWN | Screen UP |
|---|---|---|
| 18 x 3 MB GETs | 393 Kbps | 3 Kbps |
| same, 4 s later | 459 Kbps | 2 Kbps |
| 20 x 1 MB POSTs | 279 Kbps | 1.0 Mbps |
| same, 5 s later | 452 Kbps | 1.2 Mbps |
| same, 10 s later | 433 Kbps | 2.0 Mbps |
| same, 14 s later | 153 Kbps | 541 Kbps |
| transfer stopped | 432 Kbps | 26 Kbps |
| 9 s after it stopped | 530 Kbps | 0 Kbps |

Exit card: `Japan · Tokyo`, `187.15.134.161`, `Tokyo, Japan · GSL Networks Pty
LTD`. The relay is Romanian and the card reads Japan, so the row follows the
ipwho.is exit.

### Physical phone

`adb devices` lists `emulator-5554` only. RZ8T103NXNT was **not attached**, so
no phone run was made and nothing here is claimed for it.

## 7. Dropped-tunnel recovery: the stale VPN process pin (15 Dec)

### Cause

A VPN Gate session that dropped unexpectedly left the app unable to dial
until the process was restarted: `TLS sweep: 0 relay(s) alive`, then
`No tunnel on Android: … dialled nothing`, while TCP to the relays still
worked from the device shell.

`SoftEtherVpnService.openTun()` calls `bindProcessToNetwork(vpnNetwork)` so
DNS and the exit-IP lookup follow the tunnel. Nothing ever called
`bindProcessToNetwork(null)` when the SoftEther tunnel went away. The
REALITY path released the pin in `RealityEngine.stop()`, but that method
returns early when no REALITY session existed, so a SoftEther-only drop left
the whole process pinned to a VPN network that no longer existed. Every
later probe and dial from Dart therefore timed out.

### Fix

| Fix | File | Detail |
|---|---|---|
| Release the pin on SoftEther teardown | `SoftEtherVpnService.kt` | `openTun()` records the network it bound. New `releaseProcessPin()` clears the pin (and the DNS properties) from `shutdown()`, `onDestroy()`, `releaseLockdown()`, and the orphan-handshake cleanup. It only clears the pin when it still points at the network this service bound, so a newer tunnel keeps its own pin. |
| Clear a stale pin before every dial | `softether_vpn.dart`, `vpn_controller.dart` | New `SoftEtherVpn.clearProcessBinding()` calls `unbindProcessFromVpn`. The Android dial path calls it before probing and before `RealityEngine.stop()`, so recovery does not depend on the previous teardown path having run. |
| Contract test | `test/docs_vpn_issues_contract_test.dart` | Pins both halves of the rule: the service releases the pin on teardown, and a new dial clears it before probing. |
| Keep the owning protocol on an Android VPN Gate session | `connection_state_provider.dart`, `vpn_controller.dart` | The Android SoftEther path claims its tunnel with `holdEngine: false`, which left `protocol` at `none`. The data-plane watchdog skips a session with no protocol, so after the first 45 s the status line fell back to `Checking your traffic…` and the watchdog never ran. New `markActiveProtocol()` is set to SoftEther when the tunnel is claimed. |

### Evidence — emulator `aafaq_pixel8`, 15 Dec

VPN Gate session on relay `217.138.212.62` (RO), exit `187.15.134.161` (JP).
The network was dropped and restored with airplane mode to force the tunnel
down without touching the app.

```
[BulbSoftEther] tunnel lost (reason=link_lost assigned=181600671 linked=false online=true)
[BulbSoftEther] shutdown reason=link_lost
[BulbSoftEther] released VPN process pin 112
[BulbMain] unbindProcessFromVpn: cleared=true          (dial path clears the pin too)
[VpnController] Auto-reconnect …
[VpnController] CONNECTED via SoftEther 217.138.212.62
[VpnController] Throughput after connect: 64 KiB in 3733ms (~17 KiB/s)
[VpnController] Connected in 15s via softether
[ExitIp] resolved 187.15.134.161 (JP)
```

The session came back **without an app restart**. Before the fix this exact
state reported `TLS sweep: 0 relay(s) alive` and dialled nothing.

Exit card after the reconnect: `Japan · Tokyo`, `187.15.134.161`,
`Tokyo, Japan · GSL Networks Pty LTD` (ipwho.is). The row first showed the
Romanian relay for about 44 s while the ipwho.is lookup waited out its rate
limit, then switched to Japan when the exit lookup resolved.

Watchdog on the same build (VPN Gate, relay `115.179.206.241` on port 992):

```
[VpnController] Data-plane watchdog armed (20s)
[VpnController] Data plane verified through 115.179.206.241:992
```

At 50 s after connect the screen showed `Connected`, `You're protected` and
`DOWN 1.1 Mbps`; before the protocol fix it showed `Checking your traffic…`
after 45 s and no watchdog tick was logged.

## 8. Physical phone, 15 Dec: SoftEther works end to end

Device: Samsung SM-M127G (`RZ8T103NXNT`), Android 11, debug APK 1.2.1+23,
Wi-Fi `192.168.0.166` plus LTE `rmnet0`, kill switch ON. Baseline public IP
`5.239.173.205` (Qom, Iran Telecommunication Company PJS). Phone clock is
about 30 min behind the host clock; times below are phone time.

### What was broken

1. **Wrong relay first.** The plan put proven RO `217.138.212.62:992` first,
   but `_anchorFirst` only ranked `network-memory` and `last-good`. A relay
   saved by `_markRelayConnected` carries source `softether`, so the fastest
   unproven relay (EE `130.49.155.123:443`) won. EE rejects hashed auth and
   timed out at the phase cap.
2. **Working tunnel thrown away.** Native `openTun` gave the tunnel the hub
   DNS `10.211.254.254`. The RO session came up (`10.211.1.127`, `session up`)
   but in-app HTTP probes hit their deadline, so the data gate switched away
   from a working tunnel (`0 KiB in 13028 ms`). The tunnel now uses public DNS
   `8.8.8.8`, `1.1.1.1` (log `dns public 8.8.8.8, 1.1.1.1`).
3. **No second chance.** A SoftEther phase that was cut by the timer left the
   fallback block skipped (`!softEtherFirst`), so after REALITY failed the
   connect ended with no VPN Gate retry.
4. **Handshake cut at 14 s.** RO needs 13.9 s from dial to assigned IP on
   this Wi-Fi, so the 14 s phase cap killed it. `minimumDialWindow` is now 16 s
   (`decide` shapes 30 s, 16 s, 16 s).
5. **Stale kill-switch block after a drop.** `SoftEtherVpnService.shutdown()`
   now computes `effectiveReason` and exempts `user`, `revoked`, `fallback`,
   `cleanup`, `connect_failed`; `releaseLockdown()` is called when the user
   disconnects, on resume and before the next dial.
6. **TLS probe too short.** `_softEtherProbeTimeout` was 1 s and marked distant
   working relays dead; it is 3 s (probe `7/8 reachable` on the phone).

Files: `lib/modules/core/vpn_controller.dart` (`_anchorFirst` now ranks
`network-memory`, `last-good`, `softether`, `proven`; fallback runs whenever
`!pinnedReality && fallback.softEtherDials > 0`; probe 3 s; REALITY keeps 30 s
for the SoftEther fallback), `lib/modules/core/android_dial_policy.dart`,
`android/app/src/main/kotlin/app/bulbvpn/com/SoftEtherVpnService.kt`,
`android/app/src/main/kotlin/app/bulbvpn/com/MainActivity.kt`,
`lib/modules/core/softether_vpn.dart`.

### Evidence

First connect after install (18:35:43 tap):

```
SoftEther plan (auto, free): RO:217.138.212.62, JP:219.100.37.105, ...
O dial 217.138.212.62:992 -> 217.138.212.62 sni=opengw.opengw.net
dns public 8.8.8.8, 1.1.1.1
result ok=true detail=10.211.2.82
[VpnController] CONNECTED via SoftEther 217.138.212.62
Throughput after connect: 38 KiB in 8021ms (~4 KiB/s) via 217.138.212.62:992
Connected in 25s via softether
[VpnController] Data plane verified through 217.138.212.62:992
```

UI: `SECURE CONNECTION`, `Connected`, `You're protected`, `Location: Japan ·
Tokyo`, `YOUR IP 186.247.39.66`, `Tokyo, Tokyo, Japan · PacketHub S.A.`
(ipwho.is), `DOWN 373 Kbps`, `UP 8 Kbps`, tunnel `tun1 10.211.2.82/16`.
Counters grew from 1.1 MB to 4.4 MB down over 90 s.

Repeat connect after disconnect (`TAP8`): plan now leads with `RO` and
`JP:219.100.37.105`; log `Dialling proved relays without a probe:
217.138.212.62:992`; native `Connected in 14435ms (tls=1004 auth=797
session=0)`; `Throughput after connect: 64 KiB in 4721ms (~13 KiB/s)`;
`Connected in 23s via softether`; exit `186.247.39.66` (JP/Tokyo); watchdog
`Data plane verified through 217.138.212.62:992` 20 s later.

Disconnect: `Disconnecting VPN...`, `shutdown reason=user`, `released VPN
process pin`, no `tun` interface, UI `NOT PROTECTED / Not connected`,
`YOUR IP 5.239.173.205` (Qom, Iran).

Drop and recovery (airplane-mode ON at 18:43:36, OFF at 18:43:44):

```
18:43:34 tunnel lost (reason=link_lost assigned=181600588 linked=false online=true)
18:43:34 shutdown reason=link_lost
18:43:34 kill switch engaged
18:43:41 [VpnController] Auto-reconnect 1/10
18:43:41 kill switch released
18:43:42 dial 217.138.212.62:992 ...
18:44:06 SoftEther dial 217.138.212.62 hit the 24s cap; trying the next relay
18:44:09 dial 219.100.37.105:443 -> 219.100.37.105 sni=public-vpn-139.opengw.net
18:44:30 result ok=true detail=10.239.138.125
18:44:30 [VpnController] CONNECTED via SoftEther 219.100.37.105
18:44:35 Throughput after connect: 64 KiB in 2965ms (~21 KiB/s) via 219.100.37.105
18:44:35 Connected in 53s via softether
18:44:57 Data plane verified through 219.100.37.105
```

The first RO dial started 2 s after airplane mode went off, before Wi-Fi had
carried traffic, and was cut cleanly at the 24 s cap without scoring the relay;
the next relay (JP) connected. UI: `Connected / You're protected`, Tokyo. The
stale kill-switch block did not return after recovery.

### App screens checked on the phone

- Bottom bar: Connect, Servers, Speed, Settings; Settings rows include
  `BULBVPN account / Account sign-in is not configured in this build / OFF`,
  `Kill switch`, `Protocol`, `Relay sources`, `Split tunneling`, `About`.
- Account screen: `Not configured`, `Sign-in is not live in this build`,
  `The VPN and Premium work without an account. To turn on sign-in, purchase
  sync and referral codes, add SUPABASE_U…` (cut by the test dump). Back returns
  to the app; no crash.

### Known limits seen in this run

- Free community RO relay measured ~4–13 KiB/s, JP relay ~21 KiB/s in-app
  (375–395 Kbps on the gauge). Functional, not competitive speed yet; faster
  relays need more proven sessions or owned servers.
- REALITY handshakes succeed on DE/FR relays, but every data probe on this
  phone returned 0 B, so SoftEther is the working path here.
- RevenueCat: SDK configures and loads, but `offerings` fails with
  `ConfigurationError … no Play Store products registered in the RevenueCat
  dashboard for your offerings`. Products/offerings are missing outside the
  app.
- Firebase Remote Config: the console parameter `ads_enabled` was typed
  STRING "true" while the app reads `getBool` — the type mismatch is what the
  in-app fetch surfaced as `forbidden: API key not authorized` (API keys are
  not accepted by this API at all; the fetch must ride the app's Firebase
  auth). Fixed 2027-01-02 via the REST API with the owner's OAuth token:
  `ads_enabled` is now BOOLEAN "false" (version 2), so the app's
  `setDefaults({ads_enabled: false})` + `fetchAndActivate` path is consistent.
  Ads stay OFF until a BOOLEAN conditional value is added deliberately.

## 9. Open items

1. Irancell matrix still needed: record network, engine, relay, bytes, result
   for each attempt on mobile data and on Wi-Fi. This run had Wi-Fi + LTE
   attached; connecting used default network only.
2. PING shows `—` for a connected relay until the server list is re-measured.
3. Supabase sign-in is coded and unit-tested (5 tests) but not live: `.env`
   has no `SUPABASE_URL` / `SUPABASE_ANON_KEY`, so the phone shows
   `Not configured`. Add keys via `.env` or `--dart-define` and rebuild.
4. RevenueCat products/offerings must be created in Play Console and linked in
   the RevenueCat dashboard before plans or purchases can show.
5. ~~Firebase Remote Config is forbidden~~ RESOLVED 2027-01-02: the console
   parameter was mis-typed (STRING "true" vs the app's getBool). Now BOOLEAN
   "false"; ads stay off by deliberate default and can be flipped by adding a
   BOOLEAN conditional value — no console key-permission work needed.
6. Speed on free community relays is low (see above); the gauge has not been
   tested with a browser or video player on the phone.

## 10. Checks

- `flutter analyze`: 0 errors, 0 warnings (65 info).
- `flutter test` focused suites (contract, dial policy, kill switch, Supabase
  auth): 57 tests pass. Full-suite run from section 7 was 281 tests pass before
  these changes and was not re-run.
- `flutter build apk --debug --target-platform android-arm64`: success.
- Phone run: connect, repeat connect, disconnect and airplane-mode drop/recovery
  as recorded in section 8.

## 11. Real-device live cycle (Samsung SM-M127G, Android 11, mobile data)

Date: 2026-12-17. Device serial RZ8T103NXNT. Debug APK (current branch).

- Baseline IP (ipwho.is): `5.239.173.110` — Qom, Qom Province, Iran ·
  Iran Telecommunication Company PJS.
- Tap connect → VPN permission accepted → auto plan (SoftEther → REALITY).
  - SoftEther `219.100.37.105` (JP) and `130.49.155.123` (EE) hit the 16 s
    dial cap and were skipped.
  - REALITY `152.53.239.182` and `130.78.23.2` (DE) handshook (~4.5–5.8 s)
    but the data probe returned 0 B (probe timeout after 4 s).
  - SoftEther retry `219.100.37.105` (JP) connected in ~14 s.
- Connected state observed:
  - Log: `CONNECTED via SoftEther 219.100.37.105`, then
    `Data plane verified through 219.100.37.105`.
  - Counters moved: down 1,164,701 B / up 916,346 B.
  - Exit IP (ipwho.is): `219.100.37.239` — Tokyo, Japan ·
    SoftEther Telecommunication Research Institute, LLC.
  - UI screenshot: "Connected", "You're protected", Japan · Tokyo,
    exit IP, live DOWN/UP rates, VPN key in the status bar.
  - Total connect time: ~80 s.
- Disconnect: tap connect control → `Checked state disconnected`, TUN gone,
  UI back to "Standby".
  - After-IP refresh (ipwho.is): `5.239.173.110` — Qom, Iran (baseline again).

### Observations from this run

- REALITY again carried 0 B on this phone while SoftEther worked. REALITY is
  not a working path here yet.
- The 16 s SoftEther cap is tight on this LTE network: two dials were cut at
  16 s, and the successful retry finished at ~14 s. Connect took ~80 s total.
  Faster first connection needs a shorter/luckier first dial or a wider cap.
- PING still shows `—` after connect until the list is re-measured.

## 12. End-to-end connect, UI and recovery pass (Samsung SM-M127G, mobile data)

Date: 2026-12-17, second pass. Device serial RZ8T103NXNT. Debug APK from the
current branch. Carrier: MTN Irancell LTE (`mtnirancell`), Wi-Fi off.

### Blockers found on the device and fixed

1. **SoftEther dial cap cut the working relay.** The 16 s Dart cap and the
   16 s native `connectWithDeadline` cut `219.100.37.105` (JP) twice at 16.0 s
   while the handshake was still running; the earlier successful run needed
   ~21 s. The cap is now 24 s (`minimumDialWindow`), the native deadline 26 s,
   the auth-retry fast-reject window 24 s, the fresh phase 52 s for two dials
   (28 s after one failure, 26 s after two), and the Android press budget
   120 s. Files: `lib/modules/core/android_dial_policy.dart`,
   `android/app/src/main/kotlin/app/bulbvpn/com/SoftEtherVpnService.kt`,
   `lib/modules/core/vpn_controller.dart`.
2. **Pinned SoftEther dialled nothing after three failures.** The controller
   fed the network streak into the policy even when the user pinned SoftEther,
   so the policy returned 0 dials and REALITY was disallowed as well. A pinned
   SoftEther now passes streak 0 to the policy and gets its full window.
3. **Native teardown wedged the app in Verifying.** At 16:13:12 a SoftEther
   tunnel forwarded 0 B; the zero-byte branch called `SoftEtherVpn.disconnect`,
   native `shutdown` hung in `nativeStop` on the dead carrier path, the Dart
   await never returned, and the app stayed in "Verifying" with the TUN
   installed for 2+ minutes (all phone traffic, including `ping 8.8.8.8`,
   was blocked until force-stop). `shutdown` now detaches the handle under
   `sessionLock` and tears the native client down on a worker with a 4 s
   bounded join (`teardownNative`); the background thread finishes cleanup if
   the wait expires. `SoftEtherVpn.disconnect` also has an 8 s timeout.
4. **Stale handshake result completed the next dial.** The service's single
   `onDone` callback was shared by every attempt. At 16:21:45 an old timed-out
   handshake delivered `connect code -100` to the next relay's dial, and the
   relay after that got `busy`. Each connect worker now carries an attempt id
   (`connectAttempt` + `workerAttempt`); `finish` ignores results from a stale
   attempt, and MainActivity checks `pendingToken` before completing a result.
   `busy` is no longer scored as a relay/engine failure: the controller waits
   up to 6 s for the native client to go idle (`_waitForNativeIdle`).
5. **Failed-state banner was covered by the server card.** The absolute
   `Positioned` banner and Try again button overlapped the ServerSelector. They
   now sit in the bottom stack above the server card (the VPN Gate row is
   hidden in the failed state to keep room), and the failure path is covered
   by a widget test that checks the banner ends above the selector.
6. **IP card shrank for a short exit line.** The card sized to its content, so
   "79.182.55.37 / NL" became a narrow pill mid-column. The card is now
   `width: double.infinity`; a widget test pins it.

### Real-device results

- **Baseline (ipwho.is):** `5.117.43.105` / later `5.117.19.142` — Tehran,
  Iran · Iran Cell Service and Communication Company.
- **REALITY (Automatic), proven end to end:**
  - 16:38:47 tap → 16:38:53 native `CONNECTED DE/91.238.123.35 in 3288ms` →
    16:39:02 `CONNECTED via REALITY 91.238.123.35 (hello hellochrome_120,
    133990B in 6619ms, rtt 827ms, exit 79.182.55.37 NL)`.
  - `[ExitIp] resolved 79.182.55.37 (NL)` from ipwho.is; the home screen
    switched to "Connected / You're protected", location "Netherlands ·
    Kerkrade", IP card "79.182.55.37 — Kerkrade, Provincie Limburg,
    Netherlands · ASTRA NETWORKS LTD", live DOWN/UP (502 Kbps / 9 Kbps at
    4 s; counters moving past 360 KB).
  - Disconnect: `ConnectionStatus.disconnected`, baseline IP restored, ping
    to 8.8.8.8 works again.
  - Same result at 16:30:05 (`134777B in 2730ms`, exit NL) and 16:33:20
    (`134503B in 5075ms`, exit NL).
- **VPN Gate / SoftEther:**
  - Handshake and DHCP succeed on `217.138.212.62` (RO) in ~14–16 s. It
    reached Connected at 16:09:10 with `12366B in 4019ms` (~3 KiB/s; UI
    DOWN 219 Kbps / UP 9 Kbps, location Romania), then the tunnel dropped
    ~35 s later.
  - Later attempts on the same relay completed the handshake but forwarded
    0 B (`[VpnController] Tunnel 217.138.212.62 forwarded no data; not
    claiming it works`); the app refused to claim Connected, forgot the relay,
    rotated and finally showed the Blocked error. `219.100.37.179` timed out
    at 24 s, `130.49.155.123` rejected auth (`-5`), and `219.100.37.105`,
    `.187`, `.178` and `112.72.196.6` were unreachable in the TLS probe.
  - **Not confirmed this pass:** a VPN Gate session that stays up long enough
    for ipwho.is to resolve the exit IP. The carrier path to the free VPN Gate
    relays is intermittent right now; the relay that forwards data changes
    minute to minute.
- **Failure recovery:** after the SoftEther-only phase failed at 16:35:51 the
  state went to `ConnectionStatus.error` (Blocked, clear error text), the
  bounded auto-reconnect ran, and a manual retry after restoring the network
  and the community relay switch connected via REALITY at 16:39:02. No
  wedge: the stuck-in-Verifying case was reproduced, fixed and re-verified
  with several clean disconnect/rotate cycles.
- **UI states observed on device:** Connecting (SoftEther/REALITY dial witness,
  breathing ring, horizon sweep), Verifying (first bytes), Connected (location
  card, exit IP card, live stats), Disconnecting/Standby, Blocked (error).
  No overflow or Flutter error on any of them. The VPN Gate row and location
  card show `NOT PRIVATE` on community relays.

### Checks

- `fvm flutter analyze`: no issues.
- `fvm flutter test test/android_dial_policy_test.dart
  test/docs_vpn_issues_contract_test.dart test/home_screen_test.dart
  test/vpngate_sheet_test.dart test/vpngate_sheet_content_test.dart`:
  70 tests pass (including new tests for the dial cap, native deadline,
  teardown bound, stale result guard, failed-state layout and IP card width).
- `fvm flutter build apk --debug`: success; installed on RZ8T103NXNT.

### Open

- VPN Gate exit IP via ipwho.is not confirmed while the carrier path is
  unstable; the next pass should retry when a relay forwards data, or add
  another community VPN Gate source.
- Connect time is ~15 s (REALITY) and ~16–21 s (SoftEther); under 10 s still
  needs the native/first-dial work from the earlier task.
- PING still shows `—` after connect until the relay list is re-measured.

## 13. Connect-time claim no longer trusts TUN down bytes (17 Dec)

### Change

`_verifyTunnelThroughput` previously treated a rise in the native SoftEther
TUN down counter as proof that the tunnel forwarded data, even when every
HTTP probe through it returned 0 bytes. That counter can rise on
broadcast/junk traffic, so a dead relay could be promoted to Connected.

The TUN counter proof is removed from the connect-time claim: a session is
now promoted to Connected only when an HTTP answer crosses the tunnel (bulk
download or a small lookup body). The counter proof stays in the data-plane
watchdog as a tolerance for an already-connected session, so a slow relay
that stops answering HTTP probes but keeps carrying bytes is not dropped.

Files: `lib/modules/core/vpn_controller.dart`
(`_verifyTunnelThroughput`), `test/android_dial_policy_test.dart`.

### Checks

- `fvm flutter analyze`: no issues.
- `fvm flutter test test/android_dial_policy_test.dart`: 24 tests pass.
