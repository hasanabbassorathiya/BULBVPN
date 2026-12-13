# BULBVPN — VPN issues log

Every connection problem hit while shipping SoftEther / OpenVPN over
VPN Gate and the later Android REALITY/XHTTP path. Grouped by network, then by
platform. Historical sections retain their original dates and evidence scope.
The current Android physical-device investigation is recorded in
**Physical Iranian-network reliability investigation, 24 Nov 2026** below.

**Current host checkpoint, 30 Nov 2026:** implementation branch
`feat/principal-vpn-architecture` at `4abac78` with uncommitted remediation. Fresh
verification passed 398 complete Dart tests in 23 seconds, including 51/51 tests
across the controller disconnect-order/lifecycle and RelayMemory regression files
and the focused documentation/source-contract suite. Fresh scoped analysis of
seven changed Dart files reports
`No issues found!`. The preceding checkpoint passed 108 Android plugin unit
tests (67 `flutter_vless_android` + 41 `openvpn_dart`), 8 Android SoftEther teardown
coordinator tests with the native target built, and 40 standalone `openvpn_dart`
Dart tests under the package's declared Flutter 3.44.7 SDK. Those host results
remain valid for unchanged plugin/native code but were not rerun after the latest
Dart changes. The source-built native suite previously passed 115 skeleton tests
(91 focused generation tests); native source was unchanged in this checkpoint, so
that is not claimed as a fresh rerun. Whole-repository analysis previously
reported 51 diagnostics (6 warnings + 45 deprecation infos), zero errors. The
current OpenVPN coordinate is gen5; its AAR is 34,778,105 bytes, SHA-256
`0f55fb1efe3fbf24082d90e883c7f4db1ea06c0317aec19c65aacac2cc40866b`.

**Current artifact status, 30 Nov 2026: HOST VERIFIED; PHYSICAL NOT RUN.** A
fresh signed pair was built after the RelayMemory lost-update and stale cleanup
removal fixes:

- Current APK: `/Users/macbookm1pro/BULBVPN-worktrees/release-artifacts/softether-20261130-residual-preferences/app-release.apk`,
  125,811,703 bytes, SHA-256
  `6d0e4cc3aec532ed6f7065ccb26b0d4cbbd310b8928bad8af1a2282a2186847c`.
- Current AAB: `/Users/macbookm1pro/BULBVPN-worktrees/release-artifacts/softether-20261130-residual-preferences/app-release.aab`,
  95,527,016 bytes, SHA-256
  `920cc82d01763a420dddb7b0e4e3ab923481c89cb0d3ea99c93b11402ce33f45`.

Both are `app.bulbvpn.com` `1.2.0+22`, arm64-v8a, min/target/compile SDK 24/36/36,
release certificate SHA-256
`06318180da27dae17c06012f8c610a9a18c7f6571989824c7dfb9ba9298976f4`. All ZIP
CRCs pass. The APK has 12/12 stored native entries with true 16 KiB-aligned data
offsets and `extractNativeLibs=false`. APK/AAB native payloads match 12/12; the
six packaged OpenVPN/OpenSSL arm64 libraries match the gen5 AAR 6/6. APK v2
signing and strict AAB JAR verification with only the exported public release
certificate trusted pass. BundleTool 1.18.3 generated a universal APK that also
passes signature, native storage/alignment, and 12/12 payload-equality checks.
The source manifest covers 662 Android build-input files
and hashes to
`0cb3e9398fcfa3b7a7cbdc18d1241fa46b6d64a107700b60d3e33a103523d8fa`.

The current artifacts are archived under
`/Users/macbookm1pro/BULBVPN-worktrees/release-artifacts/softether-20261130-residual-preferences/`.
The lifecycle-races pair is now STALE: APK SHA-256
`43edeb009f3ebb39eee17e63a9ae6ff319445b58251d3298431e5f429cb4d345`, AAB SHA-256
`67cbc7e1d8c3a788a721aa783f29b51707ab20845eef421b347a75904f431dd6`.
The earlier `softether-20261130/` pair also remains STALE. None may be installed
or uploaded as the current candidate. The fresh
`adb devices -l` check returned an empty device list. No current artifact has
been installed or physically accepted on SORATHIYAS or Irancell. Host tests are
not physical-network acceptance; Phase 1 and the overall goal remain OPEN.

**Correction, 12 Dec 2026:** Android dials SoftEther and REALITY/XHTTP again.
The REALITY-only period (7 Nov – 12 Dec) is why Play users on censored
carriers saw every press fail: the VPN Gate relays the app ships were never
dialled on a phone. Android now uses both engines, one at a time. See
"Android engine order and fallback (12 Dec 2026)" below. Rows in this file
that say "Android dials REALITY only" describe that historical period.

The step-by-step Android IR method lives in
[`instruction.md`](instruction.md). This file is the issue catalog.

---

## Working path (what finally stuck)

| Layer | Choice |
|---|---|
| Android dial | **SoftEther (VPN Gate) then REALITY/XHTTP**, one engine at a time, each adopted only after a real transfer through the TUN. 100 s budget. SoftEther leads by default; its phase shrinks with each failure this network records (30 s → 16 s → 14 s, never below one handshake) and after three failures REALITY leads instead. No OpenVPN |
| Apple first dial | SoftEther TLS on TCP 443 (hub `VPNGATE`, user/pass `vpn`/`vpn`) |
| Apple fallback | OpenVPN TCP 443 last, 0–1 servers |
| Preferred SoftEther hosts | `219.100.37.105` / `public-vpn-139.opengw.net`, `.179` / `187` (`.192` is not in the catalog and was dropped). Apple only |
| Apple profile marker | `# bulb-host` / `# bulb-sni` — extension never starts OpenVPNAdapter for that profile |
| SoftEther dial budget | Full 28s (not an 8s cap) on Apple; on Android the policy caps one dial at 24 s on a fresh network (30 s phase, shorter after failures, never under 14 s) and cancels the native handshake at the cap |

---

## Android engine order and fallback (12 Dec 2026)

Android has two engines again: **VPN Gate (SoftEther)** and **REALITY/XHTTP**.
Only one runs at a time because each installs a device-wide TUN and the second
would revoke the first.

Order and timing come from `lib/modules/core/android_dial_policy.dart` and the
per-network failure streak in `RelayMemory.engineFailureStreak`:

| SoftEther failure streak on this network | SoftEther phase | Dials | Who leads |
|---|---|---|---|
| 0 (fresh) | 30 s | 2 | SoftEther |
| 1 | 16 s | 1 | SoftEther |
| 2 | 14 s | 1 | SoftEther |
| 3 or more, REALITY not failing | 14 s (only as fallback) | 1 | REALITY |
| 3 or more, REALITY also failing | 14 s | 1 | SoftEther |

The phase never goes below `minimumDialWindow` (14 s). A handshake needs about
12 s before the native session has an address
(`softether_get_assigned_ip` polls up to ~12 s), so a shorter cap can only cut
a dial that was still working. When the time left after the REALITY reserve is
under 14 s, the phase is skipped instead of cut.

The phase is also capped at `remaining budget − 22 s` (one REALITY handshake
plus its data gate), so the fallback always has room inside the 100 s press.
The cap is enforced inside a dial, not only between dials: a handshake that
outlives it is abandoned and `SoftEtherVpn.disconnect` stops the native work
before REALITY installs its TUN.

A dial that this app's own timer cut is not scored. It is reported as
`phase cap`, the relay is not penalised, and the phase does not add to the
engine's failure streak — the engine was still working when the cap ended it.

Guarantees kept:

* an imported REALITY profile is never dialled as SoftEther (REALITY leads);
* a working session clears that engine's failure streak, so the engine that
  just worked leads the next press on this network;
* the fixed 38 s serial phase is gone, and both phases share the same 100 s
  budget.

The timing behaviour is pinned by `test/android_dial_policy_test.dart`
(simulated blocked-network sequence: 30 s, 16 s, 14 s, 0 s, 0 s).

**Not proven here:** any tunnel on a real phone or carrier. No Android device
or emulator was attached when this was written; the release APK is signed and
contains `libsoftether_jni.so`, but physical acceptance is still open.

---

## By network

### Iran — mobile data (Irancell, Hamrah Aval)

| Issue | Symptom | Root cause | Fix / status |
|---|---|---|---|
| Handshake killed on network flicker | App dies or fails the moment TUN comes up | Android reports a new `cellular`+`vpn` network; old code called disconnect while `nativeConnect` was still inside SoftEther → `SIGSEGV` in `libsoftether_jni.so` | Do not tear down `nativeConnect` from another thread; `nativeRequestStop` only while in flight. **Fixed.** |
| Green Connected, dead tunnel | UI Connected, `nread_max=0B`, `nc 1.1.1.1 443` times out | SoftEther data loop kept the pre-DHCP TUN fd after `establish()` created `tun1` | Set the routed fd *before* `softether_connect` returns; do not rely on `softether_replace_tun_fd` alone. **Fixed.** |
| Session socket into own tunnel | Second SoftEther dial after default route returns `-4`, no second “TLS connected” | `VpnService.protect()` alone was not enough on Android 11; TLS went into TUN | Exclude the VPN app from the routed interface so the process stays on `rmnet0`. **Fixed.** |
| OpenVPN UDP stall | Connect hangs or never AUTH | Carrier / middlebox drops or stalls UDP OpenVPN | SoftEther TLS/TCP 443 first; OpenVPN TCP 443 only as fallback. **Mitigated.** |
| Carrier DNS black-hole | `*.opengw.net` never resolves | Carrier DNS | Resolve / probe by IP; keep SNI as the host name for TLS. **Mitigated.** |
| BEFORE IP geolocated as Baku | UI / IP DB shows Azerbaijan while radio is Irancell | Irancell CGNAT (`26.54.x` etc.) mis-geolocated | Trust radio (`rmnet0`, `mtnirancell`), not the city name. **Documented, not a bug.** |
| SoftEther AUTH then routed retry fails | Auth to e.g. `150.40.105.5`, DHCP `10.211.1.x`, then `-4`/`-5`/`-12`/`-100` on other relays | Routed retry / dead relays | Fall through SoftEther pool then OpenVPN. On one Irancell pass OpenVPN `27.92.236.186:1654` carried traffic (HTTP to `1.1.1.1` ray `…NRT`). **Working with fallback.** |

Confirmed IR mobile success class: Connected, real download (~6 KB/s+), exit shown as Japan (e.g. `27.92.236.186`).

### Iran — Wi‑Fi

| Issue | Symptom | Root cause | Fix / status |
|---|---|---|---|
| Wi‑Fi “works”, mobile does not | Same build connects on Wi‑Fi, fails on LTE | Network-change callback fires later on Wi‑Fi, so SoftEther often finished before disconnect; mobile flicker is immediate | Same Android SoftEther lifecycle fixes as above. **Fixed.** |
| OpenVPN VERIFY OK, no CONNECTED | TCP connects, cert OK, then 22s timeout | Live TCP listeners that never PUSH; VPN Gate churn | Prefer SoftEther; rank OpenVPN toward last-good / `219.100.37.0/24`. **Mitigated.** |
| Manual L2TP/IPsec from VPN Gate worked on iOS | User copied L2TP IP + `vpn`/`vpn` + secret; SoftEther OpenVPN apps failed | System L2TP path ≠ OpenVPN 3 / SoftEther client path | App does not implement L2TP; SoftEther TCP 443 in the packet tunnel is the in-app equivalent for IR. **By design.** |

### Global / non-IR (and mixed test networks)

| Issue | Symptom | Root cause | Fix / status |
|---|---|---|---|
| Dead OpenVPN listeners | `VERIFY OK` then timeout on many hosts | VPN Gate relays accept TCP and stall after cert | SoftEther first; OpenVPN backup with short rotation. **Mitigated.** |
| Proven host disappears | Last CONNECTED IP (e.g. `219.100.37.196`) not in next list | Relays rotate / go quiet | Keep preferred SoftEther set; last-good pin for OpenVPN ranking. **Mitigated.** |
| Random high ports | Dials to 1220 / 1467 / 1527 hang | Non-443 OpenVPN often dead from IR and elsewhere | OpenVPN limited to TCP 443. **Fixed.** |
| Exit country/flag mismatch | Mac UI showed Korean flag labeled Japan | UI inferred the country from the picker / fastest server instead of the session that actually came up | `RelayTarget` + `connectedRelayProvider`; UI reads only the native relay and says “Connected relay” when metadata is missing. **Fixed.** |
| Other-country pick hangs on Connecting | SoftEther plan RU-only → probe 0/5 → skip SoftEther → OpenVPN retries the same dead hosts until the 55s budget | Strict SoftEther refused to leave the picked country; OpenVPN still dialled “unprobed” dead listeners | SoftEther plan appends proven / measured escape relays after the country list; OpenVPN fail-fast when strict probe finds 0 reachable; Android SoftEther now TCP-probes first. **Fixed in controller.** |
| Competing system VPN | SoftEther TCP probes all fail while another VPN owns the default route | e.g. OstrichVPN Connected on Mac while BULBVPN dials | Disconnect other VPNs before testing BULBVPN. **Documented.** |
| BEFORE vs AFTER confusion | Users think BEFORE is “wrong country” | CGNAT / upstream transit | Show AFTER as the checkable exit; document BEFORE as unreliable. **Documented.** |

---

## By platform

### Android

| Issue | Symptom | Root cause | Fix / status |
|---|---|---|---|
| SoftEther cancelled at ~8s | `connect code -12` `SOFTETHER_ERR_CANCELLED` ~8074ms, then crash | Budget capped at 8s; DHCP needs ~9s on these relays | `connectWithDeadline` uses full `budgetMs` (28s). **Fixed.** |
| fdsan double-close in `closeTun` | Process abort after cancel | Closing the same TUN fd twice | Probe with `ParcelFileDescriptor.fromFd` (dup) before `adoptFd` close. **Fixed.** |
| OpenVPN AUTH stall (2.6) | Sits in AUTH forever | ics-openvpn 2.6 ignores plain `cipher AES-128-CBC` without compat lines | `compat-mode 2.4.0`, `data-ciphers AES-128-CBC`, `provider legacy default`, inline `<auth-user-pass>`. **Fixed.** |
| OpenVPN watchdog too short | Live handshake cut at 10s | Watchdog < real AUTH time | Watchdog 18s. **Fixed.** |
| Native libs not extracted | SoftEther / OpenVPN native bits missing | Android  packing | `useLegacyPackaging = true`, `extractNativeLibs=true`. **Fixed.** |
| SoftEther before OpenVPN missing | Fresh install: Android failed while Mac SoftEther worked | Dial order OpenVPN-first | SoftEther first on Android too. **Fixed** (confirmed 06:53). |
| Network callback during connect | SIGSEGV / instant fail on LTE | See IR mobile | Hold / ignore tunnel-up as “drop” during handshake. **Fixed.** |
| Wrong TUN after DHCP | Connected UI, no traffic | See IR mobile | Unrouted learn → routed session with app exclusion. **Fixed.** |

### iPhone (iOS)

| Issue | Symptom | Root cause | Fix / status |
|---|---|---|---|
| OpenVPN VERIFY OK → timeout | No `SSL Handshake` / PUSH / CONNECTED | Dead or non-PUSH OpenVPN listeners; TLS 1.0 pin required when OpenVPN *does* work | SoftEther first via marker profile; OpenVPN keeps TLS 1.0 min=max + AES-CBC + no client cert. **Fixed path: SoftEther.** |
| OpenVPN needs TLS 1.0 | Without pin, modern TLS fails VPN Gate SoftEther OpenVPN | Server offers TLS 1.0 / CBC suites | Patch OpenVPNAdapter (`forceCiphersuitesAESCBC`, TLS 1.0). **Fixed for OpenVPN path.** |
| `sslDebug=3` jetsams sibling iPad | Cannot leave debug at 3 for shared builds | Memory / log volume on iOS 16 extension | Keep `sslDebug=1` in shipping providers. **Fixed.** |
| SoftEther in extension | Need IR-reliable path without L2TP | OpenVPNAdapter alone insufficient | `libsoftether` + socketpair fd adapter + `createTCPConnection` + bind last live `en*`/`pdp_ip*`; `# bulb-host` / `# bulb-sni`. **Fixed.** |
| Tunnel socket into VPN | SoftEther TLS loops into utun | Must not use sandbox utun for control plane the same way | TCP via `NEProvider.createTCPConnection`; bind physical iface; `softether_set_default_route(false)`. **Fixed.** |
| Extension timeout | SoftEther hangs forever | No assigned IP | Poll `softether_get_assigned_ip` up to ~12s; extension ~45s; Apple watchdog ~50s; plain-password retry if connect ≠ 0. **Fixed.** |
| Dial order OpenVPN-first | Fresh install: iPhone failed, Mac SoftEther succeeded | Controller order | SoftEther before OpenVPN. **Fixed** (confirmed). |
| Wireless screenshot / capture | Cannot grab Connected UI over CoreDevice-only | No USB; `idevicescreenshot` / Screen Recording limits; `screenshotOff` blanks caps | Capture needs USB or temporary `screenshotOn`; shipping stays secure. **Open for automation.** |

### iPad (iOS 16.7.x)

| Issue | Symptom | Root cause | Fix / status |
|---|---|---|---|
| Same OpenVPN stall as iPhone | VERIFY OK, timeout | Same as iPhone | SoftEther first. **Fixed.** |
| `sslDebug=3` jetsam | Extension killed under memory pressure | Do not ship level 3 | `sslDebug=1`. **Fixed.** |
| `virtualInterface` unavailable | SoftEther TCP path APIs differ | iOS 18+ API not on iOS 16 | Use socketpair + `createTCPConnection`, not virtualInterface. **Fixed.** |
| Empty appex version | installd rejects extension | `MissingBundleVersion` | Appex `CFBundleVersion` non-empty and matching app. **Fixed.** |
| `devicectl` invisible | Cannot use modern devicectl install | Older iPad / pairing | Use `flutter` / `ios-deploy`. **Documented.** |
| SoftEther-first missing | Fresh install failed with Mac succeeding | Dial order | SoftEther first. **Fixed** (confirmed). |

### macOS

| Issue | Symptom | Root cause | Fix / status |
|---|---|---|---|
| OpenVPN VERIFY OK → DISCONNECTED | Same stall as Apple mobile | Dead OpenVPN listeners | SoftEther first (already preferred on Mac earlier). **Working.** |
| utun SoftEther fails in NE sandbox | Native SoftEther cannot drive sandbox utun like Android TUN | Platform limit | Platform-rewritten iOS SoftEther archive + fd adapter (socketpairs), same as iOS. **Fixed.** |
| Wrong OpenSSL link | Duplicate crypto / link errors | SoftEther static lib already embeds OpenSSL | Do not also link separate libssl/libcrypto. **Fixed.** |
| x86_64 slice | Build noise / wrong arch on Apple Silicon | Config | `EXCLUDED_ARCHS = x86_64` on macOS 26 configs. **Fixed.** |
| Codesign / entitlements | Install / extension fails | Unexpanded `$(AppIdentifierPrefix)`, `--deep` | Extract entitlements before modify; no `--deep`. **Fixed.** |
| UI cropped / narrow | Window ~800×632 cuts brand/status | Layout max width / window size | Responsive Mac UI still pending product work. **Open (UI).** |
| Flag wrong for Japan | Korean flag, Japan label | UI geolocation mapping | **Open.** |

### Windows

| Issue | Symptom | Root cause | Fix / status |
|---|---|---|---|
| No attached host | Cannot verify or upload | No Windows machine in the lab | OpenVPN 2.6 path with same compat lines as Android is implemented; SoftEther Zig libs exist but untested here. **Untested.** |
| OpenVPN 2.6 AUTH | Same as Android without compat | Missing `compat-mode` / `data-ciphers` / legacy provider | `configForCurrentEngine` injects 2.6 lines. **Believed fixed, not device-verified.** |

---

## Cross-cutting protocol issues

| Issue | Detail | Status |
|---|---|---|
| Two engines, one profile | Android/Windows OpenVPN 2.6 needs compat lines; Apple OpenVPN 3 rejects them — must strip on Apple | **Fixed** (`configForCurrentEngine` / strip) |
| SoftEther ≠ OpenVPN “fix” | VPN Gate is SoftEther; OpenVPNAdapter and SoftEtherZig are different clients | SoftEther client is the reliable IR path |
| TLS 1.0 only for Apple OpenVPN | `TLSv1.0/TLS-DHE-RSA-WITH-AES-256-CBC-SHA` when OpenVPN works | SoftEther path uses TLS 1.2 (e.g. AES-256-CBC) on Android confirmation |
| Dial order | OpenVPN-first: only Mac SoftEther path survived fresh install | SoftEther-first on all attached platforms **Fixed** |
| Watchdogs | Apple ~50s / extension ~45s; Android SoftEther 28s; Android OpenVPN 18s | Tuned; do not reintroduce 8s SoftEther cancel |
| Screen security vs QA | `screenshotOff` while Connected blanks captures (FLAG_SECURE / black iOS) | Temporary `screenshotOn` for marketing shots only; shipping stays off |

---

## Error codes / log lines (quick index)

| Signal | Meaning |
|---|---|
| SoftEther `-4` | Connect / routed failure (often socket into tunnel or dead peer) |
| SoftEther `-5`, `-100` | Relay pool failures (treat as miss, rotate) |
| SoftEther `-12` `SOFTETHER_ERR_CANCELLED` | Budget cancelled too early (was 8s bug) |
| OpenVPN `VERIFY OK` then silence | Listener accepted TCP/cert, never finished PUSH |
| `startTunnel timed out waiting for CONNECTED` | Apple OpenVPN path miss (~22s historically) |
| `nread_max=0B` | SoftEther reading wrong / dead TUN |
| `SIGSEGV` in `libsoftether_jni.so` | Disconnect during `nativeConnect` |
| fdsan abort in `closeTun` | Double-close TUN fd |
| jetsam of PacketTunnel / VPNExtension | Often `sslDebug=3` on iOS 16 |

Useful tags: `BulbSoftEther`, `libsoftether`, `flutter`. Apple: app `tmp/bulb.log`, group `Library/Caches/bulb-tunnel.log`.

---

## Truthful state and long-session hardening (20 Oct 2026)

| Problem | Root cause | Durable fix |
|---|---|---|
| Stale “Connected” after a drop | UI trusted the engine flag and a persisted session independently | Native liveness is authoritative; engine reconciliation drops the relay on 2–3 misses; resume clears a dead persisted session |
| Picker country ≠ exit country | Connect path and UI each chose a relay | One `RelayTarget`; `connectedRelayProvider` is written only by the dial that succeeded; UI shows that relay |
| Other-country pick hung on Connecting | Strict SoftEther was country-only; when TCP probe found 0 reachable, OpenVPN dialled the same dead hosts until the budget expired | SoftEther plan keeps the pick first, then appends proven / measured SoftEther as escape; OpenVPN fail-fast when strict probe finds 0 reachable; Android SoftEther TCP-probes first. Verified 20 Oct on OnePlus (US pick → CONNECTED SoftEther `219.100.37.105` JP) |
| Endless reconnect loop | No budget, no manual-disconnect memory | 3 attempts at 2s / 8s / 20s; reset on success or manual connect; skipped after manual stop and after OS `revoked`; offline postponement refunds the attempt |
| Relay switch during a dial lost | `_connect` returned early while busy | Manual switch is queued (`_connectQueued`) and runs after the in-flight attempt unwinds |
| Android use-after-free on stop | `nativeConnect`/TUN teardown raced the service thread | All handle/fd access under `sessionLock`; `@Volatile` `client`/`tunFd`; deferred destroy while connecting |
| Same tunnel reported as a new relay | Service only checked `running` | Same `activeHost` returns “already running”; a different host returns `relay_changed` so Dart tears down and re-dials |
| Dial kept running after app gave up | MainActivity 45s timeout returned but did not stop native | Timeout now calls `requestStop("timeout")`; the late handshake cannot install a tunnel Dart counts as failed |
| Apple retry leaked socketpairs | A failed `connect` left the app-side ends open before the plain retry | Failed attempts close both tunnel socketpairs; a partial socketpair failure closes the half it opened |
| Android service destroyed a newer instance | `onDestroy` unconditionally nulled the static `instance` | Identity-checked teardown; the old instance can no longer clobber the new one |
| Android reported the carrier IP as the exit | The app is excluded from its own TUN for reliability, so an in-app exit-IP lookup leaves directly | Android no longer presents the carrier address as the exit; it shows the connected relay and “not measured on this device” |
| A late handshake could resurrect a manual disconnect | `_connect` did not re-check the user’s intent after a long await | Success is rejected and the native session torn down when `_manualDisconnect` or a queued relay is set; OpenVPN/Apple paths do the same |
| Timed-out handshake leaked its native client | `shutdown` deferred destroy while `connectInFlight`, but nothing destroyed it afterwards | `shutdown` schedules `releaseAfterHandshake`; the client and fds are destroyed once `nativeConnect` unwinds |
| `flutter run` could not find the APK | `android/build.gradle.kts` omitted Flutter’s build-directory redirect | Restored `rootProject.layout.buildDirectory = ../../build` and subproject dirs |
| iOS Debug could not find SoftEther headers/lib | `VPNExtension` Debug config lacked the bridging header, header/library paths and `-lsoftether` (only Release/Profile had them) | Added the same settings to Debug |

---

## Verification pass (2 Nov 2026)

Every row above was re-checked against the current source. No phone was
attached (`adb devices` empty, `flutter devices` finds only the Mac and
Chrome, the iPhone needs Developer Mode over wireless and errors with code
-27), so this pass proves *the fix is still in the tree* — it does not
re-prove any tunnel behaviour on a radio.

### Machine-checked, and green

`test/docs_vpn_issues_contract_test.dart` is new: 27 assertions over the
rules this catalog says must not come back, because prose enforced them.
It pins the Android 28s SoftEther budget against the old 8s `-12` cancel,
the 18s per-attempt watchdog, SoftEther dialling before the OpenVPN stage,
the 2.6 `compat-mode` / `data-ciphers` / `provider legacy` lines *and*
their Apple strip, `# bulb-host` / `# bulb-sni` on both sides of the
bridge, `sslDebugLevel = 1` with `= 3` forbidden, `extractNativeLibs` and
`useLegacyPackaging`, the identity-checked `onDestroy`,
`requestStop("timeout")`, `sessionLock` + `@Volatile` +
`releaseAfterHandshake`, the socketpair close on a failed Apple attempt,
TCP-443 pinning, strict-selection fail-fast, the `escape` source, the
2-miss watchdog, the carrier address never being labelled the exit, a
network change while Connected forcing a clean three-engine redial, the
data-plane proof being cleared in `_disarmWatchdog`, and the 2-per-`/24`
relay spread.

Alongside it: `flutter analyze` clean but for one pre-existing
`unawaited_return_in_try_block` warning in the speed-test upload service;
`flutter test` **165 passed**; `:app:compileReleaseKotlin` and
`:app:compileDebugKotlin` **BUILD SUCCESSFUL** (the previous pass had to
record these edits as uncompiled — that caveat is retired). The Apple
tunnel sources pass `swiftc -parse`, which is syntax only: nothing was
linked or run.

### Measured, not asserted

The bundled REALITY relays were probed end-to-end through Xray at
`2026-11-01T11:39Z`: **8 of 9 healthy**, with `community-ee-5` failing on a
TLS reset — a relay that has left the internet, correctly excluded by the
health file rather than trusted. This is the only real data-plane evidence
in the pass. Note that `relay-health.yml` and `ci.yml` exist only on
`feat/greatest-vpn`; `main` carries just `build.yml`, so the three-hourly
probe cannot fire on the default branch until this work merges.

### What this pass could not verify

Every row whose proof is a radio, a TUN, or a second VPN: the IR-mobile
SIGSEGV class, the wrong-TUN-after-DHCP class, `nread_max=0B`, carrier DNS
black-holes, the Baku mis-geolocation, OpenVPN `VERIFY OK`-then-silence,
the competing-system-VPN case, all iPhone / iPad / macOS / Windows Connect
claims, and the six items under "What is still open". Source presence is
not a tunnel. **0 of 6 open items closed.**

### New defects this pass found

1. **`.env` is committed while also listed in `.gitignore`.**
   `git ls-files .env` returns it (last touched by `c772012`), so the
   ignore rule has no effect and the next secret added to that file will
   be committed believing it is protected. The current contents are not a
   leak — Firebase API keys and app IDs, RevenueCat *public* SDK keys, and
   a public `t.me` handle, all client-side by design, with no keystore
   password or bot token present.
2. **The relay catalog is fetched and trusted unsigned.**
   `docs/research-vpn-architecture.md:349` requires "never trust an
   unsigned server list" with Ed25519 verification and expiry rejection;
   the only match for `signature` anywhere in `lib/modules/core/` is an
   unrelated prose comment in `reality_engine.dart:213`. A CDN or upstream
   compromise can still redirect the tunnel. The REALITY health file is
   the one channel that is id-keyed and cannot inject an unknown relay.
3. **iOS never calls `requestTrackingAuthorization` directly.**
   Nothing in `lib/`, `ios/Runner` asks for ATT; the banner relies on
   Google's `loadAndShowConsentFormIfRequired`
   (`lib/modules/monetization/ad_service.dart:48`) to surface it. That may
   be sufficient, but it is an assumption about a third-party flow rather
   than something this app controls or can verify without a device.

The ad consent path itself is clean: `AdConfig.canRequestAds` cannot be
true in a release build without live IDs (`ad_config.dart:50-51`),
`useTestAds` is `false`, and there is no hard-coded UMP `debugGeography`
anywhere in the tree.

### Doc drift corrected by this pass

`docs/instruction.md` is now headed as the 20 Oct method log, because the
code has moved past it: 8 liveness misses not 3, a 1.5s retired-fd join not
8s, MTU 1280 with a captured-and-dropped `::/0` rather than 1200 and
IPv4-only, the app deliberately *inside* its own TUN via `protect()` rather
than excluded, §F's `retireClient()` second-session design superseded by
one client plus `nativeReplaceTun`, and two relay-selection numbers: §C's
"one host per `/24`" is now **2, or 3 when premium**
(`lib/modules/core/vpn_controller.dart:1047`), and §H's "one endpoint per
`/24`" is actually a **round-robin spread** that will take a second host
from a subnet once the others run out (`vpn_controller.dart:1563` — the
function's own comment still says "one per /24 per pass", which is the
origin of the doc drift). The banner also records that a handover while
Connected now forces a clean redial through all three engines rather than
trusting the old session (`vpn_controller.dart:750-752`, `774-823`), and
that data-plane proof is cleared only in `_disarmWatchdog`
(`vpn_controller.dart:361`), not on the restore path. In this file, the
"Fallback" row was wrong: OpenVPN does not get 8 attempts — it dials last,
usually 0 or 1 servers, and returns an empty dial list when the strict
probe finds none (`lib/modules/core/vpn_controller.dart:1685`).

Still declared but unused by `lib/`: `flutter_screenutil`, whose `.sp`
DESIGN.md §3 now bans. Eight test files still wrap a `ScreenUtilInit` that
nothing reads any more, so the dependency is inert rather than harmful —
but it is a standing invitation to reintroduce the double-scaling bug.

---

## What is still open

1. **Windows** — no device verification or store upload.
2. **Play production “completed”** — blocked while the Play app itself is draft.
3. **Mac App Store** — no `3rd Party Mac Developer Installer` identity on the build Mac.
4. **Picked country may exit elsewhere** — SoftEther escape prefers a live tunnel over hanging; the UI shows the connected relay, not the picker.
5. **iPad / Mac full-screen responsive layout** — product UI work, not tunnel.
6. **Automated Connected screenshots** — screen security + wireless iPhone capture limits.

---

## Simulator and emulator pass, 2 Nov 2026 — Android green, Apple still device-only

The disk pressure that had blocked an emulator was cleared (61 Gi free), a
`BulbVpn_Fresh` AVD booted to `arm64-v8a`, and a fresh iPhone 16 simulator
was created. The Android half then went all the way to a proven tunnel; the
iOS half stayed unreachable for a structural reason that is itself a finding.

**1. Apple SoftEther has no simulator slice, and no recoverable source.**
`flutter build ios --simulator` fails to link with `Undefined symbol:
_softether_set_reconnect` and eight siblings. The cause is not a missing
search path: `ios/ThirdParty/softether/ios/libsoftether.a` is a **non-fat
arm64 archive whose objects carry `LC_BUILD_VERSION platform IOS`**, i.e.
device-only, and `libssl.a` / `libcrypto.a` are the same. No
`.xcframework` and no `sim/` directory exists anywhere under `ios/`, so a
simulator build has never been possible — every iPhone, iPad and macOS
"Connected" row in this catalog is device-only by construction, not merely
unverified. Rebuilding the slice is not available either: the repo contains
only the API header and its *callers* (`android/app/src/main/cpp/
softether_jni.c` declares `extern softether_client_t softether_create(...)`),
never the implementation, and the upstream cited at `docs/instruction.md:463`
(`devstroop/SoftEtherZig`) now returns **404** while GitHub itself is
reachable from this network — `github.com/ziglang/zig` answers 200 and
`api.github.com/search/repositories?q=softether+language:zig` returns
`total_count: 0`. So the binary that carries the tunnel on all three Apple
platforms has no buildable source and no documented build recipe in this
repository. That is a supply-chain and maintainability exposure, not just a
missing test target.

**2. Android dependency resolution needed a tunnel of its own.** Clearing
`.gradle/caches` made this visible: the build dies at `android/settings.gradle.kts:19` with
`Plugin [id: 'com.android.application', version: '9.0.1', apply: false] was
not found`. That is not a nonexistent version — `dl.google.com` returns 404
for *every* AGP tried (`8.5.2`, `8.7.0`, `8.13.0`, `9.0.0`, `9.0.1`,
`9.0.2`), while `repo1.maven.org` returns 200 and `clients3.google.com/generate_204`
returns 204, so general connectivity is fine and only Google's Maven endpoint
is filtered. A third-party mirror does serve the same artifacts (Aliyun
returns 200 for AGP 9.0.1), but pointing the build at it is a supply-chain
decision this project should make deliberately, not as a side effect of a
build. The chosen path was the app's own protocol instead: `xray-core`
v26.10.31 (sha256 `0a05dca3…c07e9a`, verified before first run) stood up an
HTTP CONNECT listener on `127.0.0.1:10801` fronting a community REALITY relay
with DoH resolution and domain-scoped routing, and a temporary
`~/.gradle/gradle.properties` pointed Gradle at it. Through that path
`dl.google.com` served genuine payloads (a 12 006-byte AGP pom, a
25 267-byte `maven-metadata.xml`) instead of the 1 449-byte injected Google
404, which confirms the block is response injection rather than absence. The
config now sits unused at `~/.gradle/gradle.properties.reality-proxy.bak`; the
machine's own clients were never a fallback — port `7897` was closed and
`HTTPEnable : 0`, and neither Lantern nor Hiddify exposed a listener.

**3. SoftEther is arm64-only on Android too.** `android/app/build.gradle.kts:38`
sets `abiFilters += "arm64-v8a"` and `android/app/src/main/cpp/prebuilt/`
contains only `arm64-v8a`. The booted AVD is `arm64-v8a`, so emulator
testing is viable once dependencies resolve — but no x86_64 emulator and no
32-bit ARM device can run the primary engine anywhere.

**4. A recovery timer was tearing down tunnels it had just proven.** The first
emulator connect looked healthy and then churned: `CONNECTED via
219.100.37.111:443` → `Auto-reconnect 1/10` → `SoftEther dial failed:
connect code -12`. Root cause: the throughput verdict runs
`unawaited(_verifyTunnelThroughput(...))`, so `_connect()` returns while the
claim is still `analyzing` — a live session whose first byte has not been
judged yet — and both the post-dial check and the recovery timer read the
status *before* their awaits and never re-read it, so an unfinished judgement
was counted as a failed press and redialled over. `analyzing` had no owner in
the recovery contract. Fix: `holdsLiveSession()` in
`lib/modules/core/session_liveness.dart` guards all three decision points
(ladder entry, timer body before and after the awaits, post-dial check);
`connected` and `analyzing` are a session, everything else is not. The guard
cannot strand a dead tunnel because both `setAnalyzing()` sites
(`vpn_controller.dart:2155`, `:2297`) are followed by the probe, which always
resolves: `_downloadThroughTunnel` cannot throw, and its zero-byte path
already owns `setDisconnected()` plus `_scheduleRecovery()`.

Evidence on the fixed build, `BulbVpn_Fresh` / android-35 / arm64-v8a, tapped
through the home aperture (2 Nov, all times +0330):

```
16:45:55  CONNECTED via SoftEther 219.100.37.179 (JP)
16:46:04  Throughput after connect: 64 KiB in 6738ms (~9 KiB/s)
16:46:04  Data-plane watchdog armed (20s)
16:46:05  [ExitIp] resolved 219.100.37.244 (JP)   (all three probe hosts agree)
16:46:25  Data plane verified through 219.100.37.179
          Auto-reconnect: 0 lines in the whole session
16:50:27  UI still Connected, uptime 00:04:25, "traffic confirmed just now",
          exit IP shown, tun1 rx 195 223 B / tx 66 450 B
```

The same session then survived a deliberate failure: `iptables -I OUTPUT -d
219.100.37.0/24 -j DROP` blackholed the live relay at 16:50:51, and recovery
behaved exactly as the guard requires it still can —

```
16:51:16  Data-plane probe missed (1/2) on 219.100.37.179
16:51:23  Tunnel dropped unexpectedly; scheduling recovery
16:51:25  Auto-reconnect 1/10
16:51:45  SoftEther probe: 4/7 reachable → dial 217.138.212.62 (RO)
16:51:53  CONNECTED via SoftEther 217.138.212.62 (RO)
16:52:00  Throughput after connect: 64 KiB in 4910ms (~13 KiB/s)
16:52:21  Data plane verified through 217.138.212.62
16:53:xx  UI Connected, uptime 00:02:01, "traffic confirmed 19s ago · Romania",
          tun1 rx 4 379 468 B / 13 132 pkts
```

Two environment notes, because they were the difference between a trustworthy
measurement and a fake one: the AVD booted with `hw.gpu.enabled = no` and a
second emulator was sharing the host, which drove load to 30 and put SystemUI
into repeated ANRs; relaunching with `-gpu host` (MoltenVK/gfxstream) settled
it. And `uiautomator dump` fails outright while those ANR dialogs are up, so
the taps that "did nothing" were landing on a modal relay sheet, not on the
dial.

Emulator evidence is still not mobile-data evidence: nothing here exercises
DNS poisoning or response injection on the path, and §17 of
`connection-solutions.md` remains open until it is run over Iranian LTE.
`flutter test` is green at 169 and `flutter analyze` reports only the
pre-existing `unawaited_return_in_try_block` at
`lib/modules/speed_test/application/services/upload_measurement_service.dart:160`.

---

## Physical Iranian-network reliability investigation, 24 Nov 2026

This is the current Android issue record. It supersedes older Android
SoftEther/OpenVPN procedures for production behavior, not the historical
record. Every result below is labeled by its actual evidence scope: host
screening, source inspection, physical-device radio test, or deterministic
host test. No emulator result is used as carrier evidence.

### Test identity and acceptance rule

- Repository baseline: `4abac78 Add Windows/macOS REALITY support and specific connect error details`.
- Isolated implementation worktree: `/tmp/bulbvpn-principal-plan`, branch
  `feat/principal-vpn-architecture`. The user's primary dirty checkout was not
  overwritten, staged, stashed, reset, committed, or pushed.
- Physical phone: Samsung SM-M127G, Android 11 / SDK 30, arm64-v8a, ADB serial
  `RZ8T103NXNT`, package `app.bulbvpn.com`.
- Required networks: SORATHIYAS Wi-Fi and Irancell LTE-only. Each was isolated in
  turn; both radios were restored enabled afterward.
- SORATHIYAS identity: `wlan0=192.168.0.167/24`, gateway `192.168.0.1`,
  RSSI `-59`, Wi-Fi 4, 2452 MHz.
- Irancell identity: carrier `Irancell`, MCC/MNC `43235`,
  `rmnet0=21.110.77.196/24`, gateway `21.110.77.1`, LTE RSRP `-103`, RSRQ `-14`.
- Phase 1 arm64 debug APK: 114,671,271 bytes, SHA-256
  `dd27705fd96f902891e3e724c9302aa1970282b7f4fdbd8c80c5caae607e1ba3`.
  Installed versionName `1.2.0`, versionCode `22`.
- A protocol is called working only after the installed app establishes its
  tunnel, attaches TUN, passes a controlled certificate-validated transfer,
  validates the response, and survives an initial liveness window. Native
  Connected, a TCP connection, a parser success, or partial bytes alone does not
  qualify.
- An absolute “100% reliable” claim is not accepted. Carriers, relay churn,
  censorship, devices, and radio conditions change; acceptance is a measured,
  falsifiable reliability gate.

`FLAG_SECURE` may blank screenshots while Connected. Accessibility-tree,
process, route, TUN-counter, and controlled-probe evidence remain usable; a
blank screenshot is not a crash signal.

### Baseline issues and attempted solutions

| Issue | Evidence | Solution or approach tried | Current result |
|---|---|---|---|
| Clean HEAD test suite was not green | `flutter test`: `+193 -1`; `reality_health_test.dart:238` expected a score but got an empty list | Made health scoring source-aware: remote/default health retains the 18-hour gate; bundled health retains its 21-day acceptance window; failed health still penalizes | Fixed in the isolated worktree; covered by deterministic tests |
| Primary dirty checkout had an additional compile failure | User's uncommitted `vpn_service.dart` referenced `ConnectionStatus` without a resolving import; primary reported `+190 -2` | Left the user's edit untouched and used isolated HEAD/worktrees for controlled evidence | Open in the primary checkout; not attributed to committed HEAD |
| Native Connected was being overinterpreted | Installed `flutter_vless` publishes Connected after local SOCKS/auth/TUN readiness and a synthetic loopback `freedom` route | Kept and exercised BULBVPN's external `probeTunnel()` gate; inspected plugin native source | Correctly rejects native-ready sessions that carry no remote data; lifecycle ownership still needs hardening |
| No validator for the actual generated Xray outbound | Malformed or unsupported configuration could reach native startup | Added fail-closed validation of the generated outbound: protocol, transport, security, endpoint, credentials, UUID form, REALITY key/short ID/SNI/flow/fingerprint, and certificate verification | Implemented; 101 targeted tests passed; scoped analysis clean |
| Invalid relay initialized native before rejection | `RealityEngine.start()` called `_ensureClient()` before validating the relay | Validate `toXrayConfigJson()` first and return `invalid_config` before any native call | Fixed; deterministic test confirms zero native calls |
| Imported compact UUIDs were rejected while built-in REALITY must remain strict | Imported VLESS/VMess may use 32-hex IDs; bundled REALITY policy requires canonical hyphenated UUIDs | Accept compact UUIDs only for imported profiles; retain canonical built-in validation | Fixed and tested |
| Malformed stored imported rows could disappear or crash the picker | Stored row with a valid endpoint but malformed credentials/link was dropped; `DialShape.of()` could throw | Preserve a removable, non-dialable tombstone; keep redacted `FormatException`; add display-only fallback; skip it in `dialPlan()` | Fixed and tested; bundled parsing remains strict |
| Imported metadata could disagree with the generated endpoint | Row host/port could differ from the actual Xray outbound | Extract and validate the real generated endpoint, then require an exact host/port match before native startup | Fixed and tested |
| Later relays could regain an unmeasured wide ClientHello | `dialPlan()` omitted the published fingerprint after the automatic ladder | Preserve the published/proven legacy shape after the automatic MLKEM-guaranteed ladder | Fixed and tested |
| Automatic REALITY fingerprint ladder conflicted with current guidance | Official Xray docs guarantee MLKEM support only for `chrome`, `firefox`, and `safari` | Automatic ladder changed to `['chrome', 'firefox', 'safari']`; explicit legacy shapes remain later attempts | Implemented; physical relay failures remain, so this is compatibility work, not a claimed network fix |
| Relay catalog and health metadata are unsigned | Catalog and health loaders trust remote/bundled metadata; unknown health IDs cannot inject a relay, but responses can reorder shipped relays | Identified as P0; prefer authenticated metadata/TUF, with a reviewed TUF-compatible migration path if full TUF is infeasible | Open; adversarial signature, expiry, rollback, rotation, duplicate, size, and address tests still required |
| Android production policy still has legacy SoftEther/OpenVPN artifacts | Dart controller is Xray-only, but native services/JNI/prebuilt artifacts remain | Treat Android as Xray-only; never dial SoftEther/OpenVPN; review removal or hard-disable of unused native paths | Open; no legacy Android dial was introduced |
| Split allow-list can tunnel every app | Plugin cannot express an allow list; current branch can silently behave as full tunnel | Reject unsupported mode or implement exact routing | Open; must not silently over-route |
| Native Xray stdout/stderr are discarded | Plugin sets `loglevel/access/error` to `none` and drains output; diagnostics retain content-free lifecycle markers | Used direct-Xray native logs as a throwaway diagnostic outside the app | Root-cause visibility remains limited in production; privacy-safe structured failure stages required |
| TUN MTU/IPv6 documentation drift | Inspected Android builder hardcodes MTU 1500, adds only IPv4 `26.26.26.1/30` and `0.0.0.0/0`; older docs say 1280/IPv6 capture | Recorded actual native behavior; proxy DNS advertises `198.18.0.2`, uses TCP `1.1.1.1`, `UseIP`, no fallback, AAAA NODATA, and pins endpoint addresses before TUN | Physical DNS/IPv4/IPv6/MTU/shutdown matrix still open |
| Session lifecycle has no authoritative generation owner | Engine/controller/provider share booleans and counters; stale completions can publish Connected or tear down a newer attempt | Source-traced every REALITY adoption/release/status/liveness path; began deterministic fake-platform race tests | Open; no lifecycle fix claimed yet |
| Manual Disconnect leaves an idle daemon wrapper | TUN, Xray, and tun2socks disappear; app returns to Standby and stays disconnected for 25 seconds; `RunSoLibXrayDaemon` wrapper remains | Verified active-session cleanup and absence of late reconnect | Active cleanup passed; wrapper shutdown remains open |
| `.env` is tracked and history is not fully audited | `git ls-files .env` confirms tracking; contents were not read or printed | Recorded as P0; require redacted history/secret scan and a rotation decision | Open; no credential values exposed or changed |
| Apple source says SoftEther-first while controller tries REALITY-first | Source ordering conflicts with required Apple policy; `# bulb-host` / `# bulb-sni` markers are required | Preserve markers and forbid OpenVPNAdapter for SoftEther profiles; reconcile ordering explicitly | Open for Phase 3 |
| Apple SoftEther binary has no reproducible source/XCFramework path | Vendored archive is device-only arm64; cited upstream source is unavailable; no simulator slice | Treat as supply-chain/maintainability blocker; investigate legitimate source recovery and reproducible XCFramework builds | Open; no App Store/simulator readiness claim |
| Windows is unverified | No attached Windows hardware or controlled VM | Keep independent platform status and require hardware/VM matrix | Open for Phase 4 |
| Premium is not yet a data-volume product | Current entitlement removes ads/prioritizes relays; RevenueCat consumables on an entitlement can permanently unlock it | Separate idempotent server-side data-pack ledger keyed by transaction/purchase token; enforce refunds/restore/quota | Open for Phase 5; no paid infrastructure deployed |
| AdMob cannot be assumed for Iranian revenue | AdMob is unavailable to users in Iran; Remote Config authorization failed and ads correctly stayed off | Exclude AdMob from Iranian revenue assumptions; retain consent/kill-switch/test-ID gates | Documented; no live ad deployment claimed |
| Crashlytics native delivery is unverified | Dart instrumentation exists and collection is release-only; Gradle plugin/dependency/mapping/NDK upload not proven | Require release-build and native-symbol delivery evidence | Open; debug build is not delivery proof |

### SORATHIYAS Wi-Fi: what was tried

The Phase 1 app build was exercised with mobile data disabled, Wi-Fi enabled,
no pre-existing `tun0`, and no residual app/Xray/tun2socks process.

```text
16 native-ready events
0 verified external bytes
final UI: Blocked / no working path on this network / TAP TO CONNECT
```

The controller correctly logged sessions that were native-ready but did not
carry data, stopped them, and continued within the 100-second/12-dial policy.
Nonzero TUN counters proved local capture only.

Same-network controls passed:

```text
app-test host HTTPS trace: HTTP 200, 199 body bytes, 0.383295 s
app-test host bulk:        HTTP 200, 524288 body bytes, 1.340298 s
exit:                      5.239.173.132, IR

latest direct-Xray freedom trace: HTTP 200, 230 body bytes, 0.792 s
latest direct-Xray freedom bulk:  HTTP 200, 524288 body bytes, 2.265 s
```

#### Authenticated-SOCKS boundary

The live app's ephemeral native SOCKS credentials were used without printing or
persisting them. Hostname CONNECT to `speed.cloudflare.com` was compared with
IPv4-literal CONNECT to `162.159.140.220`; both then used certificate-validated
TLS with Cloudflare SNI/Host and `/cdn-cgi/trace`.

| Network | Relay | SOCKS ready | Hostname target | IPv4-literal target |
|---|---|---|---|---|
| SORATHIYAS | `edge.bookmai.com:443` | yes | TLS EOF, 3,570 ms | TLS EOF, 4,447 ms |
| SORATHIYAS | `144.31.157.41:443` | yes | TLS EOF, 6,902 ms | TLS EOF, 6,903 ms |
| SORATHIYAS | `pl-balancer.peregrine-sub.net:443` | yes | TLS EOF, 6,980 ms | TLS EOF, 6,973 ms |
| Irancell | `edge.bookmai.com:443` | yes | HTTP 200; 843 total / 245 body bytes; 780 ms | TLS EOF, 7,091 ms |
| Irancell | `143.246.204.21:443` | yes | TLS EOF, 6,942 ms | TLS EOF, 6,942 ms |
| Irancell | `get.jarbook.net:443` | yes | TLS EOF, 6,947 ms | TLS EOF, 6,947 ms |

Conclusion: local authenticated SOCKS handling works. SORATHIYAS fails after
CONNECT and before validated HTTPS. The hostname/literal comparison does not
prove a DNS-only fault and does not isolate target IP, SNI routing, relay egress,
or interception as a single cause.

Evidence: `/tmp/bulbvpn-wifi-boundary-result.json` and
`/tmp/bulbvpn-mobile-boundary-result.json`. The generic
`/tmp/bulbvpn-wifi-boundary.json` was overwritten by the Irancell run and is not
Wi-Fi evidence.

#### Direct Xray without the app VPN/TUN layer

The installed `libxray.so` (Xray 26.10.17) was run directly as Android shell UID.
This removed BULBVPN's `VpnService`, TUN, tun2socks, socket protector, and proxy
DNS from the experiment. Each configuration passed Xray validation. A pass
required certificate-validated HTTPS plus a 512 KiB transfer.

Original pool:

```text
12 / 28 endpoints accepted TCP within 3 seconds
0 / 8 TCP-successful built-in REALITY candidates passed the full data gate
0 / 6 alternate narrow-fingerprint runs passed
0 / 4 imported VLESS WS+TLS candidates passed on SORATHIYAS
0 / 2 imported VLESS XHTTP+REALITY candidates passed on SORATHIYAS
```

Five of the eight REALITY candidates never established remote TCP, so their
failure cannot be explained by ClientHello mismatch. Three showed remote
activity: one reached VLESS tunneling/inner TLS then EOF; two showed relay TCP
resets. Direct `freedom` passed on the same Wi-Fi. Therefore the app plugin/TUN
layer is not the sole cause; the failing boundary is the relay/network/protocol
path. Exact remote cause remains unresolved.

`edge.bookmai.com` failed on SORATHIYAS both with host-resolved and exact target
IP. On Irancell its direct trace failed, but bulk moved 524,288 body bytes in
16.118 seconds. That proves intermittent capability, not reliability, and exceeds
the app's current 10-second bulk gate.

#### Refreshed public pool

The existing refresh script screened 300 public candidates on the host and
retained 25 host-healthy candidates in temporary files: 20 built-in REALITY and
5 imported profiles. Every host probe moved 65,536 bytes; times ranged from
1,018 to 8,520 ms. Host Xray was 26.11.9, while the phone bundles 26.10.17.
Host health was candidate screening only; production assets were not overwritten.

The serial physical matrix is complete. These runs used the phone's installed
Xray 26.10.17 directly as Android shell UID, without BULBVPN's `VpnService`, TUN,
tun2socks, socket protector, or proxy-DNS policy. A pass required all of:

- authenticated SOCKS readiness;
- certificate-validated HTTPS trace returning HTTP 200 and at least 64 body bytes;
- certificate-validated HTTPS bulk returning HTTP 200 and all 524,288 body bytes.

| Index | Relay | Profile | Trace | Bulk | Result |
|---|---|---|---|---|---|
| 0 | `189.24.82.30` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 1 | `152.53.239.182` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 2 | `195.123.245.241` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 3 | `153.52.143.118` | TCP REALITY/firefox | TLS timeout | TLS timeout | Fail |
| 4 | `130.12.242.106` | TCP REALITY/chrome | TLS timeout | No response, 0 B, 17.702 s | Fail |
| 5 | `netx.smrtai.top` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 6 | `46.28.67.55` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 7 | `83.141.92.168` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 8 | `104.171.135.229` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 9 | `82.118.16.187` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 10 | `50.117.15.225` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 11 | `153.52.69.249` | TCP REALITY/chrome | SSL EOF | TLS timeout | Fail |
| 12 | `178.212.35.198` | TCP REALITY/firefox | TLS timeout | TLS timeout | Fail |
| 13 | `lite.3apes.pro` | TCP REALITY/chrome | HTTP 200, 231 B, 5.933 s | No response, 0 B, 15.595 s | Fail full gate |
| 14 | `169.40.42.168` | TCP REALITY/chrome | HTTP 200, 235 B, 1.273 s | No response, 0 B, 23.203 s | Fail full gate |
| 15 | `84.32.83.197` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 16 | `145.223.68.58` | TCP REALITY/firefox | TLS timeout | TLS timeout | Fail |
| 17 | `93.123.101.198` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 18 | `lists.soloramtin.cyou` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 19 | `78.17.215.141` | TCP REALITY/chrome | TLS timeout | TLS timeout | Fail |
| 20 | `104.18.153.10` | VLESS WS+TLS/chrome | TLS timeout | HTTP 200, 4,148 B, 21.463 s | Fail volume gate |
| 21 | `195.226.93.224` | VLESS XHTTP+REALITY/chrome | SSL EOF | SSL EOF | Fail |
| 22 | `104.19.12.94` | VLESS WS+TLS | No response, 0 B, 15.139 s | HTTP 200, 21,095 B, 21.850 s | Fail trace/volume |
| 23 | `larkspur.gerqix.online` | VLESS XHTTP+TLS/edge | TLS timeout | TLS timeout | Fail |
| 24 | `104.16.10.84` | VLESS WS+TLS/chrome | No response, 0 B, 12.332 s | HTTP 200, 6,885 B, 30.772 s | Fail trace/volume |

Parsed result: **25 files, 25 unique indexes, 0 full data-gate passes**. Rows
whose setup failed before a timed request have no elapsed measurement; they are
not zero-second failures. Indexes 13 and 14 passed only the trace. Indexes 20,
22, and 24 moved only partial bulk data. None qualifies for production adoption.

Exact-target repeats against `162.159.140.220`:

| Index | Relay | Trace | Bulk |
|---|---|---|---|
| 13 | `lite.3apes.pro` | No response, 0 B, 12.716 s | No response, 0 B, 21.963 s |
| 20 | `104.18.153.10` | TLS timeout | No response, 0 B, 18.657 s |

Index 21 logs showed XHTTP POST failure followed by relay TCP reset. Index 13's
single trace success was not reproducible. A host pass does not qualify for
production adoption, and any physical pass must be repeated on SORATHIYAS and
Irancell before adoption.

Temporary evidence: `/tmp/bulbvpn-refresh-catalog.json`,
`/tmp/bulbvpn-refresh-health.json`, `/tmp/bulbvpn-refresh-wifi-i*.json`, and
`/tmp/bulb-xray-wifi-refresh-i*.log`. Per-run Xray configs contain credentials
and must not be published.

### Irancell LTE: verified capability, reliability still open

With Wi-Fi disabled, two app sessions passed the real data gate through the same
relay:

| Pass | Protocol | Relay / hello | Verified transfer | Exit | Later behavior |
|---|---|---|---|---|---|
| 1 | VLESS+REALITY/TCP/443 | `edge.bookmai.com` / `chrome` | 134,779 B in 4,153 ms; app RTT 663 ms | `51.255.37.164`, FR | Two liveness misses, then recovery |
| 2 | VLESS+REALITY/TCP/443 | `edge.bookmai.com` / `chrome` | 131,072 B in 2,525 ms; app RTT 2,793 ms | `51.255.37.164`, FR | One miss recovered; Connected at 1:59 and 4:24 |

At 4:24 the accessibility tree showed `Connected`,
`traffic confirmed just now · Private relay`, `FR / 51.255.37.164`, `263 KiB`,
and `TAP TO DISCONNECT`. TUN counters were RX 293,461 bytes / 1,206 packets and
TX 415,588 bytes / 1,434 packets. Active processes were
`app.bulbvpn.com:RunSoLibXrayDaemon`, `libxray.so`, and `libtun2socks.so`.

The capture began while the app inherited recovery from the preceding Wi-Fi
failure. The mobile-only route and two data-plane passes are valid; this is not a
clean-start connection-rate measurement. Ownership of `edge.bookmai.com` is
unverified, so `Private relay` is not proof of controlled BULBVPN infrastructure.

### Current protocol verdict

| Network | Protocol/profile | Verdict | Evidence scope |
|---|---|---|---|
| Irancell LTE | VLESS+REALITY/TCP/443, `chrome`, `edge.bookmai.com` | Working capability; reliability open | Two verified app data-plane passes; multi-minute Connected; liveness drop/recovery; direct bulk 16.118 s |
| SORATHIYAS Wi-Fi | Built-in REALITY | Not working in completed runs | App rejected native-ready sessions; direct freedom control passed; all 20 refreshed REALITY candidates failed the full gate |
| SORATHIYAS Wi-Fi | Imported VLESS WS+TLS | Not working in completed runs | Original candidates failed; refreshed indexes 20, 22, and 24 moved only partial data |
| SORATHIYAS Wi-Fi | Imported VLESS XHTTP+REALITY | Not working in completed runs | Original and refreshed index 21 failed |
| Irancell LTE | Imported VLESS WS+TLS / XHTTP+REALITY | Not working in completed runs | Repeated indexes 21, 24, and 20 failed |
| Physical Android | Trojan/gRPC, VMess, Shadowsocks | Unverified | Parser/validator support is not runtime proof |
| Android production path | SoftEther / OpenVPN | Intentionally excluded | Must not be reintroduced |

No protocol currently passes a repeatability or long-duration reliability gate on
both required networks.

### Phase 1 changes already verified on the host

Scoped command:

```bash
/tmp/flutter-3.47.7/bin/flutter test --no-pub \
  test/reality_catalog_test.dart \
  test/reality_health_test.dart \
  test/relay_link_test.dart \
  test/relay_vault_test.dart \
  test/reality_engine_config_test.dart \
  test/reality_engine_lifecycle_test.dart --reporter expanded
```

Result: `102` tests passed. Scoped `flutter analyze --no-pub` over the changed
REALITY files and tests reported `No issues found`. The lifecycle test first
failed with `Expected: 'superseded' / Actual: <null>`, then passed after
generation-bound serialized native lifecycle handling. These are deterministic
host checks, not physical-network proof. Full regression, app-wide lifecycle,
handover, cancellation, cleanup, DNS, and configuration matrices remain required.

### Next approaches, in order

1. Investigate the trace-only and partial-bulk boundaries at indexes 13, 14,
   20, 22, and 24; repeat any future full pass on both required networks before
   adoption.
2. Obtain controlled, monitored REALITY and XHTTP endpoints and authorized
   server logs. Establish whether `edge.bookmai.com` is controlled infrastructure.
3. Isolate post-tunneling failure with alternate target host/IP, SNI/Host, and a
   plain-HTTP control; do not change multiple variables at once.
4. Measure whether Irancell's 16.118-second direct bulk result is relay
   throughput, carrier latency, or probe behavior before changing the 10-second
   app gate.
5. Extend the now-green engine race test to stale teardown, native exceptions,
   timeouts, and daemon adoption; propagate session identity through controller
   status, adoption, release, and liveness completion.
6. Measure Irancell clean-start success rate, liveness-drop frequency, and
   recovery latency; test handover, termination/restore, background/freeze,
   stalled-data recovery, and daemon-wrapper cleanup.
7. Implement authenticated relay metadata, adversarial parser tests, reusable
   bounded data-plane verification, and privacy-safe native diagnostics.
8. Test imported Trojan/gRPC, VMess, and Shadowsocks on hardware; do not infer
   support from parsing.
9. Continue Apple source/XCFramework remediation and Windows hardware/VM
   verification independently; do not let Android evidence stand in for them.

### What is needed from the product owner

- Ownership and authorized config/log access for `edge.bookmai.com`, if controlled.
- At least one controlled REALITY endpoint and one verified XHTTP endpoint.
- Additional Iranian SIMs/carriers, Wi-Fi locations, and physical Android devices.
- Apple hardware and Windows hardware or a controlled VM for later phases.
- Confirmation of redistribution permission for community relay sources.
- Secure access to Firebase, RevenueCat, and Play Console when those phases begin.
- No passwords, OTPs, signing keys, tokens, or `.env` contents in chat.

## Fresh physical recheck, 25 Nov 2026 — false Connected reproduced

### Test identity

- Physical device: Samsung `SM-M127G`, Android 11, serial `RZ8T103NXNT`.
- Installed app: BULBVPN `1.2.0+22`. This is the installed release build, not the
  newer uncommitted strict-probe/lifecycle implementation in
  `/tmp/bulbvpn-principal-plan`.
- Required networks were isolated in turn: `SORATHIYAS` Wi-Fi, then Irancell LTE
  only (`MCC/MNC 43235`, `rmnet0`).
- No app data was cleared, no credentials were entered, and no production relay
  asset was overwritten.

### P0 — Connected was published after only a partial transfer

The decisive Irancell log line at device time `11:45:29.525` was:

```text
[VpnController] CONNECTED via REALITY edge.bookmai.com
(hello chrome, 133466B in 3842ms, rtt 3842ms, exit unknown)
[ConnectionStateNotifier] Saved connection state: ConnectionStatus.connected
```

The user then observed the app Connected with upload/download counters moving,
but no website opened. The acceptance gate requires a complete certificate-
validated `524288`-byte response. `133466 / 524288 = 25.45%` is not a pass.
Build 22 accepted a prefix and displayed success; the strict implementation now
requires clean stream completion, exact length, and `Content-Length` agreement.
That implementation still must be built, installed, and physically retested.

Artifacts:

- `/tmp/bulbvpn-ircell-attempt-logcat.txt` — full per-PID capture, including the
  partial-transfer Connected line and subsequent automatic retries.
- `/tmp/bulbvpn-ircell-final.xml` — final accessibility tree; it was on the relay
  sheet and still exposed only one bottom navigation rail at that instant.

### SORATHIYAS Wi-Fi — nine native-ready candidates, zero data passes

The first ladder ran from `11:15:56.946` to `11:17:22.268` (about 85 seconds).
Every candidate reached native Xray Connected; every external proof returned
`0 B`.

| Attempt | Relay | Fingerprint | Native Connected | Data gate |
|---:|---|---|---:|---|
| 1 | `edge.bookmai.com` | chrome | 5114 ms | 0 B; TLS/DNS failure |
| 2 | `edge.bookmai.com` | firefox | 3604 ms | 0 B; TLS/DNS failure |
| 3 | `edge.bookmai.com` | safari | 3437 ms | 0 B; TLS/DNS failure |
| 4 | `3.168.218.6` | chrome | 3502 ms | 0 B; TLS/DNS failure |
| 5 | `78.40.193.180` | chrome | 3316 ms | 0 B; DNS timeout |
| 6 | `146.103.118.189` | chrome | 3549 ms | 0 B; DNS timeout |
| 7 | `193.163.203.170` | chrome | 3468 ms | 0 B; DNS timeout |
| 8 | `195.123.245.241` | chrome | 3233 ms | 0 B; DNS timeout |
| 9 | `46.28.67.55` | chrome | 3313 ms | 0 B; DNS timeout |

Live `tun0` existed with `26.26.26.1/30`, MTU 1500, and a default route. That
proves TUN attachment, not Internet egress. Direct Xray freedom control had
already passed in the earlier matrix, while REALITY failed; the unresolved
boundary remains relay/network/protocol behavior rather than local SOCKS alone.

### Irancell LTE — intermittent start, intermittent data, runaway recovery

- The first attempt failed three times with native
  `INVALID_CONFIG: VPN configuration was rejected; the active session was
  preserved`.
- A later attempt reached native Connected in `4537 ms` and `3856 ms`, but its
  external DNS/TLS/bulk proof returned `0 B`.
- Another later attempt falsely published Connected after the `133466 B` prefix
  described above.
- After the UI left the tunnel unusable, the app started automatic reconnect
  `1/10` through `6/10`. Later retries did not dial anything and logged
  `reality_not_attempted 0`; this is a recovery-loop/state bug, not a connection
  improvement.
- The retry loop was stopped by force-stopping only `app.bulbvpn.com`. App PID,
  Xray/tun2socks processes, and `tun0` were then absent. App data was preserved.

### P0/P1 UI and notification truthfulness defects

- During SORATHIYAS connection, the main status accessibility label still said
  `Connection status: disconnected` while the large state said `Connecting`.
- The main action was disabled and labelled
  `REALITY · first bytes · Community relay`; there was no accessible Cancel.
- The system notification said `BULBVPN · Community relay / Connected` while the
  external data gate was still returning `0 B`.
- The user reports two bottom bars. The captured final tree showed one rail at
  that instant, but earlier trees and user observation show duplicated navigation
  in other states. The shell/navigation composition must be tested across every
  tab, modal, keyboard, safe-area, and system-gesture state.
- The current visual hierarchy does not meet the user's quality bar. Redesign is
  required across every screen and shared component, using `DESIGN.md` and the
  UI/UX Pro Max accessibility/navigation rules.

### Protocol priority change from the product owner

The product owner reports that IKEv2 works reliably on the current Iranian
networks. This is user-reported device evidence, not yet a BULBVPN measurement.
Implementation and physical classification must therefore start with IKEv2,
then cover the supported Xray profiles and any additional censorship-resistant
protocol that can be implemented without violating platform policy. Free,
freemium, or limited test servers must be measured separately on SORATHIYAS and
Irancell and classified by real data-plane results. No protocol is labelled
working merely because it parses or reaches native Connected.

### Immediate remediation order

1. Make every controller/adoption path fail closed unless the complete strict
   data-plane proof succeeds; never publish Connected on a prefix.
2. Provide an always-accessible Cancel action and stop automatic retries after a
   failed user attempt unless the user explicitly enables recovery.
3. Make notification, accessibility status, traffic counters, and main UI read
   the same verified session state.
4. Build/install the updated app without clearing data; repeat both-network
   tests and retain per-attempt evidence.
5. Implement and validate IKEv2 first, then obtain/authorize test endpoints for
   the remaining protocols and classify them per network.
6. Remove duplicate navigation and redesign all screens/components against
   `DESIGN.md`, then test 375 px, landscape, large text, reduced motion, and
   physical-device accessibility.

---

## Strict Phase 1 remediation, 26 Nov 2026

### Implemented and host-verified

- Native Connected no longer publishes app Connected. Adoption requires a complete,
  cleanly terminated external trace/liveness response and the exact 524,288-byte
  REALITY transfer, plus Android notification acknowledgement and ownership checks.
- Partial bodies, oversized bodies, declared-length mismatches, and stream errors fail
  closed. Restored tunnels require fresh proof; delayed verification cannot restore
  Connected after cancellation or notification revocation.
- The controller now distinguishes app session ID, durable random owner token, native
  operation ID, and engine/notification generation. Stale async work cannot overwrite
  a newer session, and failed restore removes only the exact predecessor snapshot.
- Notification-origin Stop carries its positive session token. The native service
  commits the pending manual-stop marker before teardown; Dart routes accepted stops
  through the normal serialized manual disconnect path and consumes the marker before
  restore.
- Android native start acknowledgement is bounded to three seconds and the Dart start
  await has one overall deadline. Cancellation/timeout performs owned native cleanup
  before releasing the lifecycle lock.
- A failed manual attempt no longer starts the automatic recovery ladder. Recovery
  after a verified tunnel drop is capped at ten attempts and resets only after fresh
  verified Connected. Cancel remains available during Verifying.
- The route shell owns one bottom navigation bar. Visible and accessibility state are
  phase-aware. These are host-tested fixes, not yet physical acceptance.
- OpenVPN native callbacks are ignored until the expected parsed profile UUID attaches;
  native DISCONNECTED is suppressed before that operation has observed CONNECTED.
  Operation ID and generation now survive the event-channel boundary.

Executed evidence:

```text
cd /Users/macbookm1pro/BULBVPN-worktrees/principal-vpn-architecture/android
./gradlew --no-daemon :flutter_vless_android:testDebugUnitTest :openvpn_dart:testDebugUnitTest
BUILD SUCCESSFUL in 12s; both plugin suites passed
```

The full Dart suite and scoped analysis are rerun against this exact worktree state.
The previous APK is stale and is not physical evidence for this remediation.

### Explicit open risks

- Bundled `ics-openvpn` callback-generation provenance is now implemented in the
  source-built gen2 AAR and host-verified at deterministic boundaries. A delayed
  old-service callback after replacement Connected is no longer unattributable
  in the tested generation-aware paths. Complete runtime isolation, lock-duration
  behavior, OpenVPN3 instantiation, rotation, and process recreation remain open.
  OpenVPN is not reintroduced into the Android production dial path.
- `SharedPreferences` plus an in-process Future tail is not cross-process CAS.
  Random owner tokens prevent process-local session-ID collisions. The current snapshot
  key is written only by the main Dart process; the separate Xray daemon uses different
  stores. No cross-process lock is required for that key today, but native adoption of
  the key must trigger a new atomic-ownership design and stale-write tests.
- `DataPlaneProbe` and the REALITY trace/transfer paths now reject redirects and support
  optional SHA-256 body verification, with deterministic host regressions. Production
  calls do not yet provide a controlled fixed-payload digest; selected-TUN traversal,
  sustained browsing, DNS, handover, process restore, and notification Cancel must be
  proven on the phone.
- IKEv2 remains the first new protocol to implement after the Phase 1 physical gate,
  using a real authorized endpoint. No working-protocol claim is made from parsing,
  emulator output, native handshake, or compilation alone.

### Physical gate still required

Install the rebuilt APK on Samsung SM-M127G/Android 11 without clearing data. On both
SORATHIYAS Wi-Fi and Irancell LTE-only, prove browser access, certificate-validated DNS
and HTTPS, complete controlled transfers, sustained liveness, notification/UI truth,
Cancel before verification, Disconnect after verification, bounded recovery only after
a real drop, Activity destruction, process recreation, stale notification rejection,
and handover behavior. Record per-attempt commands, bytes, timings, and controls.
Phase 1 and the overall goal remain open until that evidence exists.

---

## OpenVPN native generation isolation, 27 Nov 2026

This section supersedes the earlier missing-provenance risk. It does not supersede the stale APK identity or the open physical gate above.

### Independent review findings and disposition

| # | Severity | Defect | Applied approach | Current evidence/status |
|---:|---|---|---|---|
| 1 | High | A canceled disconnect could stop its replacement session | Capture the exact native generation in Kotlin cancellation, add a generation-bound native stop API, recheck teardown ownership, and retain cancellation ownership until cleanup succeeds | Implemented and host-verified at tested boundaries; final plugin integration and physical runtime proof remain open |
| 2 | High | Status validation and publication were not atomic | Validate and publish connecting/status transitions under the coordinator lock; reject native generations that do not match the operation | Implemented and host-verified; device rotation/process recreation unaccepted |
| 3 | High | Native teardown used check-then-act ownership | Serialize generation validation, listener cleanup, and `stopSelf()` under the shared generation lock; standardize generation-before-process lock order | Implemented and host-verified; lock-duration re-review remains open |
| 4 | High | Generation ownership was service-instance-local | Validate starts against the process-global generation before claiming ownership; require both service and process identity for current-generation checks | Implemented and host-verified |
| 5 | High | An old management thread could stop all generations | Filter active management threads by exact generation; include an unregistered requesting thread in pre-registration stop; close accepted/server/local sockets and deregister in `finally` | Stop-before-run and stop-during-accept regressions pass; runtime proof remains open |
| 6 | High | Old management commands could mutate replacement TUN state | Guard command processing, authentication, TUN FD delivery, and OpenVPN3 builder callbacks with the shared lock and current-generation check | Management-command regressions pass; no deterministic OpenVPN3 runtime regression yet |
| 7 | Medium | Legacy untagged callbacks could poison managed state | Reject unknown-generation callbacks while a managed positive generation owns the process; retain legacy behavior only before managed ownership | Fixed and host-verified |
| 8 | Medium | Duplicate byte listeners survived teardown | Remove the service byte listener in `onDestroy()` | Fixed and host-verified |

Additional defects found during remediation were also addressed: a generation/process lock-order inversion, an unassigned `mOpenVPNThread` reference that missed the active OpenVPN2 worker, an unsafe OpenVPN3 runnable cast, overlapping starts clearing each other's `mStarting` state, and a race between management `accept()` and socket publication. Focused regressions cover refused management stop, managed Pause/Resume provenance, older start completion, OpenVPN3 replacement, stop-before-run, and stop-during-accept.

Residual review remains open for failed-stop state consistency, management-command lock duration around proxy detection/socket writes, OpenVPN3 instantiation under the global lock, and null-core handling. Green tests do not waive these risks.

### Source-built AAR evidence

```text
Coordinate: network.mysterium.openvpn:icsopenvpn:0.7.55-myst-gen2
AAR: packages/openvpn_dart/android/localmaven/network/mysterium/openvpn/icsopenvpn/0.7.55-myst-gen2/icsopenvpn-0.7.55-myst-gen2.aar
Bytes: 34,768,583
SHA-256: 5d267985fdae0885619ba945e078ce339ff7ba438f9ec279d5e436bb9e7293d2
Build script SHA-256: 2772483bcbcc6eb6b8b93077b0848ba8398835501497d38d4949f98efbef55cd
Repackaging patch SHA-256: fe0c474e872339ebc67ceb88f360b2789369dc2d7e04573282b84a6e532f0aec
Generation patch SHA-256: 420a88e7cd72152e2008f57b4110cfcd25c6ea95baa657e1c16c1a1fbed758d0
Focused native suites: 30 tests, 0 failures, 0 errors, 0 skipped
Complete upstream native suite: 54 tests, 0 failures, 0 errors, 0 skipped
Dart native-operation contract: 8 tests passed
```

The AAR was built from fresh `schwabe/ics-openvpn` tag `v0.7.55`, commit `f9e66b2845b03e5f67b81b8c0613e829a5484383`. All four ABIs contain `libopenvpn.so` and `libovpnexec.so`; no launcher resource leaked; `zipalign -c -P 16 -v 4` passed; and `javap` confirmed generation-aware state, byte-count, profile, launcher, AIDL stop, service stop, and management stop APIs. Full provenance is in `packages/openvpn_dart/android/localmaven/PROVENANCE.md`.

The Android production dial path remains REALITY/XHTTP-only. This native OpenVPN work preserves the vendored plugin's lifecycle correctness and does not reintroduce OpenVPN as an Android fallback.

### Verification boundary

The latest plugin suite, complete Dart suite, scoped analysis, and APK rebuild must be rerun against the gen2 coordinate. The previously recorded APK remains stale. `adb devices -l` returned no attached device on 27 Nov 2026, so installation and the SORATHIYAS/Irancell physical matrix remain BLOCKED. Phase 1 and the overall goal remain OPEN.

---

## Lifecycle remediation and verification, 27 Nov 2026

### Confirmed defects and fixes

- **OpenVPN wrapper lifecycle race:** start could be mistaken for Connected, initialization could run twice, and untagged status polling could report a newer operation as connected. `connect()` now resolves only after native start is requested, initialization is coalesced, operation IDs travel with callbacks, and disconnect invalidates locally before awaiting native teardown. `isTunnelRunning()` requires a locally observed Connected operation.
- **OpenVPN reconnect false Connected:** a native reconnect event could leave an old operation bound and publish success without fresh app proof. Native bindings and unclean-session proof are now cleared on reconnect; the replacement must pass the normal verification path. Controller-level recovery coverage remains a follow-up.
- **REALITY teardown fail-open:** stop errors, attach failures, and missing generation-matched disconnect acknowledgement could release Dart ownership while native tunnel state might survive. `_nativeMayExist` now remains true until confirmed teardown, errors surface, and a later Stop retries cleanup.
- **Cancel during relay-switch teardown:** the stop intent could be dropped while another teardown was running. The controller now records stop intent immediately and completes teardown through the serialized manual Stop path.
- **Preference access delayed native disconnect:** preferences were loaded before native teardown and a preference failure could block final Disconnected publication. Native teardown now happens first and preference failures are isolated. A never-completing preference future still needs an explicit bounded-timeout decision.
- **Android worker-cleanup fail-open:** the service could publish DISCONNECTED and release its TUN/profile/notification ownership even when either tun2socks or Xray worker shutdown returned false. Failed cleanup now retains TUN, configuration, notification token, restart authorization, and foreground protection; DISCONNECTED is published only after both boundaries stop.
- **Notification verification revoked during acknowledgement:** native recovery could invalidate notification proof while Dart awaited the acknowledgement. The native verification revision is now checked before verification, inside it, and again after acknowledgement; a change fails closed.
- **Normal STOP authorization ordering:** restart authorization was deleted before worker cleanup succeeded. It is now deleted only after confirmed VPN deactivation; failed STOP remains retryable and preserves notification ownership.
- **Destruction foreground ordering:** failed destruction cleanup could publish a foreground update after service destruction. `deactivateSession()` now receives the destruction state and suppresses foreground updates after destruction.
- **VPN-to-proxy transition ordering:** a failed transition could delete restart authorization while retaining the old VPN. A deterministic RED test reproduced `NeverWantedButInvoked`; the transition now defers disarm until VPN deactivation succeeds. Focused GREEN coverage includes successful and failed transitions.
- **Network identity stale completion:** overlapping fresh network reads could complete out of order, and relay-memory lookup could publish a fingerprint after an await. Static and tracker-level single-flight reads now coalesce overlapping work; the controller captures the previous fingerprint before awaiting, and relay-memory lookup no longer mutates tracker state after an await. Deterministic regressions cover both identity coalescing and stale-completion protection.
- **Recovery budget replenishment:** network flapping could reset automatic recovery and network-redial counters without a newly verified tunnel. `RecoveryBudget` now resets only for a new manual attempt or verified Connected; offline attempts refund their slot, network changes preserve the remaining budget, and network-redial attempts reset only on a transition into Connected.

### Host and artifact evidence

Executed in `/Users/macbookm1pro/BULBVPN-worktrees/principal-vpn-architecture`:

```text
Complete Dart suite: 00:23 +351: All tests passed!
Android native suites: BUILD SUCCESSFUL in 23s
  flutter_vless_android: 67 tests
  openvpn_dart: 26 tests
  aggregate: 93 tests, 0 failures, 0 errors, 0 skipped
Scoped analysis: 51 issues, zero errors
  six existing warnings + 45 Material/Cupertino deprecation infos
APK: build/app/outputs/flutter-apk/app-release.apk
Package/version: app.bulbvpn.com / 1.2.0+22
Bytes: 65,883,015
Modified: 2026-11-27T06:58:48+0330
SHA-256: 5a52113b00f43d866b20c1e4a9af0d27e7de6192e0ecbe894db3cbce6b59b594
ABI: arm64-v8a; min SDK 24; target/compile SDK 36
Signing: debug-key fallback; no release key file present
```

The focused native teardown suite passed all six cases: surviving-worker retention, successful VPN-to-proxy disarm, confirmed teardown publication, failed-Stop retention, failed-transition retention, and destruction foreground suppression.

### Session ownership and process boundary

The Android Xray service runs in the separate `:RunSoLibXrayDaemon` process, confirmed in source and the release merged manifest. The durable snapshot key `bulb_vpn_session_v1` appears only in Dart production code, Dart tests, and documentation. The daemon uses the separate `bulbvpn_notification_stop` preference file and `flutter_vless_authorized_v1.bin` through `AtomicFile`; it does not read or write the Dart snapshot. The snapshot therefore has one current writer process. No cross-process lock is required for that key today, but native adoption of the key must trigger a new atomic-ownership design and stale-write tests. The in-process Future tail must not be described as cross-process CAS.

### Verification integrity and physical gate

The strict gate rejects partial, oversized, truncated, non-200, redirect, and stream-failed responses. `DataPlaneProbe.transfer()` and `RealityEngine.probeTunnel()` accept an optional expected SHA-256 and reject same-length corrupted bodies; the REALITY trace path also rejects redirects. Deterministic host tests cover these cases. Public production endpoints are not controlled integrity endpoints, production calls do not yet pass a fixed-payload digest, and selected-TUN traversal remains a physical requirement.

Device discovery returned no attached Android or iOS device. That stale APK has not been installed or physically accepted. SORATHIYAS and Irancell results from earlier builds remain historical evidence and cannot validate this artifact. Phase 1 remains OPEN.

---

## OpenVPN lifecycle hardening and gen3 integration, 28 Nov 2026

This section supersedes the gen2 artifact identity and 30/54-test counts in the preceding section and supersedes the stale 27 Nov APK identity. It does not supersede the open physical gate. Android production dialled REALITY/XHTTP only at that time; this work hardens the vendored OpenVPN backend without reintroducing an Android fallback.

### Confirmed defects and applied approaches

| Severity | Defect | Applied approach | Evidence/status |
|---|---|---|---|
| High | A pending replacement could overwrite the active generation's native state and notification | Keep a distinct pending candidate; publish cold-start state synchronously, but publish candidate state only after successful ownership claim | RED/GREEN host regressions; full runtime isolation unproven |
| High | Requested start generation could be discarded at dispatch | Carry the candidate generation through permission, service dispatch, posted work, and cancellation | RED/GREEN for initial, replacement, and canceled-candidate paths |
| High | Definitive abort paths could leak pending ownership or stop the active session | Add exact-candidate `abortPendingStart`; preserve active-generation stop markers; stop an idle pending service without stopping an active replacement | RED/GREEN for missing profile, no-replace, permission denial, stale start, and idle cancellation; dedicated claim-rejection integration coverage remains open |
| High | Previous OpenVPN process could remain alive during handoff | Add exact-instance replacement stop, fail closed on refusal, interrupt, and join for at most 5 seconds before claiming the candidate | Helper-level RED/GREEN; old-core timeout and physical runtime remain unverified |
| High | Config-output failure after process publication could leave the failed generation running | Stop exact management, interrupt/join the published wrapper thread, then perform final teardown only after termination is confirmed | Implemented; interrupt restoration inspected; full start-integration regression remains open |
| High | Management socket I/O and TUN establishment could hold the global generation monitor | Snapshot active management, serialize writes, close sockets before SIGINT, establish TUN outside the global lock, revalidate ownership before descriptor publication, and move final acknowledgements/PROTECTFD outside the lock | Blocked-writer stop, DNS acknowledgement, TUN establishment, and socket-protection regressions have RED/GREEN evidence |
| High | OpenVPN3 construction/null publication and service destruction could strand work | Construct outside the global lock, reject null core/process/management before publication, and perform exact-instance destruction cleanup outside both locks | Host regressions pass; full OpenVPN3 runtime unproven |
| Medium | Persisted OpenVPN3 selection could target a missing Java worker in the skeleton AAR | Fail closed when `OpenVPNThreadv3` is unavailable | Focused test passes; separate modified OpenVPN3 source compiles, but the skeleton AAR does not ship that class |
| Medium | Pending cancellation could erase the active generation's stop marker | Clear markers only for the exact pending candidate | RED/GREEN regression |
| High | VPN-permission cancellation lost candidate provenance | Carry generation through the permission intent/result and send `ABORT_PENDING_START` for the exact candidate | Initial, replacement, cancellation, and active-preservation regressions pass |

### Gen3 source-built AAR and integration evidence

```text
Coordinate: network.mysterium.openvpn:icsopenvpn:0.7.55-myst-gen3
AAR: packages/openvpn_dart/android/localmaven/network/mysterium/openvpn/icsopenvpn/0.7.55-myst-gen3/icsopenvpn-0.7.55-myst-gen3.aar
Bytes: 34,772,848
SHA-256: b9a95ca5a0259c3dcf846cbb02b63ee942262e03997da3f906093298dfca1938
Build script SHA-256: d30d6639e89e40e29de56316ada53f629d5d5f13ea0d93e940a87712cba6336f
Repackaging patch SHA-256: fe0c474e872339ebc67ceb88f360b2789369dc2d7e04573282b84a6e532f0aec
Generation patch SHA-256: 3e0325bcfcadfb07255de416251f25370d93780cff30a2387ec4e7d3bcbbc4ff
Focused native generation suites: 70 tests, 0 failures, 0 errors, 0 skipped
Complete upstream native suite: 94 tests, 0 failures, 0 errors, 0 skipped
Dart native-operation contract: 8 tests passed
Android plugin suites: 108 tests, 0 failures, 0 errors, 0 skipped
  flutter_vless_android: 67
  openvpn_dart: 41
Complete Dart suite: 00:21 +354: All tests passed!
Scoped analysis: 51 issues, 0 errors (6 warnings + 45 deprecation infos), exit code 2
```

The AAR was rebuilt from fresh `schwabe/ics-openvpn` tag `v0.7.55`, commit `f9e66b2845b03e5f67b81b8c0613e829a5484383`, with all submodules pinned. Independent verification confirmed all four ABIs, `libopenvpn.so`, `libovpnexec.so`, and `libovpn3.so` in each ABI, zero launcher-resource entries, the generation-aware AIDL/service/management APIs, and `zipalign -c -P 16 4`. The classes policy confirms `OpenVPNThread.class` and `OpenVPNService.class` are present while `OpenVPNThreadv3.class` is absent. Full provenance is in `packages/openvpn_dart/android/localmaven/PROVENANCE.md`.

The root Android integration harness exposed and fixed two Kotlin defects: `cancelOperation` exposed an internal coordinator type, and an untagged cancellation with no native generation attempted to bind/call the native service with `null`. Untagged local teardown now completes without a native generation and the compiler enforces the subsequent AIDL call's non-null generation. The AAR build script's alignment check was corrected to include zipalign's mandatory `4` argument; the contract test was observed RED before the script fix and GREEN afterward.

### Historical gen3-integrated release APK — STALE

```text
Command: /Users/macbookm1pro/fvm/versions/3.50.0/bin/flutter build apk --release --no-pub
Result: exit 0; ✓ Built build/app/outputs/flutter-apk/app-release.apk (65.9MB) in 100.2s
Path: /Users/macbookm1pro/BULBVPN-worktrees/principal-vpn-architecture/build/app/outputs/flutter-apk/app-release.apk
Bytes: 65,893,467
Modified: 2026-11-28T18:17:10+0330
SHA-256: a26403e6400aea815f4ccf864527e0a483a8ee484ecd17aa9bfd8c35f99a51a0
Source commit: 4abac78d41e6d3c895215d47e648c07648d0db2f
Source branch: feat/principal-vpn-architecture
Package/version: app.bulbvpn.com / 1.2.0+22
ABI: arm64-v8a; min SDK 24; target/compile SDK 36
Signing: debug-key fallback; APK Signature Scheme v2 verified
Signer certificate SHA-256: 7a1dab79392f87a01e5af080fa4457dcfdf408d9e2abafef91a7bf308b86e4aa
Native libraries (12): libapp.so, libdatastore_shared_counter.so, libflutter.so,
  libopenvpn.so, libosslspeedtest.so, libosslutil.so, libovpn3.so,
  libovpnexec.so, libovpnutil.so, libsoftether_jni.so, libtun2socks.so, libxray.so
```

The build emitted non-fatal future Flutter/Gradle/Kotlin compatibility, obsolete Java 8, and deprecated-API warnings. The previous 65,883,015-byte APK with SHA-256 `5a52113b00f43d866b20c1e4a9af0d27e7de6192e0ecbe894db3cbce6b59b594` is stale. This gen3 APK predates the callback-lock, generation-claim, failed-start cleanup, and stale-statistics changes; its generated `build/` output was removed during disk recovery. It is retained only as historical host evidence and was never physically accepted.

### Verification boundary

Residual review remains for outer `VpnStatus.GENERATION_LOCK` duration around cold-start notification publication, some abort paths, invalid-generation `stopSelf(startId)`, and a management stop near accepted-socket publication; dedicated generation-claim rejection and full config-output-failure start-integration tests; full UI-flavor compile/runtime behavior; device rotation and process recreation. The modified OpenVPN3 Java source compiles separately against skeleton classes, which does not make the shipped skeleton AAR an OpenVPN3 runtime.

No device was attached at the latest `adb devices -l` check. Installation and the SORATHIYAS/Irancell physical matrix remain BLOCKED. Phase 1 and the overall goal remain OPEN.

---

## OpenVPN callback-lock and gen4 integration, 28 Nov 2026

This section supersedes the gen3 artifact identity and test counts above. It does not supersede the open physical gate. Android production dialled REALITY/XHTTP only at that time; this work hardens the vendored OpenVPN backend without reintroducing an Android fallback.

### Confirmed defects and applied approaches

| Severity | Defect | Applied approach | Evidence/status |
|---|---|---|---|
| High | State, byte-count, profile, profile-version, and log callbacks could execute while `VpnStatus.class` was held, allowing listener re-entry or slow callbacks to block ownership/stop work | Add dedicated callback serialization locks, keep state/ownership mutation atomic under the generation monitor, snapshot listeners there, and dispatch outside it; use callback-lock → generation-lock ordering | RED/GREEN lock-scope regressions and 107-test native suite pass; posted receiver registration, process-thread startup, and outer logging lock holders remain under audit |
| High | Generation ownership claim could mix ownership mutation with profile persistence/listener callbacks under the global monitor | Claim candidate ownership under process → generation locking, then perform profile persistence and connected-profile callbacks outside the generation monitor; candidate state is not published before a successful claim | Host regressions pass; dedicated generation-claim rejection integration coverage remains open |
| High | REALITY failed-start cleanup could throw and replace the original dial/cancel/timeout result, or release retryable ownership incorrectly | Centralize cleanup, log cleanup failure without replacing the original result, and clear notification state only after successful owned native teardown | Dart regression covers cleanup failure followed by a successful retry; full 356-test suite passes |
| Medium | OpenVPN traffic statistics from an old operation could be accepted after a replacement started | Capture the active operation ID before the native call and reject the result if ownership changes while awaiting it | Dart stale-statistics regression passes |
| Build environment | Native AAR packaging and release APK metadata merge failed with `No space left on device` | Confirm the filesystem had 137 MiB free after the failed APK attempt, preserve required native/test/artifact evidence, remove only session-created regenerable build checkouts/outputs, then rerun the exact build | Gen4 clean AAR build passed; gen4 APK rebuild is recorded below; no Gradle cache, source checkout, signing material, or user work was deleted |

### Gen4 source-built AAR and host integration evidence

```text
Coordinate: network.mysterium.openvpn:icsopenvpn:0.7.55-myst-gen4
AAR: packages/openvpn_dart/android/localmaven/network/mysterium/openvpn/icsopenvpn/0.7.55-myst-gen4/icsopenvpn-0.7.55-myst-gen4.aar
Bytes: 34,775,135
SHA-256: b41e710bc34833c4a5d04789a5350bab2e0b4beda86d34310194410f965d28aa
Build script SHA-256: 07e3ce3911ef96c0754dfe110c855b9547f4cb5c5f614abd7b580ec4b1818ccb
Repackaging patch SHA-256: fe0c474e872339ebc67ceb88f360b2789369dc2d7e04573282b84a6e532f0aec
Generation patch SHA-256: c1248abac01d08871a3bbfe6259be81fdc7a157761d5e84a59e75676b4df37bd
Focused native generation suites: 83 tests, 0 failures, 0 errors, 0 skipped
  OpenVPNGenerationIsolationTest: 68
  VpnStatusGenerationTest: 15
Complete source-built native suite: 107 tests, 0 failures, 0 errors, 0 skipped
Complete Dart suite: 00:20 +356: All tests passed!
Android plugin suites: BUILD SUCCESSFUL in 36s; 108 tests, 0 failures, 0 errors, 0 skipped
  flutter_vless_android: 67
  openvpn_dart: 41
Scoped analysis: 51 issues, 0 errors (6 warnings + 45 deprecation infos), exit code 2
```

The AAR was rebuilt from fresh `schwabe/ics-openvpn` tag `v0.7.55`, commit `f9e66b2845b03e5f67b81b8c0613e829a5484383`, with submodules pinned. Independent ZIP inspection confirmed all four ABIs; `libopenvpn.so`, `libosslspeedtest.so`, `libosslutil.so`, `libovpn3.so`, `libovpnexec.so`, and `libovpnutil.so` in each ABI; zero launcher-resource entries; generation-aware Java APIs; and skeleton policy (`OpenVPNThread.class` and `OpenVPNService.class` present, `OpenVPNThreadv3.class` absent). Independent `zipalign -c -P 16 4` passed. Full provenance is in `packages/openvpn_dart/android/localmaven/PROVENANCE.md`.

### Historical gen4-integrated release APK

```text
Command: /Users/macbookm1pro/fvm/versions/3.50.0/bin/flutter build apk --release --no-pub
Result: exit 0; ✓ Built build/app/outputs/flutter-apk/app-release.apk (65.9MB) in 9.0s
Path: /Users/macbookm1pro/BULBVPN-worktrees/principal-vpn-architecture/build/app/outputs/flutter-apk/app-release.apk
Bytes: 65,891,963
Modified: 2026-11-29T00:54:11Z
SHA-256: d869d8ce04a15e9ba614083d130054e70292839568ee76c6bc4a0c2be26c3bf2
Source commit: 4abac78d41e6d3c895215d47e648c07648d0db2f
Source branch: feat/principal-vpn-architecture (uncommitted remediation; not commit-pinned)
Package/version: app.bulbvpn.com / 1.2.0+22
ABI: arm64-v8a; min SDK 24; target/compile SDK 36
Signing: existing BULBVPN release key; APK Signature Scheme v2 verified
Signer certificate SHA-256: 06318180da27dae17c06012f8c610a9a18c7f6571989824c7dfb9ba9298976f4
Native libraries (12): libapp.so, libdatastore_shared_counter.so, libflutter.so,
  libopenvpn.so, libosslspeedtest.so, libosslutil.so, libovpn3.so,
  libovpnexec.so, libovpnutil.so, libsoftether_jni.so, libtun2socks.so, libxray.so
Gen4 AAR comparison: all six packaged OpenVPN libraries byte-match the gen4 AAR
Historical check: zipalign -c -P 16 4 passed; storage/offset compliance was not independently proven for these stale bytes
```

The first same-source build after disk recovery exited 0 but used the debug signing fallback because the worktree had no `key.properties`; its SHA-256 `18c985852fdfded04c3642118d791a64e8573ff64dd8d7d1710b2d7346c91c40` is retained only as build-history evidence. The accepted host artifact above was rebuilt with the primary checkout's existing release configuration through an ignored symlink. No signing secret or keystore content was copied into documentation or logs. This APK is release-signed but not release-approved: no device is attached, and the installed package's signer must be checked before any no-data-loss upgrade.

### Historical gen4-integrated release AAB

```text
Command: /Users/macbookm1pro/fvm/versions/3.50.0/bin/flutter build appbundle --release --no-pub
Result: exit 0; ✓ Built build/app/outputs/bundle/release/app-release.aab (95.5MB) in 9.1s
Path: /Users/macbookm1pro/BULBVPN-worktrees/principal-vpn-architecture/build/app/outputs/bundle/release/app-release.aab
Bytes: 95,500,540
Modified: 2026-11-29T00:54:56Z
SHA-256: 3087ea2bbd50cf2228decfff1acf0f6f54d7721e983eb775321bacd545922c59
Source: feat/principal-vpn-architecture at 4abac78d41e6d3c895215d47e648c07648d0db2f with uncommitted remediation
Package/version: app.bulbvpn.com / 1.2.0+22 (BundleTool manifest extraction)
ABI/min/target/compile SDK: arm64-v8a / 24 / 36 / 36
Signer certificate SHA-256: 06318180da27dae17c06012f8c610a9a18c7f6571989824c7dfb9ba9298976f4
ZIP integrity: 739 entries, all CRCs pass
APK/AAB native libraries: 12/12 byte-identical
BundleTool 1.18.3 validate --bundle=...: exit 0
jarsigner -verify: exit 0
jarsigner -verify -strict with exported release certificate trusted: exit 0
```

The AAB uses the same release certificate as the accepted APK. Default strict JAR verification exits 4 only because that self-signed certificate is not in the JDK trust store; a temporary truststore containing the exact exported public certificate makes strict verification exit 0. JDK `JarFile`/`JarInputStream` metadata and POSIX-attribute warnings remain, but ZIP CRC checks and official BundleTool validation pass. No private key entered the truststore. The AAB is not store-uploaded or physically accepted, and the CI Play package/version blockers below remain open.

### Release workflow identity blocker

| Severity | Defect | Required approach | Evidence/status |
|---|---|---|---|
| High | Google Play upload still targets `de.unboundtech.defyxvpn` instead of `app.bulbvpn.com` | Correct the workflow package identity and verify the Play Console package/service-account binding before any upload | `.github/workflows/build.yml:190`; app Gradle/Firebase/manifest use `app.bulbvpn.com`; not changed pending explicit CI-change approval |
| Medium | `scripts/build_ci.sh` auto-increments the patch version, so checkout version is not necessarily released version | Capture version/versionCode and artifact hash after the CI mutation step; do not assume `1.2.0+22` for workflow output | `scripts/build_ci.sh:149-152`; local direct build remains `1.2.0+22` |

### Verification boundary

Residual review remains for posted device-state receiver registration, process-thread startup under locks, and logging invoked by an outer `VpnStatus.class` lock holder; dedicated generation-claim rejection and full config-output-failure start-integration tests; full UI-flavor compile/runtime behavior; old-core termination timeout; device rotation and process recreation. The modified OpenVPN3 Java source compiles separately against skeleton classes, which does not make the shipped skeleton AAR an OpenVPN3 runtime.

No device was attached at the latest `adb devices -l` check. Installation and the SORATHIYAS/Irancell physical matrix remain BLOCKED. Phase 1 and the overall goal remain OPEN.

---

## Native lifecycle, notification provenance, and gen5 integration, 29 Nov 2026

This section supersedes the gen4 current-artifact and test-count claims above. Historical gen3/gen4 sections intentionally retain their original evidence. Android production dialled REALITY/XHTTP only at that time; the vendored OpenVPN work is lifecycle and packaging hardening, not permission to restore an Android OpenVPN fallback.

### Confirmed defects and applied approaches

| Severity | Defect | Applied approach | Evidence/status |
|---|---|---|---|
| High | Process publication and generation claim could race so a new owner reset TUN/management fields still in use | Serialize publication, stop-marker acquisition, ownership claim, and teardown with a process lock using process → generation ordering; start the wrapper thread after releasing the generation monitor while retaining the process lock | Focused host regressions pass; physical/runtime isolation remains unproven |
| High | Management writes, accepted-socket handoff, ancillary-FD transmission, TUN requests, and socket protection could race stop or replacement | Make socket/shutdown state visible across threads, serialize writes per management thread, use two-phase accepted-socket publication, close ancillary descriptors in `finally`, handle `OPENTUN`/`PROTECTFD` outside the global generation lock, reject stale descriptors, and close management sockets before SIGINT | Blocked-writer stop, DNS acknowledgement, socket-protection, and stale-TUN regressions pass |
| High | A replacement could claim ownership while the previous OpenVPN process was still alive | Add exact-instance replacement stop, fail closed on refusal/non-thread/interruption/still-alive join, and allow only bounded five-second termination before candidate ownership | Helper-level RED/GREEN; old-core timeout and physical runtime remain open |
| High | Device-state receiver replacement/unregistration could race ownership loss | Serialize receiver replacement and teardown with a dedicated lock, check generation and exact management ownership before/after registration, immediately unregister a loser, and always attempt listener removal/unregistration during teardown | Focused host regressions pass; posted-registration interleavings remain under review |
| High | TUN establishment held the global generation monitor and could publish a descriptor after ownership changed | Snapshot generation/config/profile under ownership, clear the pending config, establish outside the monitor, then revalidate generation before publication; close a stale descriptor without `needok` | RED/GREEN plus mutation evidence; physical establishment remains open |
| High | Failed native worker teardown could release TUN/session/notification ownership or permit proxy transition while resources remained | Stop service-owned tun2socks before Xray workers; retain TUN/config/runtime files/token/foreground protection when either boundary returns false; publish DISCONNECTED and disarm profiles only after successful deactivation; do not destroy the service after failed STOP cleanup | Native host regressions pass; a later user STOP can retry without an unlimited cleanup loop |
| High | Notification verification could accept an acknowledgement after native proof was revoked | Bind Dart and native verification revisions, reject delayed same-revision updates, reread native revision after acknowledgement, and require active/native-ready/positive-session/exact-revision native updates | Deterministic revocation-during-acknowledgement regression passes |
| High | Notification Cancel became unroutable after app-initiated native teardown failed and advanced the engine generation | Retain the native token, forward only parseable `DISCONNECTED_NOTIFICATION:<token>` control events across a stale engine generation, suppress ordinary stale statuses, resolve the current app session in the controller, and validate generation/session/token in the engine before acknowledgement | Observed RED with the native token retained and UI stuck Disconnecting, then GREEN after the fix; notification-origin teardown is definitive native cleanup proof |
| High | Rejected restored-tunnel verification cleared persistence and published Disconnected even when native cleanup failed | Fail closed on REALITY/SoftEther/OpenVPN cleanup errors: retain the session snapshot and native notification token, publish Error/Failed, and publish Disconnected only after owned native teardown succeeds | Regression forced a successful external probe, rejected notification confirmation, and throwing native stop; RED expected Error but observed Disconnected, GREEN after fix; full suite at that checkpoint passed 362 tests (superseded by 372 above) |
| Medium | Documentation/source contracts still named the old controller singleton stop and gen4 AAR | Update expectations to `_realityEngine.stop()` and `0.7.55-myst-gen5` | Repaired contract files passed 52/52; complete suite below is green |

### Gen5 source-built AAR and host integration evidence

```text
Coordinate: network.mysterium.openvpn:icsopenvpn:0.7.55-myst-gen5
AAR: packages/openvpn_dart/android/localmaven/network/mysterium/openvpn/icsopenvpn/0.7.55-myst-gen5/icsopenvpn-0.7.55-myst-gen5.aar
Bytes: 34,778,105
SHA-256: 0f55fb1efe3fbf24082d90e883c7f4db1ea06c0317aec19c65aacac2cc40866b
Build script SHA-256: 40b0b07bbbae7549ee2ee1c0eb1853b69314fc0295f6604eb2ae4004b0111635
Repackaging patch SHA-256: fe0c474e872339ebc67ceb88f360b2789369dc2d7e04573282b84a6e532f0aec
Generation patch SHA-256: 221ff2989a3830fc350f1b7965f304f4366f4d02b216363eb4e8580b06cf4e2c
Focused native generation suites: 91 tests, 0 failures, 0 errors, 0 skipped
  OpenVPNGenerationIsolationTest: 76
  VpnStatusGenerationTest: 15
Complete source-built native suite: 115 tests, 0 failures, 0 errors, 0 skipped
Complete Dart suite at that historical checkpoint: 00:21 +362: All tests passed! (superseded by the 372-test result above)
Android plugin suites: BUILD SUCCESSFUL in 36s; 108 tests, 0 failures, 0 errors, 0 skipped
  flutter_vless_android: 67
  openvpn_dart: 41
Whole-repository flutter analyze --no-pub: 51 diagnostics, 0 errors, exit 1
  6 existing warnings + 45 Material/Cupertino deprecation infos
Lifecycle-scoped analysis: 6 modified lifecycle/regression files, 0 issues, exit 0
```

The AAR was rebuilt from pinned `schwabe/ics-openvpn` tag `v0.7.55`, commit `f9e66b2845b03e5f67b81b8c0613e829a5484383`, with pinned submodules. Independent verification confirmed four ABIs; `libopenvpn.so`, `libosslspeedtest.so`, `libosslutil.so`, `libovpn3.so`, `libovpnexec.so`, and `libovpnutil.so` in every ABI; generation-aware APIs; zero launcher-resource entries; skeleton policy (`OpenVPNThread.class` and `OpenVPNService.class` present, `OpenVPNThreadv3.class` absent); and `zipalign -c -P 16 4`. Full provenance and reproduction are in `packages/openvpn_dart/android/localmaven/PROVENANCE.md`.

### Previous gen5-integrated release APK — STALE; FILE ABSENT

```text
Command: /Users/macbookm1pro/fvm/versions/3.50.0/bin/flutter build apk --release --no-pub
Result: exit 0; ✓ Built build/app/outputs/flutter-apk/app-release.apk (65.9MB) in 47.6s
Path: /Users/macbookm1pro/BULBVPN-worktrees/principal-vpn-architecture/build/app/outputs/flutter-apk/app-release.apk
Bytes: 65,892,615
Modified: 2026-11-29T00:21:58Z
SHA-256: 0e5173d39d020eb97f3aab84e00fb97f2758c05380977ade5cf9a0192a7e8362
Source commit: 4abac78d41e6d3c895215d47e648c07648d0db2f
Source branch: feat/principal-vpn-architecture (uncommitted remediation; not commit-pinned)
Package/version: app.bulbvpn.com / 1.2.0+22
ABI: arm64-v8a; min SDK 24; target/compile SDK 36
Signing: existing BULBVPN release key; APK Signature Scheme v2 verified; v1/v3/v3.1/v4 false
Signer certificate SHA-256: 06318180da27dae17c06012f8c610a9a18c7f6571989824c7dfb9ba9298976f4
ZIP integrity: 725 entries; all CRCs pass
Native libraries (12): libapp.so, libdatastore_shared_counter.so, libflutter.so,
  libopenvpn.so, libosslspeedtest.so, libosslutil.so, libovpn3.so,
  libovpnexec.so, libovpnutil.so, libsoftether_jni.so, libtun2socks.so, libxray.so
Gen5 AAR comparison: all six packaged OpenVPN/OpenSSL libraries byte-match the gen5 AAR
APK/AAB native comparison: 12/12 byte-identical
Historical check: zipalign -c -P 16 4 passed; storage/offset compliance was not independently proven for these stale bytes
```

The build reused the primary checkout's existing release-signing configuration through an ignored temporary symlink. The symlink was confirmed absent after both builds; no secret values were copied. This is a release-signed host artifact, not release approval or physical-network proof. Installation must first verify the installed package signer; no data may be cleared to resolve a signature mismatch.

### Previous gen5-integrated release AAB — STALE; FILE ABSENT

```text
Command: /Users/macbookm1pro/fvm/versions/3.50.0/bin/flutter build appbundle --release --no-pub
Result: exit 0; ✓ Built build/app/outputs/bundle/release/app-release.aab (95.5MB) in 9.5s
Path: /Users/macbookm1pro/BULBVPN-worktrees/principal-vpn-architecture/build/app/outputs/bundle/release/app-release.aab
Bytes: 95,501,949
Modified: 2026-11-29T00:22:25Z
SHA-256: 128cff09fea64f200912b9842cdc48694ea0d2391c152de4613de2d235666325
Source: feat/principal-vpn-architecture at 4abac78d41e6d3c895215d47e648c07648d0db2f with uncommitted remediation
Package/version: app.bulbvpn.com / 1.2.0+22 (BundleTool manifest extraction)
ABI/min/target/compile SDK: arm64-v8a / 24 / 36 / 36
Signer certificate SHA-256: 06318180da27dae17c06012f8c610a9a18c7f6571989824c7dfb9ba9298976f4
Signature algorithm: SHA256withRSA
ZIP integrity: 739 entries; all CRCs pass
APK/AAB native libraries: 12/12 byte-identical
BundleTool 1.18.3 validate --bundle=...: exit 0
jarsigner -verify: exit 0
jarsigner -verify -strict with exact exported public release certificate trusted: exit 0
```

Untrusted `jarsigner -verify -strict` exits 4 because the self-signed release certificate is absent from the JDK trust store. Trusting only the exact exported public release certificate makes strict verification exit 0; no private key entered the temporary truststore. JDK JAR-stream metadata warnings (POSIX attributes and `JarFile`/`JarInputStream` entry-signature inconsistencies) remain recorded. The AAB is structurally validated but not store-uploaded or physically accepted.

### Previous gen5-integrated release APK — STALE

```text
Command: /Users/macbookm1pro/fvm/versions/3.50.0/bin/flutter build apk --release --no-pub
Result: exit 0; ✓ Built build/app/outputs/flutter-apk/app-release.apk (65.9MB) in 83.3s
Path: /Users/macbookm1pro/BULBVPN-worktrees/principal-vpn-architecture/build/app/outputs/flutter-apk/app-release.apk
Bytes: 65,892,611
Modified: 2026-11-29T00:03:51Z
SHA-256: a36574ac02723d5171a0b47b4c199abdaf27992b9c00333540adbc9f7fd1d367
Source commit: 4abac78d41e6d3c895215d47e648c07648d0db2f
Source branch: feat/principal-vpn-architecture (uncommitted remediation; not commit-pinned)
Package/version: app.bulbvpn.com / 1.2.0+22
ABI: arm64-v8a; min SDK 24; target/compile SDK 36
Signing: existing BULBVPN release key; APK Signature Scheme v2 verified
Signer certificate SHA-256: 06318180da27dae17c06012f8c610a9a18c7f6571989824c7dfb9ba9298976f4
ZIP integrity: all CRCs pass
Native libraries (12): libapp.so, libdatastore_shared_counter.so, libflutter.so,
  libopenvpn.so, libosslspeedtest.so, libosslutil.so, libovpn3.so,
  libovpnexec.so, libovpnutil.so, libsoftether_jni.so, libtun2socks.so, libxray.so
Gen5 AAR comparison: all six packaged OpenVPN/OpenSSL libraries byte-match the gen5 AAR
Historical check: zipalign -c -P 16 4 passed; storage/offset compliance was not independently proven for these stale bytes
```

The build reused the primary checkout's existing release-signing configuration through an ignored temporary symlink; no secret values were copied and the EXIT trap removed the symlink. This is a release-signed host artifact, not release approval. Installation must first verify the installed package signer; no data may be cleared to resolve a signature mismatch.

### Previous gen5-integrated release AAB — STALE

```text
Command: /Users/macbookm1pro/fvm/versions/3.50.0/bin/flutter build appbundle --release --no-pub
Result: exit 0; ✓ Built build/app/outputs/bundle/release/app-release.aab (95.5MB) in 14.8s
Path: /Users/macbookm1pro/BULBVPN-worktrees/principal-vpn-architecture/build/app/outputs/bundle/release/app-release.aab
Bytes: 95,501,991
Modified: 2026-11-29T00:05:29Z
SHA-256: e92bcd6e0bcf53b5bb7059f9b535f9ecdd8bc5c174125f230fffe035c184ff80
Source: feat/principal-vpn-architecture at 4abac78d41e6d3c895215d47e648c07648d0db2f with uncommitted remediation
Package/version: app.bulbvpn.com / 1.2.0+22 (BundleTool manifest extraction)
ABI/min/target/compile SDK: arm64-v8a / 24 / 36 / 36
Signer certificate SHA-256: 06318180da27dae17c06012f8c610a9a18c7f6571989824c7dfb9ba9298976f4
ZIP integrity: 739 entries, all CRCs pass
APK/AAB native libraries: 12/12 byte-identical
BundleTool 1.18.3 validate --bundle=...: exit 0
jarsigner -verify: exit 0
jarsigner -verify -strict with exported release certificate trusted: exit 0
```

Untrusted `jarsigner -verify -strict` exits 4 because the self-signed release certificate is absent from the JDK trust store. Trusting only the exact exported public release certificate makes strict verification exit 0; no private key entered the temporary truststore. JDK JAR-stream metadata warnings and the absent RFC 3161 timestamp remain recorded. The AAB is structurally validated but not store-uploaded or physically accepted.

### Verification boundary

At the earlier 29 Nov 2026 checkpoint, device discovery returned an empty list and no current APK had yet been rebuilt. That artifact-absence statement is superseded by **Current artifact and physical gate, 29 Nov 2026** below: a signed current candidate now exists, but it remains uninstalled and physically NOT RUN on SORATHIYAS Wi-Fi and Irancell LTE-only. Emulator, compilation, manifest, and host-test evidence do not close those rows.

Residual native review includes posted receiver-registration interleavings, residual failed-stop consistency, full UI-flavor/OpenVPN3 runtime, old-core termination timeout, device rotation, and process recreation. The shipped skeleton AAR includes `libovpn3.so` but not `OpenVPNThreadv3.class`; persisted OpenVPN3 selection fails closed. The Google Play workflow package mismatch and post-mutation CI artifact identity also remain open. Phase 1, release approval, and the overall goal remain OPEN.

---

## Controller-owned liveness cleanup and single-flight stop, 29 Nov 2026

This section supersedes the 362-test and current-artifact claims above. Android production dialled REALITY/XHTTP only at that time; these changes harden the shared lifecycle without restoring SoftEther/OpenVPN Android fallback.

### Confirmed defects and applied approaches

| Severity | Defect | Applied approach | Evidence/status |
|---|---|---|---|
| High | REALITY notifier liveness/native-disconnect cleanup called the engine directly, then `_dropUnclean()`. A native stop exception could be swallowed and Disconnected could be published before owned teardown; the controller never set `_realityCleanupPending`, so recovery could dial over unresolved native ownership | `VpnController.initialize()` installs `_stopReality` as the notifier cleanup handler. The notifier enters Disconnecting, awaits controller-owned teardown, retains the owned snapshot and notification on failure, publishes Error/Failed, and clears only its owner snapshot after successful cleanup | Deterministic failure and success regressions pass; controller integration proves the fail-closed boundary |
| High | Two overlapping notifier liveness failures could each invoke native cleanup | Add `_realityCleanupInFlight`; native-disconnect and timer reconciliation both call the same coalesced `handleRealityLivenessFailure()` | Overlap regression observed `Expected: <1>`, `Actual: <2>` before the fix and passes after coalescing |
| High | Overlapping controller Stop/dispose/watchdog requests could each call `RealityEngine.stop()`, revoke the same notification twice, and allow an older completion to clear a newer cleanup failure | Add `_realityStopInFlight` and `_stopRealityOwned()`; only the controller updates `_realityCleanupPending`, with identity-checked completion cleanup | Controller overlap regression observed duplicate `[(41, 5), (41, 5)]` revocations before the fix and exactly `[(41, 5)]` afterward |

### Executed RED/GREEN evidence

Working directory: `/Users/macbookm1pro/BULBVPN-worktrees/principal-vpn-architecture`; Flutter 3.50.0.

1. Notifier cleanup bypass and overlap:

```bash
flutter test --no-pub test/connection_session_lifecycle_test.dart --reporter expanded
flutter test --no-pub test/connection_session_lifecycle_test.dart \
  --plain-name 'overlapping REALITY liveness failures share one cleanup' \
  --reporter expanded
```

RED after adding the public seam but before using the handler: cleanup count was `Expected: <1>`, `Actual: <0>` for both failure and success cases. The overlap case then failed `Expected: <1>`, `Actual: <2>`. GREEN after the controller-owned cleanup and coalescing changes: `00:00 +15: All tests passed!`.

2. Controller duplicate revocation:

```bash
flutter test --no-pub test/vpn_controller_disconnect_order_test.dart \
  --plain-name 'overlapping controller stops release the notification once' \
  --reporter expanded
```

The first setup attempt exposed an incomplete test fixture (`Expected: true`, `Actual: <false>`, followed by a 10-second timeout); after adding `prepareTunnelSession()`, the behavioral RED was:

```text
Expected: [(int, int):(41, 5)]
Actual: [(int, int):(41, 5), (int, int):(41, 5)]
```

GREEN after controller single-flight: `00:00 +1: All tests passed!`.

3. Controller fail-closed integration:

```bash
flutter test --no-pub test/vpn_controller_disconnect_order_test.dart \
  --plain-name 'notifier liveness cleanup uses the controller fail-closed boundary' \
  --reporter expanded
```

Result: `00:00 +1: All tests passed!`. The test forces native stop failure and observes Error/Failed, retained restore state, retained notification token 41, the controller cleanup-failure log, and no replacement native start.

4. Focused lifecycle/source-contract suite:

```bash
flutter test --no-pub \
  test/connection_session_lifecycle_test.dart \
  test/reality_engine_lifecycle_test.dart \
  test/vpn_controller_disconnect_order_test.dart \
  test/docs_vpn_issues_contract_test.dart \
  test/notification_stop_contract_test.dart \
  --reporter expanded
```

Result: `00:15 +80: All tests passed!`.

5. Fresh scoped analysis and complete suite:

```bash
flutter analyze --no-pub \
  lib/modules/core/vpn_controller.dart \
  lib/shared/providers/connection_state_provider.dart \
  test/connection_session_lifecycle_test.dart \
  test/vpn_controller_disconnect_order_test.dart

flutter test --no-pub --reporter expanded
```

Results: `Analyzing 4 items... No issues found!` and `00:17 +372: All tests passed!`.

### Superseded artifact and physical gate, 29 Nov 2026

The signed APK/AAB pair below was rebuilt after the lifecycle fixes and packaging correction, then superseded by the 30 Nov pair above:

```text
APK: 125,746,167 bytes
APK SHA-256: 720dfe5581adbe7c1cfe8a4b11e6470462df11c191f311d720c3b4b7153a407c
APK modified: 2026-11-29T16:59:44Z
AAB: 95,519,956 bytes
AAB SHA-256: 3e811b64b7611fb695ab3023ff157c60327b7aed482f9c48a5420c673e800f2b
AAB modified: 2026-11-29T16:59:54Z
Signer certificate SHA-256: 06318180da27dae17c06012f8c610a9a18c7f6571989824c7dfb9ba9298976f4
adb devices -l: List of devices attached
```

That APK passed APK v2 signature, ZIP CRC, merged-manifest `extractNativeLibs=false`, 12/12 stored-native/16-KiB-offset, 12/12 APK/AAB payload, and 6/6 gen5 AAR payload checks. That AAB passed BundleTool 1.18.3 validation and strict JAR verification with only its exported public release certificate trusted; the BundleTool-generated universal APK proved delivered native entries were stored and 16 KiB aligned. The consolidated rerun ended with `CONSOLIDATED ARTIFACT VERIFIER: PASS` for those then-current bytes. The first signed pair was rejected because legacy packaging compressed and misaligned all 12 native libraries even though `zipalign` passed. `useLegacyPackaging = false` and removal of forced manifest extraction fixed the defect. A follow-up wrapper also exposed a false-zero APK status; the final build checks each command and fresh artifact independently.

No physical device was attached. That APK was therefore NOT INSTALLED and every then-current-build SORATHIYAS/Irancell row plus P1-01 through P1-15 remained NOT RUN. Historical artifacts and host tests cannot close those rows. Phase 1, release approval, and the overall goal remain OPEN.

---

## SoftEther teardown correctness and certificate validation (30 Nov 2026)

**Scope:** Android legacy-tunnel cleanup and JNI security only. Android production
still dials Xray/REALITY/XHTTP and does not dial SoftEther or OpenVPN. This work
does not create a new Android SoftEther support claim.

### Symptoms and root causes

| Issue | Symptom / risk | Root cause | Resolution |
|---|---|---|---|
| Disconnect acknowledged before teardown | Dart/UI could observe a successful stop while native still owned the handle or TUN | `MainActivity` called the fire-and-forget service stop and immediately returned `result.success(null)` | The channel now awaits a bounded native teardown future and returns an error on failure |
| Native disconnect failure was invisible | A failed `softether_disconnect()` could be reported as a successful stop | JNI `nativeStop` returned `void` and discarded the disconnect result | JNI now returns the disconnect code; `SOFTETHER_ERR_NOT_CONNECTED` (`-3`) is normalized only because destroy can safely proceed |
| Teardown could race `nativeConnect` | Querying or destroying a client while the handshake was on the stack could crash `libsoftether_jni.so` | Shutdown did not wait for `connectInFlight`, and session/fd reads were not consistently fenced | Added a generation-bound coordinator that requests stop, waits up to 20 seconds for the handshake, then disconnects, destroys, and closes TUN in order |
| Old service completion could clear a newer service | Static `instance` and native state could be cleared by stale completion | `onDestroy()` and shutdown completion mutated global state without identity checks | All completion cleanup now checks service/handle/generation identity before clearing state |
| Failed cleanup looked successful | UI could publish Disconnected and drop restore state while native remained alive | Kotlin/JNI exceptions were swallowed and the Dart wrapper had no meaningful native completion to await | Failures retain handle/TUN/persistence, publish Error/Failed, block redial/recovery, and remain retryable |
| TLS certificate verification was disabled | Legacy SoftEther cleanup/connect path could accept an untrusted peer | JNI explicitly called `softether_set_verify_certificate(c, false)` | Certificate validation is enabled and a source contract forbids disabling it |
| Connect acceptance raced shutdown | A new service start could clear `teardownPending` and replace `shutdownFuture` after stop had begun, allowing a connect to overwrite teardown state | `onStartCommand()` checked the stop flag early but later mutated shutdown state outside the same lock | `acceptConnect(host)` and `requestShutdown()` now synchronize on `shutdownLock`; the start path cannot clear or replace an in-progress shutdown |

### Approaches tried

1. **Timeout only — rejected.** A Dart timeout around the existing fire-and-forget
   channel call bounded the wait but still could not prove native teardown.
2. **Await the channel but swallow failures — rejected.** That improved timing but
   still allowed false success and premature state clearing.
3. **Awaited, generation-bound native state machine — implemented.** Native teardown
   is single-flight per handle and advances through `ACTIVE` → `DISCONNECTED` →
   `DESTROYED` → TUN close. A failed stage preserves progress for retry instead of
   repeating an already-successful destructive step.

### Implemented controls

- `SoftEtherTeardownCoordinator` serializes stop work, shares one in-flight future
  for concurrent stops on the same handle, checks ownership at every native
  boundary, and returns structured failure details.
- `SoftEtherVpnService` increments `sessionGeneration` when it claims a native
  handle, rejects new connects while `teardownPending` is true, and captures
  `(handle, generation)` for every teardown operation.
- Connect acceptance and shutdown share one `shutdownLock`. The final acceptance
  rechecks `teardownPending`, `connectInFlight`, and `running` before clearing or
  replacing shutdown state, so a late service start cannot cancel an active stop.
- `MainActivity` waits at most 32 seconds on its worker executor; the Dart wrapper
  waits 35 seconds. The shorter channel bound prevents an indefinite platform call.
- `closeTunLocked()` closes a duplicate descriptor first, then adopts/closes the
  original, and clears `tunFd` only after both operations succeed.
- The Dart controller treats SoftEther/OpenVPN cleanup failure as fail-closed:
  Error/Failed, retained session snapshot, no automatic recovery, no relay switch,
  and a later manual stop/connect can retry cleanup.
- `softether_destroy()` remains a void C API. Native destroy failure is therefore
  represented by a JVM/JNI exception, not a fabricated native error code.

### Executed RED/GREEN and regression evidence

The four new source contracts were run before the production changes and failed
against the old implementation:

```text
00:00 +0 -4: Some tests failed.
Failing tests:
  SoftEther teardown contract native stop returns the disconnect result to Kotlin
  SoftEther teardown contract SoftEther certificate validation is never disabled
  SoftEther teardown contract service teardown is awaited and failure-retaining
  SoftEther teardown contract disconnect channel reports teardown failure instead of early success
```

After the JNI/service/channel changes, those four contracts passed. A fifth
contract was then added for the independently discovered connect/shutdown race.
It failed against the old start path with `connect can clear teardownPending
after a stop has begun`, then passed after `acceptConnect(host)` used the same
lock as shutdown. The complete contract file passed 49/49:

```bash
flutter test test/docs_vpn_issues_contract_test.dart --reporter expanded
# 00:00 +49: All tests passed!
```

Fresh checkpoint commands and results:

```text
flutter test --reporter expanded
# 00:20 +389: All tests passed!

./gradlew :app:testDebugUnitTest :app:externalNativeBuildDebug --offline
# BUILD SUCCESSFUL in 13s; 8 coordinator tests, 0 failures/errors/skips

./gradlew :flutter_vless_android:testDebugUnitTest :openvpn_dart:testDebugUnitTest --offline
# BUILD SUCCESSFUL in 4s; 67 + 41 = 108 tests, 0 failures/errors/skips

cd packages/openvpn_dart && flutter test --reporter expanded
# Flutter 3.44.7; 00:00 +40: All tests passed!

flutter analyze --no-pub <five lifecycle/teardown files>
# Analyzing 5 items... No issues found!

git diff --check
# passed in both worktrees
```

The eight Android coordinator tests cover ownership loss during handshake,
concurrent-stop coalescing, successful ordered teardown, disconnect failure,
destroy retry, handshake timeout, TUN-close retry, and stale-session rejection.
These are deterministic host tests, not physical callback-provenance or carrier
proof.

### Artifact and physical impact

The signed APK/AAB pair was rebuilt on 30 Nov 2026 from the corrected source and
archived outside the disposable Gradle build directory. Independent verification
passed for signer/certificate identity, ZIP CRCs, package/version/SDK/ABI
metadata, 12/12 APK/AAB native equality, 6/6 gen5 AAR arm64 equality, APK v2
signing, APK native `ZIP_STORED` plus true 16 KiB data offsets,
`extractNativeLibs=false`, BundleTool 1.18.3 validation, strict AAB JAR
verification, and the BundleTool-generated universal APK's signature/storage/
alignment/payloads. Exact bytes and hashes are recorded at the top of this file.

`adb devices -l` currently returns an empty list. P1-01 through P1-15 on
SORATHIYAS and Irancell remain NOT RUN; Phase 1, TestFlight upload readiness, and
release approval stay OPEN.

---

## Initialization/disposal and stale relay-preference races (30 Nov 2026)

Two deterministic concurrency regressions were found after the teardown
checkpoint. Both could corrupt lifecycle ownership without necessarily breaking a
single-session happy-path test.

### 1. `VpnService` initialize/dispose race

**Symptom:** `initialize()` could return successfully after disposal occurred
while native initialization was still pending, yet the next `connect()` skipped
the required native initialization and failed.

**Root cause:** `_initialized` was set before native initialization completed.
Disposal could clear it while the first initialization was still on the stack;
a later initialize reused the stale `_initialization` future, whose completion
did not restore `_initialized`.

**Fix:** lifecycle generations invalidate pending initialization immediately.
Disposal is single-flight, initialize waits for an active disposal, invalidated
initialization retries only for a still-current caller, and `_initialized` is set
only after native initialization succeeds for the current generation.

**Executed RED/GREEN:**

```text
test/vpn_service_operation_lifecycle_test.dart
Expected: <2>
  Actual: <1>

After the fix:
00:00 +5: All tests passed!
```

### 2. Stale relay-preference writes

**Symptom:** an older verified session could overwrite the newer session's
`bulbvpn_last_good_server_v1` and `bulbvpn_last_ssl_v1` values.

**Root cause:** `_saveLastGood()` and `_saveLastSsl()` were unguarded.
`SharedPreferences` updates its in-memory cache synchronously before the platform
write completes, and delayed platform writes can complete out of order. A
post-write ownership check therefore detected staleness only after the stale
write had already occurred.

**Fix:** both relay-preference writes now share `_relayPreferenceTail`. Every
queued operation checks session ownership before preferences access and again
immediately before the write. Serialization prevents an older in-flight platform
write from landing after the newer session's write.

**Executed RED/GREEN:**

```text
Expected: '203.0.113.2'
  Actual:   '203.0.113.1'

Expected: 'relay-b.example.net'
  Actual:   'relay-a.example.net'

After the fix:
00:08 +2: All tests passed!
```

The controller lifecycle file then passed 20/20, the complete Dart suite passed
392/392, and scoped analysis reported no issues:

```text
flutter test test/vpn_controller_disconnect_order_test.dart --reporter expanded
# 00:08 +20: All tests passed!

flutter test --reporter expanded
# 00:21 +392: All tests passed!

flutter analyze --no-pub lib/modules/core/vpn_controller.dart \
  lib/shared/providers/connection_state_provider.dart \
  lib/modules/core/vpn_service.dart \
  test/vpn_controller_disconnect_order_test.dart \
  test/vpn_service_operation_lifecycle_test.dart
# Analyzing 5 items... No issues found!

adb devices -l
# List of devices attached
```

Residual review: direct relay-preference removals in cleanup paths and
`RelayMemory` read-modify-write operations are not yet serialized by this queue.
They remain review items; no unsupported claim is made that all preference races
are closed.

### Artifact and physical impact

The previous archived signed APK/AAB predated both fixes above and remains
STALE. A fresh signed pair was then built from current source and passed the
consolidated artifact verifier; its exact paths, hashes, signer, native/alignment
evidence, and source-manifest identity are recorded at the top of this file and
in the implementation worktree's `docs/release/RELEASE_READINESS.md`. P1-01
through P1-15 on SORATHIYAS and Irancell remain NOT RUN; Phase 1, TestFlight
upload readiness, and release approval stay OPEN.

---

## RelayMemory lost updates and stale cleanup removals (30 Nov 2026)

The initialization/disposal checkpoint explicitly left two concurrency paths
open. Deterministic regressions then reproduced six lost-update or stale-delete
failures before the fixes were applied.

### 1. `RelayMemory` read-modify-write races

**Symptom:** concurrent network-anchor, probe-stat, session-proof,
engine-health, and handshake-shape updates could overwrite one another. The
persisted JSON maps were updated with unguarded read-modify-write operations.

**Root cause:** `RelayMemory` stores five JSON maps in `SharedPreferences`.
Concurrent mutators could read the same old map and write only their own change.
Expired-entry cleanup in `recall()` also performed an unguarded deletion.

**Fix:** one process-local `_mutationTail` now serializes every mutator through
`_mutateMap()`, including `remember`, `forget`, `recordProbes`,
`recordSessionProof`, `recordThroughput`, `recordEngineOutcome`,
`recordHandshakeShape`, `_bumpStats`, and expired-entry removal. Expired cleanup
rechecks the current entry inside the serialized transaction before deleting it.
This is process-local serialization, not a cross-process compare-and-swap claim.

**Executed RED failures:**

```text
concurrent network anchors do not lose each other
Expected: '203.0.113.41'
  Actual: <null>

concurrent probe updates do not lose each other
Expected: contains all of ['wifi:wlan0:192.168.1|203.0.113.50', 'wifi:wlan0:192.168.1|203.0.113.51']
  Actual: ['wifi:wlan0:192.168.1|203.0.113.50']

concurrent session proofs do not lose each other
Expected: equals ['203.0.113.7', '203.0.113.52'] unordered
  Actual: ['203.0.113.7']

concurrent engine failures accumulate into one streak
Expected: true
  Actual: false

concurrent handshake shapes keep both networks
Expected: 'hellochrome_106_shuffle'
  Actual: ''
```

### 2. Stale cleanup could delete newer relay preferences

**Symptom:** a failed old session could resume inside relay-preference removal
after a newer session had saved its relay, then delete the newer values.

**Root cause:** the two direct `SharedPreferences.remove()` calls in cleanup
paths did not share the `_relayPreferenceTail` used by writes. Serialization of
writes alone therefore could not order removals against later writes.

**Fix:** both cleanup removals now use `_removeLastRelayPreferences()` and the
same `_relayPreferenceTail`. The queued operation rechecks session ownership
before preferences access, so a stale operation cannot begin after replacement.

**Executed RED assertion:**

```text
stale failed verification cannot remove newer relay preferences
Expected: not null
  Actual: null
reason: stale cleanup deleted last-good
```

After the fix the assertions confirm that `bulbvpn_last_good_server_v1` and
`bulbvpn_last_ssl_v1` both remain session B's values.

### Executed GREEN and artifact impact

```text
flutter test test/relay_memory_test.dart test/vpn_controller_disconnect_order_test.dart --reporter expanded
# 00:16 +51: All tests passed!

flutter test --reporter expanded
# 00:23 +398: All tests passed!

flutter analyze lib/modules/core/relay_memory.dart lib/modules/core/vpn_controller.dart \
  lib/modules/core/vpn_service.dart lib/shared/providers/connection_state_provider.dart \
  test/relay_memory_test.dart test/vpn_controller_disconnect_order_test.dart \
  test/vpn_service_operation_lifecycle_test.dart
# Analyzing 7 items... No issues found!
```

A fresh signed APK/AAB pair was built and independently verified after these
production Dart changes. The lifecycle-races pair and all earlier pairs are
STALE. The current pair's paths, hashes, signer, source manifest, native/alignment
evidence, and BundleTool-generated universal-APK evidence are recorded at the top
of this file and in the implementation worktree's
`docs/release/RELEASE_READINESS.md`.

`adb devices -l` returned an empty list after verification. P1-01 through P1-15 on
SORATHIYAS and Irancell remain NOT RUN; Phase 1, TestFlight upload readiness,
release approval, and the overall goal remain OPEN.

---

## Timeline of the worst regressions (short)

1. **IR Android LTE** — Connected with dead tunnel (handshake kill + wrong TUN + protect insufficient).
2. **Apple OpenVPN** — intermittent CONNECTED with TLS 1.0 pin; later passes all `VERIFY OK` then timeout.
3. **Fresh install OpenVPN-first** — only Mac SoftEther connected; iPhone / iPad / Android failed.
4. **Android SoftEther 8s cancel** — `-12` then fdsan; fixed by 28s budget + safe `closeTun`.
5. **Confirmation SoftEther-first** — all four attached devices Connected on `219.100.37.105`.
6. **Emulator, 2 Nov** — recovery redialled over an `analyzing` session and tore down a
   tunnel that had already moved 64 KiB; fixed by `holdsLiveSession()` at every decision point.
6. **Country pick hang (20 Oct)** — SoftEther escape + OpenVPN fail-fast; Android US pick and iPad auto SoftEther Connected.
