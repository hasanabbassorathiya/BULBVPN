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

## 8. Open items

1. Irancell matrix still needed: record network, engine, relay, bytes, result
   for each attempt on mobile data and on Wi-Fi.
2. PING shows `—` for a connected relay until the server list is re-measured.
3. Dropped-tunnel recovery is fixed and verified on the emulator (section 7).
   Still to record: the same check on the physical phone and on a real carrier
   drop.
4. The gauge has been proven with shell traffic, not with a browser or video
   player on a real phone.

## 9. Checks

- `flutter analyze`: 0 errors, 0 warnings (64 info).
- `flutter test`: 281 tests pass.
- `flutter build apk --debug --target-platform android-arm64`: success.
