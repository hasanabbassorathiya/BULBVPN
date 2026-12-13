# Connection Solutions Log

Living record of the fixes being tried for BULBVPN, why they were needed, and
what the device evidence showed. Newest work is at the top of the attempt table.

Last updated: 2026-11-07

---

## Current status (short)

| Area | Status | Evidence |
|---|---|---|
| Android data path | **REALITY/XHTTP only, as of 2026-11-07** | SoftEther and OpenVPN are no longer dialled on Android; the measured rows below predate that change and describe the SoftEther path that still runs on Apple |
| Apple data path (SoftEther) | **Working** | `tun1` has RX/TX, `ping 1.1.1.1` ~600 ms; connect 10.2 s; `effective=219.100.37.11`, country `JP` |
| Android notification text | **Fixed and verified on device** | `Connected · encrypted tunnel`; removed on shutdown |
| Truthful connected/country state | **Working** | UI reads `connectedRelayProvider`, not the picker |
| Effective relay IP byte order | **Fixed and verified** | native network-order IP reversed before display; last-good now `219.100.37.11` |
| Stale black screen after restart | **Fixed** | `no_screenshot` flag cleared on startup |
| Last-good relay poisoning | **Fixed** | old `195.37.100.219` replaced by `219.100.37.11`; guarded on load |
| Auto relay ordering on IR carriers | **Open** | some public relays answer HTTP 404 / `-5` / `-4`; next-gen research says move off public relays |
| Relay port agility (992 / 1194) | **Fixed and verified on device** | 443 filtered → `217.138.212.62:992` connected in 12.6 s with live traffic; default 443 regression re-checked |
| REALITY relay fleet + real-data gate | **Working; fleet throttled on this network** | 512 KiB transfer required through the live TUN (128 KiB in 10 s floor); dead relays rejected with DNS/TLS/timeout reasons; exit IP read from `1.1.1.1/cdn-cgi/trace` |
| Per-network engine health (REALITY cooldown) | **Recorded, no longer gates the dial on Android** | The skip was measured when a fallback existed: 3 dead sessions → `REALITY skipped: recent sessions on this network carried no data` → SoftEther connected in 10.7 s. With one engine on Android, skipping was not a delay but a guaranteed failure for 20 minutes, so the streak still feeds relay ordering and no longer refuses the connect (§13) |
| End-to-end browsing over the chosen session | **Verified on device** | Chrome rendered `en.wikipedia.org` through the SoftEther tunnel; `tun1` moved 380,608 B in 25 s |
| Next-gen architecture research | **Complete** | `docs/research-vpn-architecture.md`: REALITY TCP/443 primary, Xray-core via `flutter_vless` |
| App crash during failing connect (native) | **Fixed and verified** | 5-minute AHS loop; crash buffer empty; stale client is no longer freed under a newer handshake |
| App killed by ANR during connect/cancel | **Fixed and verified on device** | ANR stack showed `nativeStop` on `main`; teardown is now off-thread; 6-minute AHS soak, same pid, no new ANR |
| AHS (censored Wi-Fi) reachability | **Open — transport problem** | 160 VPN Gate relays probed on AHS, 2 reachable, both rejected; public relay transport is filtered, see §12 |
| iOS / iPad runtime test | **Blocked** | iPad developer mode off; Blitz only lists simulators |
| macOS app runtime test | **Not yet run** | needs a signed/built macOS target and a real tunnel |
| IR mobile data (Irancell / Hamrah Aval) | **Waiting on device** | Wi-Fi path verified first |
| Launch/connect latency (ping storm) | **Fixed and verified on emulator** | launch sweep count 0; tap → first dial 4 ms; tap → CONNECTED 9.2 s (all native JP handshake) |
| Weak-tunnel detection (connected but dead) | **Implemented; forced-dead test passed** | 0 KiB / 8 s → exactly one automatic relay switch; second sample does not loop |

---

## Attempt log

| # | Symptom | Hypothesis | Change | Result |
|---|---|---|---|---|
| 1 | UI showed “Connected” after the tunnel was gone | Persisted status / engine replay | Engine status reconciled, terminal state clears relay, liveness watchdog | Fixed |
| 2 | Picker said one country, exit was another | UI inferred country from picker | `RelayTarget` + `connectedRelayProvider`; effective IP reconciled against catalog | Fixed |
| 3 | App black after force-stop / restart | `no_screenshot` persists `FLAG_SECURE` in prefs and re-applies it on activity attach | Disable screen security in notifier constructor; enable only for a live tunnel | Fixed |
| 4 | `nread_max=0B`, `tun0` RX stayed 0 | `softether_set_tunnel_fd()` called **before** connect, so the loop kept the pre-DHCP fd | Moved the fd attach after connect | Did not fix; `-9` adapter error when no fd |
| 5 | `SIGSEGV` in `softether_connect+972` | Second client created while the first client’s data loop was being torn down | Remove the second client | Crash avoided |
| 6 | Connect authenticated but returned `-9` (`SOFTETHER_ERR_ADAPTER`) | Adapter is built inside `connect()` from the fd configured at that moment | Create a placeholder TUN and set the fd **before** connect | Adapter initializes |
| 7 | Still `nread_max=0B` with the placeholder fd | After DHCP Android re-creates the VpnService interface; the placeholder fd is stale | Create the routed TUN after DHCP and call `softether_replace_tun_fd()` on the **same** client | **Traffic works** |
| 8 | Notification stayed on “Opening SSL tunnel” | Notification created once in `onStartCommand` and never updated | `updateNotification()` after `holdSession`; initial text `Connecting…` | Fixed in code, pending install |
| 9 | Every auto connect burned 30 s on `83.37.100.219` | Legacy last-good record had an IP but no country and was not in the catalog | Skip unverifiable last-good records; log and continue | Fixed in code |
| 10 | Manual relay `vpn132949429` returned HTTP 404 then `47.152.39.125` returned `-4` | Dead / wrong-protocol relays are still in the candidate list | Needs relay health filtering / proven-first ordering on IR | Open |
| 11 | Connected to `219.100.37.195` but UI/service showed `195.37.100.219` | Native returns `in_addr.s_addr` in network byte order; Kotlin formatted the integer as-is | `formatEffectiveIp(networkOrder) = formatIp(Integer.reverseBytes(networkOrder))` | **Fixed**; logcat `effective=219.100.37.11`, prefs updated |
| 12 | On a network that blocks TCP/443, every relay probes dead and the app never leaves Standby | VPN Gate relays serve the same SoftEther TLS handshake on 992 and 1194, so a 443-only probe throws away reachable relays | Probe 992/1194 for the shortlist when 443 is empty; thread `port` through target → probe → reachability cache → MethodChannel → `nativeCreate` → prefs/memory | **Fixed**; with `iptables REJECT tcp/443`: 0/3 on 443 → 2/6 alternates → `217.138.212.62:992` connected in 12.6 s, RX 1.2 MB, `ping 1.1.1.1` 0% loss |
| 13 | Native `SIGSEGV` in `softether_connect+972`; app died with no Java exception during failing AHS connects | A previous attempt's timeout/shutdown freed the shared `client` field after a newer attempt had already assigned its own handle | Stale-handle-scoped release (`client == stale`), claim `connectInFlight` in the same lock that assigns `client`, never destroy while a handshake is on the stack | **Fixed**; 5-minute AHS loop, crash buffer empty |
| 14 | App vanished during connect/cancel on AHS; `exit-info` showed `reason=6 (ANR)` | `MainActivity` ran `SoftEtherVpnService.shutdown()` on the UI thread, and `shutdown()` held `sessionLock` through `nativeStop` | Run disconnect / engage-lockdown / kill-switch work on a background executor; detach the client under the lock and tear down outside it; `requestStop` offloads main-thread callers | **Fixed**; 6 rapid cycles + 6-minute soak, pid stable, 0 new ANRs |
| 15 | REALITY service reported CONNECTED, then carried no usable traffic | Readiness probe only echoes a token through the local TUN→tun2socks→Xray loop; it never touches the Internet | Add a live-TUN transfer gate: 512 KiB request, **128 KiB required within 10 s**; reject and penalise the relay when it fails | **Fixed**; PR/DE/EE/HK/US/UA rejected as dead; IT accepted 33 KB then stalled and was rejected |
| 16 | A fleet that cannot pass the gate burns 3 × 30–45 s before SoftEther runs | Failure state was per-relay only, so every connect re-explored the same dead fleet | Session-level engine health per network: 3 dead sessions → 20-minute REALITY skip; success resets; network change resets; a pinned relay bypasses | **Fixed**; cycle 4 logged the skip and SoftEther connected in 10.7 s |
| 17 | Only one relay was remembered per network | A single last-good entry cannot express a fleet with different censorship exposure | Per-network scored fleet: pinned first, then `RelayMemory.orderByHistory` (probe history, dial failures, RTT), up to 3 dials per session | **Implemented and exercised in logs** |
| 18 | Users waited through pings every time they opened the app | Launch, resume, and network change recomputed TLS latency for the whole catalog (106 relays, later 201) | Sweep only when the server sheet is opened while idle; connect calls `stopProbing`; background warm probe capped at 3 relays, no sweep | **Fixed**; launch log count 0; on-demand sweep `41/201`; connect produced no further ping logs |
| 19 | The first dial waited for 8–16 TLS handshakes even when the network had already proved a relay | `_reachableSoftEther` probed every target before any native dial | Two-phase dial: network-memory / last-good / selected / warm relays dial immediately; probing runs only if those fail | **Fixed**; `Dialling proved relays without a probe` → dial 4 ms after the tap |
| 20 | Engine reported CONNECTED while the tunnel carried almost nothing | Nothing checked the data plane after SoftEther or OpenVPN adoption | 64 KiB download 2 s after adoption (8 s deadline); rate stored per network; < 24 KiB → one relay switch; measured zero ranked as the worst score | **Fixed**; forced-dead probe produced exactly one switch to a different relay |

---

## 1. Android dead data path (`nread_max=0B`)

### What was observed

```
tun0: RX 0   TX 151736 -> 192840
libsoftether: nread_max=0B nwrite_max=0B
Chrome: DNS_PROBE_FINISHED_NO_INTERNET
toybox nc -w 12 1.1.1.1 80 -> timeout
```

Android showed a perfect VPN interface and the SoftEther control channel was
authenticated. Only the packet path was dead.

### Root cause

The native API builds its packet adapter inside `softether_connect()` from the
fd that is configured at that moment.

- No fd before `connect()` → authentication succeeds, then
  `SOFTETHER_ERR_ADAPTER (-9)`.
- Placeholder fd before `connect()` → adapter succeeds, but the packet loop
  keeps the pre-DHCP interface. Android later replaces that interface with the
  server-assigned one, so the loop polls a stale fd forever.
- Creating a second client to “move” to the routed interface races the first
  client’s teardown and crashes inside `softether_connect()`.

`softether_set_tunnel_fd()` is documented as “call after connect()”; what the
header means is that the **final** fd must be attached after connect. The
adapter still needs a real fd at connect time. The correct sequence is therefore
placeholder → connect → DHCP → routed interface → `softether_replace_tun_fd()`.

### Implemented sequence

1. `openTun("10.211.254.2", 24, defaultRoute=false)` (placeholder).
2. `nativeSetTun(client, placeholder)`.
3. `nativeConnect()` (TLS 443 → VPN Gate auth → session).
4. Read the server-assigned IP/mask.
5. `openTun(assignedIp, prefix, defaultRoute=true)` (routed interface).
6. `nativeReplaceTun(client, routedFd)` on the **same** client.
7. Retire the old fd after 1.5 s (the packet thread may hold it for one poll).
8. `holdSession()` → liveness loop.

Source: `android/app/src/main/kotlin/app/bulbvpn/com/SoftEtherVpnService.kt`.

### Evidence that it works

```
tun1: 256589 bytes RX, 154485 bytes TX
ping 1.1.1.1: 64 bytes, ttl=56, 485 ms
Cloudflare CF-RAY: a4d839db7b18d55e-NRT
```

### Rules that stay

- Never create a second native client to change interfaces.
- Only retry plain-password auth on a real `-5` (`SOFTETHER_ERR_AUTH_FAILED`),
  on the same client. `-9` is an adapter error, not auth.
- Keep the 28 s SoftEther connect budget; an 8 s budget caused
  `-12 SOFTETHER_ERR_CANCELLED` followed by an fdsan abort.

---

## 2. Notification always said “Opening SSL tunnel”

### Cause

The foreground notification was built once in `onStartCommand` and never
updated. `holdSession()` changed the service state but not the notification.

### Fix

- Initial text: `Connecting…`
- After `holdSession()`: `Connected · encrypted tunnel`
- `shutdown()` already calls `stopForeground(STOP_FOREGROUND_REMOVE)`, so a
  disconnected tunnel cannot leave a stale “Connected” notification.

### Verify

```bash
adb -s 75cecce0 shell dumpsys notification --noredact \
  | grep -A 3 'pkg=app.bulbvpn.com' | grep -E 'android.title|android.text'
```

Expected while connected:

```
android.text=String (Connected · encrypted tunnel)
```

---

## 3. Stale / poisoned last-good relay

### Cause

`bulbvpn_last_ssl_v1` contained:

```json
{"dial":"83.37.100.219","sni":"public-vpn-97.opengw.net","code":"","name":""}
```

The IP was not in the catalog and had no country metadata. It led the auto plan,
so every connect spent a full timeout on a dead endpoint, and the UI could not
name the country.

### Fix

A remembered relay is only placed first when it is verifiable:

- it exists in the current catalog, **or**
- it has country metadata from a modern save.

Otherwise the controller logs and skips it, and the measured / proven list
leads. Source: `lib/modules/core/vpn_controller.dart` (`_softEtherTargets`).

---

## 4. Screen security (black screenshots)

`no_screenshot` stores `FLAG_SECURE` in `screenshot_pref.xml` and re-applies it
on every activity attach. A previous connected session therefore blacked out
the app even after the tunnel was gone.

Fix: `ConnectionStateNotifier` disables screen security at construction, enables
it only when the app-level status is `connected`, and disables it on
`disconnected` / `error` / `noInternet`.

Black `adb screencap` while genuinely connected is expected privacy behavior,
not a UI failure.

---

## 5. Relay health / manual attempt on the OnePlus

Observed at 16:43 while testing manually:

```
TLS connected with TLSv1.2
Hello response status: 404
result ok=false detail=connect code -5
...
service start host=47.152.39.125 sni=vpn132949429.opengw.net
result ok=false detail=connect code -4
```

`Hello response status: 404` means the endpoint answered HTTP, not the
SoftEther protocol. `-5` is an auth/protocol rejection and `-4` is a connection
failure. The tunnel implementation is not the problem in that attempt; the
selected relays are.

Open work:

1. Add a cheap protocol/health probe before a full SoftEther dial.
2. On Iranian carriers (ICMP filtered), put the proven JP relays
   (`219.100.37.105`, `219.100.37.179`) immediately after a verified last-good.
3. Keep bounded attempts so a dead relay cannot stall the whole connect.

---

## 6. iPad / Blitz

- Xcode sees the physical iPad: `f889c978da68960d60383775ae438215fd746301`
  (iPad6,11, iOS 16.7.16).
- Blitz’s simulator list contains only simulators (`iPhone 16 Pro`); it does not
  stream this physical iPad.
- `blitz-iphone` uses `simctl`, which rejects a physical UDID.
- iPad `developerModeEnabled` is `false` and WDA is not installed, so device
  automation/screenshot is unavailable.

To test the iPad end-to-end we need:

1. Developer Mode enabled on the iPad (Settings → Privacy & Security →
   Developer Mode, then reboot).
2. A signed development build installed on the iPad.
3. The SoftEther static library is device-arm64 only; simulator linking is not
   expected to work.

---

## 7. Effective relay IP was byte-swapped (fixed)

### What was observed

The service dialled `219.100.37.195`, but the UI/session reported
`195.37.100.219` — the same four octets in reverse order. The byte-swapped
address looked like a legitimately different relay, which made the
"connected relay" and country logic untrustworthy.

```
session label: JAPAN · 195.37.100.219
prefs:         {"dial":"195.37.100.219", ...}
```

### Root cause

`softether_get_effective_server_ip()` returns the IPv4 address as
`in_addr.s_addr`, which is in **network byte order** on the wire. Kotlin was
formatting that 32-bit integer as if it were host order:

```kotlin
// wrong: 219.100.37.195 -> 195.37.100.219
"${(ip ushr 24) and 0xFF}.${(ip ushr 16) and 0xFF}..."
```

The old code therefore reversed every octet. It only became visible once the
effective IP was read and displayed; previously the UI used the dialled host and
the bug was hidden.

### Fix

Reverse the bytes once, at the boundary:

```kotlin
private fun formatEffectiveIp(networkOrder: Int): String =
    formatIp(Integer.reverseBytes(networkOrder))

// ...
val effective = nativeEffectiveServerIp(handle)
if (effective != 0) formatEffectiveIp(effective) else ""
```

The raw native value stays network-order; only the display string is converted.
`formatIp()` remains a plain host-order formatter.

### Evidence

After installing the new APK and connecting:

```
[SoftEtherVpnService] effective relay 219.100.37.11 (dialed 219.100.37.195)
[SoftEtherVpnService] session up tun=10.245.51.105 effective=219.100.37.11
TLS 948 ms, auth 541 ms, total 10164 ms
```

Prefs after the successful connect:

```xml
<string name="flutter.bulbvpn_last_ssl_v1">
  {"dial":"219.100.37.11","sni":"public-vpn-47.opengw.net","code":"JP","name":"Japan"}
</string>
```

`219.100.37.11` is `public-vpn-47.opengw.net` in `data/vpngate.json`, so the
effective relay is a real, catalogued JP relay — not a byte-swapped ghost. The
old `195.37.100.219` record is gone.

### Why the effective relay is not always the dialled relay

VPN Gate can terminate a dialled IP on a different relay inside the same
operation. That is why the controller re-resolves the effective IP against the
catalog:

- Effective IP == dialled IP → keep the dialled target.
- Effective IP is a catalogued relay → use its hostname/country.
- Effective IP is unknown → clear country and show **Private relay**.
- Never show the dialled country when the effective relay is somewhere else.

### Verify

```bash
adb -s 75cecce0 logcat -d -v time -s 'BulbSoftEther:*' | grep -E 'effective relay|session up'
adb -s 75cecce0 shell "run-as app.bulbvpn.com cat shared_prefs/FlutterSharedPreferences.xml" \
  | tr '>' '>\n' | grep -A1 'bulbvpn_last_ssl_v1'
python3 - <<'PY'
import json
d=json.load(open('data/vpngate.json'))
rows=d if isinstance(d,list) else d.get('servers',[])
for r in rows:
    if (r.get('IP') or r.get('ip')) == '219.100.37.11':
        print(r.get('#HostName'), r.get('CountryShort'))
PY
```

---

## 8. Research outcome: next connection architecture

Full research, sources, decision matrix, config sketches, and phased plan:
**[`docs/research-vpn-architecture.md`](research-vpn-architecture.md)**.

### Decision in one paragraph

Move the primary path to **Xray-core via `flutter_vless`**, with **VLESS +
REALITY over TCP/443** first. Keep **XHTTP** as the "REALITY connects but gets
cut" fallback, **Hysteria2** as an opportunistic UDP upgrade, and
**SoftEther/OpenVPN** as legacy fallbacks behind the same supervisor. A paid
product cannot be built on public VPN Gate relays; they stay as a bootstrap
fallback until owned relays and a signed catalog exist.

**Superseded on Android, 2026-11-07.** Android now dials REALITY/XHTTP and
nothing else: SoftEther and OpenVPN are removed from that branch, and the
budget they used to reserve is spent exploring relays instead. The reason is
the whitelist study (arXiv 2507.14183) — Irancell and MCI forward only DNS/53,
HTTP/80 and HTTPS/443 and silently drop everything else, which is exactly the
SoftEther and OpenVPN control channel — plus the live report of the mobile
build spending its whole connect budget on handshakes that could never
complete and then reporting the same error the REALITY loop had already
established. Apple keeps SoftEther first with OpenVPN behind it until the
packet-tunnel extension is verified carrying REALITY; VPN Gate relays stay in
the product as that Apple fallback and as the catalog the health probes read.

### Why

- Iran's 2025–2026 filtering is layered: DNS poisoning, SNI filtering, TCP RST,
  IP allowlists, UDP/QUIC filtering, and protocol whitelisting. TCP/443 with a
  believable TLS handshake is the most survivable path.
- REALITY's client SNI is a benign camouflage site, not the relay's domain, so
  a banned free relay domain is not the problem. The server IP is what must be
  reachable.
- One Xray core covers REALITY, XHTTP, Hysteria2, Trojan, Shadowsocks, and
  WireGuard import. That removes the need to maintain three separate protocol
  stacks for the primary path.
- Xray's observatory + balancer can switch outbounds **inside the tunnel**,
  which is the only way to make failover feel instant without a new VpnService.
- The iOS packet tunnel has a **50 MiB** memory limit; REALITY RAW with minimal
  rules is the safe first target. XHTTP and large geo files are deferred until
  measured.

### What we will not do

- Use GitHub Actions as a VPN relay. It is ephemeral, monitored, and the
  Additional Product Terms prohibit unrelated workloads. Actions stays for
  build/test/sign/publish; scraping and health checks move to a Worker/VPS.
- Use sing-box in a closed-source paid app without accepting GPL obligations.
- Depend on domain fronting. Major CDNs have largely disabled it; ECH is
  optional hardening, not a bypass.
- Default to Hysteria2/WireGuard/UDP. Probe UDP first; fall back to TCP.
- Show a country or "Connected" before a data-path probe succeeds.

### Immediate next actions

1. Add `flutter_vless` and a `TunnelEngine`/`TunnelCoordinator` abstraction;
   keep SoftEther as the fallback on Apple only — Android went REALITY/XHTTP
   exclusively once the port whitelist explained why it could never dial.
2. Validate the packaged Xray-core with a REALITY profile (`xray run -test`,
   then a live handshake) on Android, iOS, and macOS.
3. Implement the pre-connect race and per-network last-good verification.
4. Wire Xray observatory + balancer + `fallbackTag`; expose the active outbound
   as `connectedRelay`.
5. Add a signed catalog and a multi-DoH resolver; move the hourly scraper off
   GitHub Actions.
6. Test Android Wi‑Fi ↔ mobile recovery, then IR mobile data on the second
   device; test iOS and macOS.

---

## 9. Relay port agility: 992 / 1194 when 443 is blocked

### What was observed

A network that drops TCP/443 makes the app look broken: every candidate fails
the TLS probe, the shortlist is empty, and the UI sits in Standby with no error.
The pre-probe code only knew port 443, so it could not distinguish "relay is
dead" from "this port is filtered".

Measured against the VPN Gate fleet, the same servers complete the SoftEther
TLS handshake on three listeners:

| Port | Result |
|---|---|
| 443 | TLS handshake, SoftEther session (primary) |
| 992 | TLS handshake, SoftEther session |
| 1194 | TLS handshake, SoftEther session |
| 995 | TCP accept, then EOF — a POP3S listener, not SoftEther |

The certificate is the same `CN=opengw.net` on every listener, so the SNI used
for 443 stays valid on the alternates. Port agility is therefore a genuine
evasion lever that needs no new dependency, no new server, and no protocol
change.

### Implemented

- `RelayTarget` carries `port` (default 443); `endpoint` renders `ip:port` only
  when the port is not the primary, keeping logs and the home screen quiet.
- `alternatePortTargets()` (`lib/modules/core/relay_port_agility.dart`) builds
  the 992/1194 list from the same shortlist, capped per port and deduped on
  `ip:port` so a relay already dialled on 992 is not re-added from its 443 twin.
- The controller probes the alternates **only when the 443 probe leaves the
  shortlist empty**, so the normal path pays no extra latency.
- Reachability is cached per listener (`ip:port`). A 992 success cannot mark the
  same IP warm on 443, and vice versa.
- `port` is threaded through the MethodChannel, `SoftEtherVpnService`
  (`EXTRA_PORT` / `PREF_PORT`), `nativeCreate(host, port, ...)`, the last-good
  relay record, and `RelayMemory`, so a reconnect after a restart dials the
  listener that actually worked.

### Evidence

Default port still works after the change:

```
service start host=115.179.206.241 port=443
CONNECTED via SoftEther 115.179.206.241 (JP) in 8.8 s
```

Forced alternate listener:

```
am start-foreground-service ... --ei port 992
service start host=217.138.212.62 port=992
native ret 0; tun1 RX 1.4 MB; ping 1.1.1.1 0% packet loss
```

Same for 1194, and `PREF_PORT=1194` persisted across a service restart.

Simulated 443 filtering with root `iptables`:

```
iptables -I OUTPUT -p tcp --dport 443 -j REJECT

[VpnController] SoftEther: 0/3 reachable on 443
[VpnController] SoftEther alternate ports: 2/6 reachable after 443 failed
  (217.138.212.62:992, 217.138.212.62:1194)
CONNECTED via SoftEther 217.138.212.62:992 in 12.6 s
tun1 RX 1.2 MB; ping 1.1.1.1 0% packet loss
```

Removing the rule restored the default 443 dial.

### Limits of this evidence

The block was simulated locally with `iptables REJECT`, not by Iranian DPI.
Real filtering may reset the connection after the handshake, filter UDP, or
block the relay IPs entirely; port agility covers only the "port blocked"
case. No exit-IP or IPv6 check was repeated in this pass.

### Verify

```bash
adb -s emulator-5554 logcat -d -v time | grep -E 'alternate ports|service start host'
adb -s emulator-5554 shell "run-as app.bulbvpn.com \
  cat shared_prefs/bulb_vpn_relay.xml" | grep PREF_PORT -i
```

---

## 10. Native crash while a relay kept failing (fixed)

### What was observed

On AHS, every connect attempt reached the native SoftEther handshake and then
failed. After one of those attempts the whole process disappeared with no Java
exception. `tombstone` showed two different native faults:

```
#1  softether_get_assigned_ip+16  <- JNI <- connectWithDeadline      (thread "softether")
#2  softether_connect+972                                            (thread "softether-connect")
```

`#1` was the connect loop polling the DHCP address while `softether_connect`
was still building the session on another thread. `#2` was the real killer: a
timed-out attempt's `releaseAfterHandshake()` destroyed the shared `client`
field, which by then held a **newer** attempt's handle. The newer handshake
then ran on freed memory, and the `-5 auth` results just before the crash were
corruption symptoms.

### Fix

- Never call state getters while a handshake is in flight; the assigned address
  is read only after `connect` returns.
- Claim `connectInFlight = true` inside the same `sessionLock` block that
  assigns `client`, so a shutdown can never destroy a handle between assignment
  and use.
- `releaseAfterHandshake(stale)` only frees when `client == stale` and no
  handshake is on the stack; otherwise it leaks one client. Leaking is cheaper
  than aborting the process.
- A raw native poll was removed from `connectWithDeadline`.

### Evidence

Five minutes of continuous failing connects on AHS: `logcat -b crash` stayed
empty and the process pid never changed. The subsequent ANR investigation
(§11) is a different failure, not a native crash.

### Verify

```bash
adb -s 75cecce0 logcat -d -b crash | grep -E 'softether|SIGSEGV'
adb -s 75cecce0 shell dumpsys activity exit-info app.bulbvpn.com \
  | grep -E 'reason=5|reason=2'
```

---

## 11. App killed by ANR during connect/cancel (fixed)

### What was observed

After the native crash was fixed, Android still killed the app twice on AHS:

```
process=app.bulbvpn.com reason=6 (ANR)
Subject: Input dispatching timed out (MainActivity is not responding.
         Waited 5001ms for MotionEvent ...)
```

The dropbox ANR trace named the exact frame:

```
"main" prio=5 tid=1 Native
  at app.bulbvpn.com.SoftEtherVpnService.nativeStop(Native method)
  at app.bulbvpn.com.SoftEtherVpnService.shutdown(SoftEtherVpnService.kt:911)
  at ...Companion.requestStop(SoftEtherVpnService.kt:1181)
  at app.bulbvpn.com.MainActivity.configureFlutterEngine$lambda$0(MainActivity.kt:45)
```

A second trace showed `main` **Blocked** on `sessionLock` while the "softether"
thread was inside the same `nativeStop` under that lock (`shutdown` line 907 →
911). `softether_request_stop + disconnect + destroy` can join library threads;
running it on the input thread is an ANR by construction, and holding
`sessionLock` across it makes the UI thread wait even when teardown starts
elsewhere.

### Fix

- `MainActivity` dispatches `disconnect`, `engageLockdown`, and `setKillSwitch`
  to a single background executor and replies to Dart on the main thread only
  after the work finishes (so disconnect-then-connect cannot race the old
  session).
- `SoftEtherVpnService.shutdown()` and `onDestroy()` detach the client under
  `sessionLock`, then call `nativeStop`/`nativeDestroy` outside the lock.
- `requestStop` routes main-thread callers through a dedicated
  `softether-stop` executor; `onRevoke` does the same.
- `releaseAfterHandshake()` also tears down outside the lock.

### Evidence

Six rapid connect/cancel cycles plus a six-minute failing-connect soak on AHS:
same pid for the whole run, `uiautomator dump` answered in ~3 s throughout, and
`exit-info` gained no new `reason=6` entries.

### Verify

```bash
adb -s 75cecce0 shell dumpsys activity exit-info app.bulbvpn.com \
  | grep -E 'reason=6|ANR'
adb -s 75cecce0 shell dumpsys dropbox data_app_anr --print \
  | grep -A 8 '"main" prio' | grep -E 'nativeStop|shutdown|requestStop'
```

---

## 12. Why AHS never connects (network evidence)

This is a transport problem, not a bug in the tunnel code.

- On AHS, 160 VPN Gate relays were TLS-probed; **2** completed a handshake
  (`106.153.7.87`, `115.179.206.241`) and both were rejected by the session
  layer (`-100` timeout, `-5` auth). The OpenVPN fallback also failed.
- The same build connects from SORATHIYA and from Iranian mobile data, so the
  client stack is not the variable.
- OONI's 2026-10-31 measurement on an Iranian carrier shows TCP connect to a
  VPN Gate relay succeeding and then an RST **after ClientHello with SNI
  `www.vpngate.net`**. That is SNI filtering on a known relay domain, plus IP
  range filtering for hosting/VPN ranges and protocol fingerprinting.
- Lantern works on the same network because it does not depend on one
  third-party relay fleet or one protocol: it rotates its own transports
  (fronted HTTPS, Snowflake/WebRTC, obfuscated proxies) that survive when raw
  relay IPs die. Public VPN Gate is the worst possible transport to judge the
  network by.

The fix is the architecture already chosen in
[`research-vpn-architecture.md`](research-vpn-architecture.md): an Xray-core
engine with **VLESS + REALITY over TCP/443** first, XHTTP over CDN as the
"REALITY connects but is cut" fallback, and SoftEther/OpenVPN as legacy
fallbacks. That needs a relay we control (or a CDN path we control) — public
VPN Gate relays cannot carry it.

---

```bash
# VPN interface and counters
adb -s 75cecce0 shell cat /proc/net/dev | grep -E 'tun|wlan0|rmnet'
adb -s 75cecce0 shell dumpsys connectivity | grep 'VPN CONNECTED'

# End-to-end traffic
adb -s 75cecce0 shell "ping -c 2 -W 3 1.1.1.1"
adb -s 75cecce0 shell \
  "printf 'GET /cdn-cgi/trace HTTP/1.0\r\nHost: 1.1.1.1\r\n\r\n' | toybox nc -w 8 1.1.1.1 80"

# Native/service log lines
adb -s 75cecce0 logcat -d -v time | grep -E 'BulbSoftEther|libsoftether'

# Notification truth
adb -s 75cecce0 shell dumpsys notification --noredact \
  | grep -A 3 'pkg=app.bulbvpn.com' | grep -E 'android.title|android.text'
```

---

## 13. REALITY relay fleet: multiple relays, real-data gate, engine health

### What was observed

One relay per network is not enough. The community REALITY fleet behaves very
differently on the same Wi-Fi, and several relays complete a TLS handshake
that a censor then throttles:

| Relay path | Direct probe | After native CONNECTED |
|---|---|---|
| PL, EE | DNS lookup fails, and the DNS-free `1.1.1.1` trace fails too | never reached |
| DE, HK, US, UA | TLS completes | transfer never reaches the gate |
| IT | TLS completes | ~33 KB (one flow reached ~70–100 KB), then stalls |
| SoftEther (VPN Gate JP) | TLS completes | 380,608 B in 25 s (15.2 KB/s) during the final check |

The old contract accepted a relay as soon as the native service reported
CONNECTED. The plugin's readiness probe (`SessionReadinessProbe.kt`) only
echoes a token through the local TUN → tun2socks → Xray → freedom loop; it
proves plumbing, not Internet data. So the app could show **Connected** on a
session that could not load one web page. Chrome on the IT relay stalled on a
blank `en.wikipedia.org` load, which is what "connected but useless" looks
like to a user.

### Implemented

**Candidate fleet (`_tryReality`, `lib/modules/core/vpn_controller.dart`)**

1. A pinned relay goes first; the rest of the catalog follows in
   `RelayMemory.orderByHistory` order for the **current network** — relays with
   recent probe/dial failures sink, recent successes and low RTT rise.
2. At most `_maxRealityAttempts = 3` dials per session, so a dead fleet cannot
   consume the whole connect budget.
3. The loop stops when less than 35 s of the 100 s Android connect budget
   remains, reserving the rest for the SoftEther fallback.

**Real-data gate (`RealityEngine.probeTunnel`)**

- Requests `https://speed.cloudflare.com/__down?bytes=524288` (512 KiB) and
  requires **128 KiB within 10 s** (~13 KB/s floor) through the live TUN.
- In parallel, fetches `https://1.1.1.1/cdn-cgi/trace` (plus the
  `cloudflare.com` trace as a second path) to read the real exit `ip=`/`loc=`.
  The exit IP is logged on success, so "which relay carried this session" is
  evidence rather than an inference.
- Failures carry a stage reason — `dns …`, `http <code>`, or
  `timeout after Ns` with partial bytes — instead of a bare `0B in 0ms`.
- A relay that natively connects but fails the gate is stopped, recorded as a
  failed probe, and the loop dials the next candidate.

**Engine health (`RelayMemory.recordEngineOutcome` / `engineRecentlyFailing`)**

- A whole session that ends with no working REALITY tunnel increments a
  per-network `reality` streak; a success resets it to 0.
- 3 consecutive dead sessions close REALITY for that network for 20 minutes.
  Auto mode then skips the fleet immediately and SoftEther gets the budget;
  the cooldown expiring, a network fingerprint change, or an explicitly pinned
  relay re-enables REALITY.
- This is deliberately network-scoped: a fleet that fails on a censored
  carrier is retried as soon as the device joins a different network.
- **Superseded on Android, 2026-11-07.** Android dials one engine now, so the
  skip had nothing to hand the budget to: three dead sessions turned into
  twenty minutes of certain failure instead of a slower attempt. The streak is
  still recorded on every session, and `engineRecentlyFailing` still answers
  it, but no dial path consults the answer. Apple keeps the same recording and
  never gated on it — `_tryReality` has one call site, the Android branch.

### Evidence

```
[VpnController] REALITY dial … attempt 1/3
[VpnController] REALITY … up but the tunnel did not carry data
  (33456B in 10001ms, rtt 812ms, timeout after 10s); trying the next relay
[VpnController] REALITY skipped: recent sessions on this network carried no data
[VpnController] CONNECTED via SoftEther 115.179.206.241 (JP)
```

- After the skip, the next connect reached SoftEther in **10.7 s** instead of
  burning ~40 s on dead REALITY dials.
- `dumpsys connectivity` shows `NetworkAgentInfo{… VPN CONNECTED …}` with
  `tun1`, `0.0.0.0/0 → tun1`, and all app UIDs routed into the tunnel.
- Chrome loaded `https://en.wikipedia.org/wiki/Internet_censorship_in_Iran`
  fully through that session (screenshot on file), the check that failed over
  the IT REALITY relay.
- A direct download through the tunnel measured
  `code=200 bytes=380608 time=25.0s speed=15223 B/s`.

### Limits of this evidence

- On SORATHIYA the whole public REALITY fleet is throttled after the handshake.
  The app now detects that quickly and falls back; it does not make those
  relays usable.
- AHS could not be re-tested in this round (the network moved); its transport
  finding in §12 still stands.
- The gate costs up to 10 s per rejected relay. With the 3-dial cap and the
  per-network cooldown, a censored network pays that once and then goes
  straight to SoftEther for 20 minutes.
- **That last sentence no longer describes Android.** The fleet is dialled on
  every attempt now, so a censored network pays the gate cost again each time;
  what bounds it is the connect budget, not a cooldown. The 10.7 s fallback
  above is SoftEther-era evidence and still holds on Apple.

### Verify

```bash
# Fleet decisions and gate reasons
adb -s 75cecce0 logcat -d -v time | grep -E \
  'REALITY dial|did not carry data|No tunnel on Android|CONNECTED via REALITY'

# Exit evidence on a REALITY session
adb -s 75cecce0 logcat -d -v time | grep -E 'CONNECTED via REALITY.*exit'

# Per-network engine health
adb -s 75cecce0 shell "run-as app.bulbvpn.com \
  cat shared_prefs/FlutterSharedPreferences.xml" \
  | tr '>' '>\n' | grep -A1 'bulb_engine_health_v1'

# Real transfer through the live tunnel
adb -s 75cecce0 shell "curl -s --interface tun1 --max-time 25 -o /dev/null \
  -w 'code=%{http_code} bytes=%{size_download} time=%{time_total}\n' \
  'https://speed.cloudflare.com/__down?bytes=1048576'"
```

---

## 14. Open → connect without the ping storm; weak tunnels get caught

### What was observed

Two different complaints, one root shape:

1. **Opening the app was doing network work the user never asked for.** The
   launch path called `ensureFresh` on the server-ping provider, which ran a
   TLS handshake sweep over the whole catalog (106 bundled, 201 after the
   remote merge) at 10 concurrent probes with a 4 s timeout. Resume and
   network-change repeated it. The connect path then probed the SoftEther
   shortlist again before the first native dial, even on a network that had
   already proved a relay moments earlier.
2. **CONNECTED did not mean the tunnel carried data.** SoftEther and OpenVPN
   report CONNECTED when the handshake finishes. A relay that is congested,
   throttled after the handshake, or dropping forwarded traffic stayed green
   until the user opened a page.

The REALITY path already had a 512 KiB transfer gate (§13). SoftEther and
OpenVPN had none, so the cheapest relay to adopt was also the one most likely
to be a trickle.

### Implemented

**No measurement before the user asks.** The launch, resume, and network-change
paths no longer ping. `ServerPingNotifier` gained a generation counter:
`stopProbing()` invalidates in-flight workers and keeps what was already
measured, and `invalidate()` drops the table on a network change without
starting a new sweep. The only automatic probes left are a 3-relay warm set on
a newly seen network, which runs only while idle.

**Measure only where the user can see it.** Opening the server sheet starts
the sweep (`[Ping] Measured 41/201 servers` in the test below) and only while
disconnected; a live or starting tunnel skips it. Tapping connect calls
`stopProbing()`, so the handshake owns the radio.

**Dial proved relays first, probe only after they fail.** `_tryOneSoftEther`
(Android) and `_tryAppleSoftEther` (iOS/macOS) are now two-phase. Phase one
returns network-memory, last-good, selected, and TLS-warm relays without a
probe and dials up to three. Phase two — the full shortlist probe, alternate
ports, fresh list, previously-dead re-probe, and catalog sweep — runs only if
phase one produced no working tunnel.

**Verify the data plane after adoption.** Two seconds after CONNECTED, both
engines download 64 KiB from `speed.cloudflare.com` with an 8 s deadline. The
rate is written to `RelayMemory` and affects future ranking:
`< 8 KiB/s` and `0` get the worst penalty, `< 24 KiB/s` a smaller one, and
`> 100–250 KiB/s` a bonus. A probe-host **HTTP error** (`-1`) is not a verdict
and never rotates. If fewer than 24 KiB arrive, the relay is marked dead, its
network memory and last-good slots are cleared, and the connect restarts **once**
(`_slowSoftEtherRotationArmed`). A second slow result is recorded but does not
rotate again, so a fleet of slow relays cannot loop the UI.

### Evidence (Android x86_64 emulator, UAE host network — not an IR carrier)

| Check | Result |
|---|---|
| Launch / resume / network-change pings | **0** `[Ping]` log lines |
| Warm probe at launch | 3 relays, `3/3 reachable` |
| Cold relaunch → UI ready | 3 s |
| Tap → first SoftEther dial | **4 ms** (`Dialling proved relays without a probe`) |
| Tap → CONNECTED | 9.2–9.4 s, all native SoftEther handshake to JP |
| Server sheet opened while idle | `[Ping] Measured 41/201 servers` |
| Connect while that sweep was running | 0 further `[Ping]` lines |
| Throughput check, healthy relay | 64 KiB in 5.7 s (~11 KiB/s) → no switch |
| Throughput check, forced dead host | 0 KiB in 8005 ms → **one** switch to a different relay; second 0 KiB sample did not rotate |
| Final build, real Cloudflare probe host | tap → CONNECTED 9.7 s; full 64 KiB in 7.4 s (~8 KiB/s) → no false switch, no rotation |

### Limits of this evidence

- These numbers are from an **emulator over a UAE network**, not from an
  Iranian carrier. The IR-specific tap-to-connected time still needs a phone
  on Irancell/Hamrah Aval.
- The ~9 s tap → CONNECTED is the native SoftEther handshake to a JP relay at
  that distance. The app-side work before the dial is now 4 ms; the handshake
  itself is outside the app's control.
- Free VPN Gate relays remain slow (11–16 KiB/s in this round). The app can
  detect a dead tunnel, switch once, and rank relays by measured throughput;
  it cannot make a congested volunteer relay fast. REALITY community relays
  remain the opt-in path for performance.

### Verify

```bash
# No launch sweep, fast first dial, throughput verdicts
adb -s emulator-5554 logcat -d -v time | grep -E \
  'Dialling proved relays|SoftEther dial|Throughput after connect|carried only|\[Ping\]'

# Per-network throughput memory (bps per relay)
adb -s emulator-5554 shell "run-as app.bulbvpn.com \
  cat shared_prefs/FlutterSharedPreferences.xml" \
  | tr '>' '>\n' | grep -A1 'bulb_relay_stats_v1'
```

---

## 15. Session-proof reliability, live logs, and the measured relay catalog

### The failure this fixes

Every engine reports CONNECTED from its handshake, not from traffic. On a
restrictive carrier that means:

- hundreds of relays answer the TLS ping with low latency while the VPN
  session behind them forwards nothing;
- a session can carry a few minutes of traffic and then be silently
  black-holed while the orb stays green;
- the exit-IP lookup never resolves, but nothing else notices;
- after an app kill the only evidence (the in-memory log) is gone.

Ping was being used as a success signal. It proves reachability, not that a
relay forwards packets.

### What changed

**1. A data-plane watchdog (`VpnController`, `DataPlaneProbe`,
`WatchdogPolicy`).** Armed when a session becomes connected. Every 20 s it
fetches `https://1.1.1.1/cdn-cgi/trace` (DNS-free) and falls back to
`https://api.ipify.org?format=json`; a 200 with at least one body byte inside
6 s is proof. Two consecutive misses (~40 s) penalise the relay, stop the
owning engine, clear last-good/network memory, and let the normal bounded
recovery redial. One miss never drops: a real handover stall recovers on the
next probe. Allow-mode split routing is skipped because the app's own probe
would leave through the carrier there. The policy is a pure class with tests
(`test/watchdog_policy_test.dart`), and the probe transport has tests against
a loopback server (`test/data_plane_probe_test.dart`). The app also re-probes
immediately on resume instead of waiting for the next tick.

**2. Cross-network session proof (`RelayMemory`).** A relay is remembered
globally only after the data gate passes, tagged with the engine that proved
it (`softether`, `openvpn`, `reality`). Per-network anchors are now keyed
`network|engine`, so a REALITY pick cannot evict the SoftEther relay this
network proved; legacy untagged entries still load as SoftEther. Ranking adds
a measured-health bonus, a proof bonus, and still lets a local failure streak
sink a proven relay. For IR-home plans the two historically proven SoftEther
relays are always inside the first dial window, instead of being excluded
whenever 200 servers answered the ping.

**3. REALITY handoff.** The queue is now: user pick → this network's REALITY
anchor → locally proven hosts → measured-health order → local history. After a
failed data gate the engine is stopped and given 300 ms to release the
interface; an `INVALID_CONFIG`/busy start is retried once after 600 ms instead
of being recorded as a dead relay. A successful REALITY relay is written to
the per-network anchor and the proof store.

**4. Measured relay catalog from GitHub Actions.** The repo already publishes
the VPN Gate list hourly. `scripts/probe_reality.py` now starts Xray-core with
the same VLESS+REALITY outbound the app builds and downloads 64 KiB through
each bundled relay; `.github/workflows/relay-health.yml` runs it every three
hours and commits `data/reality_health.json`. The file is keyed by bundled
catalog id and contains measurements only — it cannot introduce an unknown
relay, so a tampered CDN response can reorder known relays but never point the
tunnel at an attacker. The app verifies schema and a 18 h freshness window,
ignores unknown ids, caches the last good copy, and bundles a seed file for a
fresh install. Local proof always outranks a datacenter measurement.

The VPN Gate pool is measured the same way. `scripts/probe_vpngate.py` opens
the TLS handshake the SoftEther dial needs — with the relay's `.opengw.net`
name as SNI, on 443 and then 992/1194 — and writes `data/vpngate_health.json`,
keyed by address. The catalog orders by that file: answering relays first,
then relays nobody has measured, then relays measured dead. A dead verdict
stays useful past the freshness window; a live one stops counting after it,
because a volunteer host can vanish while its CSV row remains. Measured on
2026-12-12 against the bundled roster: 22 of 106 relays answered, so four out
of five rows used to cost a full probe timeout before the phone moved on.

The probe proves a relay answers. A second check proves a session carries
traffic: `tool/live/reality_session_live_test.dart` takes the production
queue from `realityDialQueue`, the production dial plan, and the production
outbound JSON, starts Xray-core with that JSON, and fetches `https://ipwho.is/`
through it. It asserts the reported address differs from this machine's own,
that the reported country is the relay's, and that the request completes. It
runs three sessions back to back and fails if a relay the health file marks
first in the catalog is dialled before a measured-alive one, or if a forced
dial to a measured-dead relay takes longer than 20 s. Measured locally on
2026-12-13: host 192.228.119.22, three sessions through `vc-877b51a928`
(DE) exiting 152.53.239.182, connect-to-first-byte 669–1472 ms, and a forced
dial to `vc-bab76dbb99` failing in 649–1754 ms. The scheduled workflow runs the
same test after each probe. It does not cover the Android VpnService or the
Apple packet tunnel, which need a device, or the SoftEther engine.

**5. Exit IP.** The three trace hosts are queried in parallel with a 4 s
timeout each, instead of up to three serial 6 s waits.

**6. Live-user logs.** Sanitized lines are appended to a rotating 512 KiB
file in the app support directory (URLs and catalog hostnames are stripped on
write; relay IPs are kept because they are the useful evidence). Startup loads
the last 200 lines, so a force-close no longer destroys the failure. The log
is reachable in Settings → **Connection log** (not only by long-pressing the
version), with the existing support blob copy. Nothing is uploaded
automatically. Diagnostics are initialized off the startup path: on a loaded
device the support-directory call once took 16 s and blocked the first frame.

**7. The UI cannot claim traffic it has not seen.** The connected subtitle is
now driven by the proof timestamp: `traffic confirmed 18s ago · Poland` only
while a probe succeeded in the last 45 s, otherwise `checking traffic`. The
proof is cleared on teardown and restore.

### Evidence — real phone (CPH2691, Android 16, UAE Wi-Fi)

AHS (2.4 GHz) and SORATHIYAS (5 GHz) are two different subnets; the app keys
memory per network, and the handover test used them as two real networks.

| Check | Result |
|---|---|
| AHS, REALITY HK | dial attempt 1/3 → native CONNECTED 1.4 s → data gate **134,773 B in 4.3 s** → adopted |
| Watchdog armed | 15:34:00 |
| Exit IP | resolved via two parallel trace hosts at 15:34:02 and 15:34:04 |
| First steady-state verification | **15:34:23** `Data plane verified through 165.154.63.139` |
| Transient miss during use | 15:36:12 `probe missed (1/2)` → **15:36:23 recovered**; tunnel was not dropped |
| Wi-Fi cut (phone offline) | session died; on Wi-Fi restore the app swept relays, connected SoftEther JP, armed the watchdog, moved **64 KiB in 6.5 s** |
| SORATHIYAS handover | network change detected, REALITY DE data gate rejected (DNS timeout), SoftEther network-memory relay 115.179.206.241 connected in 11 s, **64 KiB in 6.0 s**, watchdog verified at 15:46:08 |
| UI honesty | `traffic confirmed just now · Japan` on SORATHIYAS; `traffic confirmed 18s ago · Poland` on AHS; `checking traffic` while unproven |
| Live log persistence | release build log included pre-update lines after `adb install -r`; Settings → Connection log showed them |
| Emulator REALITY DE/PL gate | DE connected but **0 B in 10 s → rejected**; PL carried **134,780 B in 3.3 s → adopted** |

### What this does not fix

- No Iranian carrier test was possible in this session; AHS/SORATHIYAS are
  UAE Wi-Fi. IR mobile remains a verification gap.
- Android can freeze a cached app; the SoftEther service is a foreground
  service and stayed unfrozen, but a REALITY session in the background needs
  a dedicated frozen-process test. The resume probe and the proof-based label
  keep the UI honest in the meantime.
- GitHub schedules workflows only from the default branch. The health
  workflow and its seed file do nothing until this branch is merged to `main`
  and Actions is allowed to push; until then the app uses the bundled seed.
- The watchdog's forced-drop branch was validated by policy/probe tests and
  by a real transient miss, not by a black-holed live tunnel on the phone.

### WhiteDNS and the anti-censorship lists

- `WhiteDNS-Android` is a DNS-tunnelling client (MasterDNS/StormDNS/CottenDNS)
  and is **source-available proprietary**: no code reuse. Their production
  path, like `WhiteDNS-Wizard`, is Xray/VLESS/REALITY — the transport this app
  already runs.
- A DNS tunnel needs an authoritative domain plus a server listening on
  port 53; GitHub Actions cannot host one, and throughput would be far below
  video-capable. It is not shippable without infrastructure and was not faked.
- `awesome-decentralized-vpn` lists services and overlays, not integratable
  transports. `danoctavian/awesome-anti-censorship` confirms the relevant
  family for Iran mobile: VLESS/REALITY, Trojan, AmneziaWG, obfs4, iodine.
  AmneziaWG/Hysteria2 also need a server we do not have.
- The conclusion from all three sources: the missing piece was not another
  protocol, it was proof that the session carries traffic and an honest
  ranking of relays that already proved it.

### Verify

```bash
# Unit-level policy and probe semantics
flutter test --no-pub test/watchdog_policy_test.dart test/data_plane_probe_test.dart

# Real phone: watchdog and handover evidence (release build)
adb -s <serial> logcat -d -s 'flutter:*' | grep -E \
  'Data-plane watchdog armed|Data plane verified|probe missed|recovered|CONNECTED via'

# On-device persistent log (open Settings → Connection log); release builds
# are not debuggable, so run-as is intentionally unavailable.

# The central health pipeline (after merge + workflow enable)
gh workflow run relay-health.yml
gh run watch
```

---

## 16. Android says connected, the app says disconnected

### The failure this fixes

Reported after build 20 shipped: a REALITY session "doesn't stay for long
time -- on Android it shows it is connected but in the app it is
disconnected". Two authorities were disagreeing about the same tunnel.

### Root cause

The release manifest (merged, `build/app/intermediates/merged_manifests/release/
processReleaseManifest/AndroidManifest.xml:202`) declares the plugin's
`XrayVPNService` with `android:process=":RunSoLibXrayDaemon"`. The tunnel, its
TUN file descriptor and its foreground-service notification therefore live in
a **separate process** from the Flutter UI. Nothing in the UI process is a
foreground service while REALITY owns the session -- unlike SoftEther, whose
`.SoftEtherVpnService` runs in the UI process and pins it -- so Android (and
OxygenOS/ColorOS memory management even more eagerly) can kill the UI process
while the tunnel keeps forwarding.

The relaunched app then had no way to learn that:

- `RealityEngine.instance.isSessionActive` is an in-process Dart field, so a
  new process starts with `false`.
- `SoftEtherVpn.status()` and `VpnService().getStatus()` both describe *other*
  engines, which are genuinely idle, so `_restoreLiveTunnel()` computed
  `live = false`.
- With `live == false` and a fresh `disconnected` status it ran
  `VpnSessionStore.clear()` -- destroying the only record of the tunnel that
  was still up -- and showed Disconnected.
- `RealityEngine.stop()` returned early on `_client == null`, so Disconnect
  could not even tear down a tunnel the app refused to acknowledge.

SoftEther cannot hit this path (its service dies with the process, and Android
then reports the VPN down too), which is why the symptom was tied to REALITY
sessions.

### What changed

- `android/.../MainActivity.kt` -- new `systemState` method-channel call
  returning `vpnNetworkUp` (a network carrying `TRANSPORT_VPN` still exists)
  and `realityDaemonUp` (a process named `<pkg>:RunSoLibXrayDaemon` is alive;
  `getRunningAppProcesses()` is scoped to our own UID, which is exactly the
  attribution needed). Both run off the input thread.
- `lib/modules/core/tunnel_liveness.dart` -- `SystemVpnState`,
  `querySystemVpnState()` (2 s cap; an unanswered query is `unknown`, never
  "live") and the pure `TunnelLiveness` rules. Three signals must agree before
  anything is claimed: the OS has a VPN up, **our** daemon is alive, and we
  recorded a session we never released. A VPN belonging to another app is
  classified `otherOwner` and never adopted.
- `main_screen.dart:_restoreLiveTunnel()` -- on a `live == false` reading, ask
  the framework first. An orphan we own is adopted: `adoptDaemonSession()`
  then the existing `_restoreRealityTunnel()`, then `verifyConnectionNow()` so
  the pill has to earn "traffic confirmed" instead of inheriting trust. Only a
  tunnel that is demonstrably not ours clears the session record.
- `reality_engine.dart` -- `adoptDaemonSession()` marks the daemon-held
  session live and attaches the channel; `stop()` now creates the client on
  demand instead of returning early when this process never called `start()`.
  Attaching matters: the plugin's status EventChannel registers its broadcast
  receiver on listen, so an adopted session gets its one-second status and byte
  counters back rather than showing a frozen 0 B/s.
- `vpn_controller.dart:_confirmRealityTunnelDown()` -- after a watchdog drop of
  a REALITY session, if our daemon still holds the tunnel, that is written to
  the connection log instead of the two authorities quietly disagreeing.

### Verify

```bash
flutter test test/tunnel_liveness_test.dart   # classification + channel keys
cd android && ./gradlew --offline :app:compileReleaseKotlin
```

**Not yet verified on hardware.** The repro needs a device: connect REALITY,
`adb shell am kill app.bulbvpn` (kills only the UI process), reopen the app and
confirm it adopts the tunnel, that the pill only reads "traffic confirmed"
after a real probe, and that Disconnect now stops a tunnel this process never
started.

### A second cause of the same symptom, found on the emulator (2 Nov)

That section fixed the *orphaned daemon* path. A different mechanism produced
the identical reading -- Connected in the OS, Disconnected in the app -- and
this one the app did to itself.

The throughput verdict is launched with `unawaited(...)`, so a dial returns
while the claim is still `analyzing`: handshake complete, first byte not yet
judged, tunnel really installed. Neither the post-dial check nor the recovery
timer knew that. Each read `connectionStateProvider.status` *before* its own
awaits and never re-read it, so an unjudged handshake counted as a failed
press, the ladder armed, and the timer tore down the session it was waiting to
prove. On the emulator that looked like this:

```
CONNECTED via 219.100.37.111:443
Auto-reconnect 1/10
Throughput after connect: 64 KiB in 8092ms (~7 KiB/s) via 219.100.37.111
SoftEther dial failed: connect code -12
```

The session had proven 64 KiB and was destroyed anyway, then the retry failed
against a relay the censorship had just stopped answering.

`lib/modules/core/session_liveness.dart` names the invariant once --
`holdsLiveSession()` is true for `connected` **and** `analyzing` -- and
`vpn_controller.dart` applies it at all four places a retry decision is made:
the ladder entry, the timer body before its probes, the timer body immediately
after them (both probes are awaits, so a dial can come up underneath them),
and the post-dial check.

This cannot strand a dead tunnel. Both `setAnalyzing()` sites are followed by
the probe, `_downloadThroughTunnel` never throws, and the zero-byte path
already owns `setDisconnected()` plus `_scheduleRecovery()` -- so every
`analyzing` has exactly one authority, and it is not the timer.

### Verify

Measured on `BulbVpn_Fresh` (android-35, arm64-v8a), full log in
`docs/vpn-issues.md`:

```
16:45:55 CONNECTED via SoftEther 219.100.37.179 (JP)
16:46:04 Throughput after connect: 64 KiB in 6738ms -> watchdog armed
16:46:05 [ExitIp] resolved 219.100.37.244 (JP)   (three probe hosts agree)
         Auto-reconnect: 0 lines; UI still Connected at uptime 00:04:25
```

Then `iptables -I OUTPUT -d 219.100.37.0/24 -j DROP` blackholed the live relay
to prove the guard does not disarm real recovery:

```
16:51:16 Data-plane probe missed (1/2) on 219.100.37.179
16:51:23 Tunnel dropped unexpectedly; scheduling recovery
16:51:25 Auto-reconnect 1/10
16:51:53 CONNECTED via SoftEther 217.138.212.62 (RO)
16:52:00 Throughput after connect: 64 KiB in 4910ms (~13 KiB/s)
```

```bash
flutter test test/session_liveness_test.dart test/docs_vpn_issues_contract_test.dart
```

Still open: the same churn on Iranian LTE, where the redial that followed the
teardown was the part users actually felt.

---

## 17. Our own stalled tunnel was blamed on another app

### The failure this fixes

The symptom from section 16 came back on SoftEther sessions, and with a worse
side effect: the app not only read Disconnected while the OS still showed a
VPN key, it **forgot which relay it was using**. Separately, a connect that
dialled a reachable-looking relay and then stalled was reported as Connected
for as long as the handshake took to be judged, and one stalled dial switched
the app into a state where nothing retried for the rest of the session.

### Root cause

Three independent causes, all traceable to the same habit of reading one
signal where three disagree.

1. **`TunnelLiveness.classify()` only knew one owner.** It asked "is our
   REALITY daemon alive?" and, when the answer was no, returned
   `otherOwner` -- "a VPN is up, but it is not ours". For SoftEther that is
   simply wrong: the service runs in the UI process, and `isTunnelUp()` (the
   native accessor behind every liveness read) is the *strict* claim --
   `tunnelUp && client != 0L && carrierUp`. During a carrier blip, a
   half-torn-down session or a stalled dial, `tunnelUp` is still true and the
   TUN is still **ours**, but `isTunnelUp()` reads false. So our own interface
   looked like some other app's VPN, and because
   `clearsSessionOnRestart()` was defined as `classify() != reality`, the
   resume path then ran `VpnSessionStore.clear()` and threw away the relay
   record of a tunnel we were still holding. The kill-switch TUN had the same
   problem: a lockdown we engaged is unmistakably ours, and it was also
   classified as someone else's.

2. **A handshake was allowed to claim Connected before any byte crossed.**
   `_markRelayConnected()` published `connected` for SoftEther and OpenVPN on
   the engine's own word, and the throughput probe ran afterwards. The user's
   complaint -- lowest ping in the list, then "it fails badly" -- is exactly
   this: a relay that completes a TLS handshake and forwards nothing earned
   the green state for the length of the probe window.

3. **A stalled dial was recorded as a user-initiated stop.**
   `_abortConnectBudget()` set `_manualDisconnect = true` when the overall
   connect budget ran out. That flag means "the user asked to be off"; it
   disarms auto-reconnect, the warm reconnect and the watchdog for the rest of
   the session. A censored network that eats one dial therefore ended the
   press even though the user asked for a tunnel.

The remaining findings were smaller instances of the same class: two
lifecycle resumes could interleave and fight over one tunnel, an adopted
session reset its own uptime clock, a negative duration rendered as a
`-00:01:23` pill, a `reconnect()` tore down SoftEther but left the other
engine's interface installed, the split-tunnel label read the editor-intent
flag instead of the applied mode (an empty allow-list silently routes
everything and would have said "selected apps only"), and `stop()` carried a
doc comment describing a constraint that belongs to `establish()`.

### What changed

- `android/.../SoftEtherVpnService.kt` -- `holdsTunnel()`: the raw `tunnelUp`
  flag, i.e. "the TUN this process opened is still installed", kept separate
  from `isTunnelUp()`'s "it is carrying traffic".
- `android/.../MainActivity.kt` -- `systemState` now also returns
  `softEtherTunnelUp` (via `holdsTunnel()`) and `lockedDown`. Both are read
  from the flags that *opened* the interface, never from the stricter accessor.
- `lib/modules/core/tunnel_liveness.dart` -- `SystemVpnState.oursHeld` and a
  new `OrphanTunnel.ours` arm, tested **before** the daemon test: an interface
  this process opened is ours even when its own flags say it stopped
  forwarding. `clearsSessionOnRestart()` now preserves the record for both
  `reality` and `ours`.
- `main_screen.dart:_restoreLiveTunnelOnce()` -- the `ours` arm logs that our
  TUN is held but carrying no traffic and keeps the relay record. The
  interface is deliberately *not* torn down here: lifting a kill switch on a
  lifecycle callback would leak traffic.
- `vpn_controller.dart` -- the claim is now earned by bytes.
  `_markRelayConnected()` publishes `analyzing` (UI label "checking the first
  byte") instead of `connected`. `_claimTunnelUp()` is the single place that
  promotes to `connected`, and it is reached only by: a healthy probe, an
  inconclusive probe (`bytes < 0`, no reliable judge host), an unreadable
  counter (`elapsedMs <= 0`), or bytes that crossed but under the healthy
  threshold (slow relay -- claim it, then let the pending rotation replace it).
  Zero forwarded bytes with the one rotation already spent tears the interface
  down, records the dial failure and the engine outcome, marks the relay dead
  and hands off to bounded recovery. `_verifyTunnelThroughput()` accepts
  `connected` **or** `analyzing`, so no path can strand a session in
  "checking the first byte".
- `vpn_controller.dart:_abortConnectBudget()` -- no longer sets
  `_manualDisconnect`. It invalidates in-flight loops, stops every engine,
  engages the kill switch and surfaces an error; recovery is bounded by
  `_maxAutoReconnects` instead of being disabled.
- `vpn_controller.dart:verifyConnectionNow()` -- public: re-runs the watchdog
  tick on demand (used after adopting a tunnel, so a restored session has to
  earn "traffic confirmed" rather than inherit trust). Arm-on-demand if the
  watchdog was never started.
- `main_screen.dart` -- `_restoreLiveTunnel()` is now a coalescing wrapper
  around `_restoreLiveTunnelOnce()`: overlapping resumes set a "run again"
  flag instead of racing. `_connectedAt ??= DateTime.now()` so an adopted or
  restored session keeps its persisted `startedMs`.
- `main_screen.dart` -- the connected pill reads
  `'selected apps only · tunnel up'` when the applied split mode is
  `TunnelMode.allow` and the traffic proof is stale; it does not claim
  confirmed traffic for a route that cannot carry the probe.
- `vpn_controller.dart:reconnect()` -- also disconnects the other engine, so a
  teardown cannot leave one interface installed while the next dial asks for a
  second.
- `vpn_controller.dart` -- the "traffic confirmed" gate reads
  `splitTunnelProvider.appliedMode != TunnelMode.all` (authoritative) rather
  than `isSplit` (editor intent).
- `lib/shared/widgets/staggered_in.dart:formatDuration()` -- clamps negative
  durations to zero before splitting into `h:mm:ss`.
- `MainActivity.kt:onDestroy()` -- bumps `pendingToken`, clears `pending`,
  releases the global `SoftEtherVpnService.onDone` slot and drops queued
  handler callbacks, so a dying activity cannot call back into a dead channel.
- `reality_engine.dart` -- the "waits until the service releases the TUN, a
  second `establish()` would fail" contract moved from `adoptDaemonSession()`
  onto `stop()`, which is what it actually describes.

**Deferred, deliberately (F5).** Replacing the global
`SoftEtherVpnService.onDone` slot with an `EXTRA_CONNECT_TOKEN` echoed back on
every callback spans two Kotlin files plus Dart and cannot be compile-checked
here. The exposure is already bounded: a `pending != null` "busy" guard,
`pending === result` identity checks, Dart's 40 s `.timeout()` on `connect`,
Kotlin's own 45 s `postDelayed`, and the new `onDestroy` cleanup.

### Verify

```bash
flutter analyze --no-pub          # only the pre-existing upload_measurement_service warning
flutter test --no-pub             # 138 tests, incl. test/tunnel_liveness_test.dart
cd android && ./gradlew --offline :app:compileReleaseKotlin
```

Device cases the tests cannot cover: (a) start SoftEther, drop the carrier,
resume the app and confirm the relay record survives instead of the pill going
to a blank Disconnected; (b) enable the kill switch alone, resume, and confirm
it is not read as another app's VPN; (c) dial a relay that handshakes but
forwards nothing and confirm the app never shows plain "Connected" -- it should
sit at "checking the first byte" and then fail; (d) let a connect burn the
budget and confirm a second press still retries.

**Compiled, still not device-verified.** `:app:compileReleaseKotlin` and
`:app:compileDebugKotlin` both run green (Gradle 9.1, 226 tasks, only two
`allNetworks` deprecation warnings), so the three Kotlin edits --
`holdsTunnel()`, the two new `systemState` keys, and `onDestroy()` -- build.
The Apple side parses clean under `swiftc -parse`, which is a syntax check
only: nothing was linked or run. `adb devices` is still empty and the host is
still at 100% disk, so cases (a)-(d) above remain unproven and no claim is
made about tunnel behaviour on a real radio.

## 18. Mobile data hung at the handshake: our ClientHello was two packets

Reported by the user against the live app: **"VPN connection fails and hang up on
real device on mobile data on android live app."** The same build works on fixed
lines, which is the split the community keeps reporting -- "None of my users has
problem connecting using a fixed line like ADSL", while the mobile-data failures
"seem to be at the IP-level as I can't see their connection in my logs"
([net4people/bbs #365](https://github.com/net4people/bbs/issues/365),
[#231](https://github.com/net4people/bbs/issues/231)). So the previous sections'
emulator evidence was not evidence about this bug at all, and this section is
written against primary sources instead.

### What the handshake looked like from our side

`fingerprint: 'chrome'` is what every catalog relay publishes
(`assets/relays/community_reality.json`), and Xray resolves `chrome` to
uTLS' `HelloChrome_Auto` -- the *current* Chrome, which since Chrome turned on
post-quantum key agreement sends a `key_share` carrying `X25519MLKEM768`
(1184-byte encapsulation key) alongside X25519. Measured, not assumed:

```bash
cd tool/hellosize && go run main.go
```

```
CH bytes   segments      key_share groups            fingerprint
512        1 (fits MTU)  X25519                      helloios_13
512        1 (fits MTU)  CurveID(...)+2              hellochrome_100
512        1 (fits MTU)  CurveID(...)+2              hellochrome_106_shuffle
597        1 (fits MTU)  CurveID(...)+2              hellochrome_120
661        1 (fits MTU)  X25519+2                    hellofirefox_120
1819       2 (split)     X25519MLKEM768+3            chrome        <-- what we shipped
1888       2 (split)     X25519MLKEM768+3            firefox
1536       2 (split)     CurveID(...)+3              safari
```

It builds against the same uTLS revision the bundled core pins
(`dev.tfox.fluttervless:xray-android:26.10.17-protect1` →
`refraction-networking/utls v1.8.3-0.20260301010127-aa6edf4b11af`, read out of
`XTLS/Xray-core@main/go.mod`), so the numbers describe the binary on the phone.

1819 bytes is two TCP segments. Hiddify's REALITY page names this exactly: the
hybrid `X25519MLKEM768`+`X25519` key share makes the ClientHello ~1.7 KB and
"some networks drop or block such ClientHellos", and their countermeasure is
`key_share: "classical"` -- a classical key share, one segment. That field is a
sing-box knob and does not exist in Xray; in Xray the same lever is
`realitySettings.fingerprint`, which selects the whole hello. The symptom fits:
TCP reaches the relay, the hello leaves, nothing ever answers.

### Two things this is NOT, each closed by measurement

**Not a broken camouflage target.** REALITY splices the client hello to the
`server_name` site and only starts the tunnel if that site answers TLS 1.3 with
an `X25519` or `X25519MLKEM768` key share and no `HelloRetryRequest`; otherwise
"the server splices a raw pipe to dest and never starts the VLESS session"
([Xray-core #6861](https://github.com/XTLS/Xray-core/issues/6861)). All six
targets in our catalog were tested against that contract from this host:

```bash
for h in www.amazon.com www.cloudflare.com play.google.com cloudflare.com \
         addons.mozilla.org www.apple.com; do
  /opt/homebrew/bin/openssl s_client -tls1_3 -connect $h:443 -servername $h \
    -alpn h2,http/1.1 -groups X25519MLKEM768:X25519:secp256r1:secp384r1 -trace </dev/null 2>&1 \
  | grep -E 'Negotiated TLS1.3 group:|ALPN protocol:|HelloRetryRequest'
done
```

Every one: `Negotiated TLS1.3 group: X25519MLKEM768`, `ALPN protocol: h2`, zero
`HelloRetryRequest`. The targets are fine; this hypothesis is dead.

**Not fixable by fragmentation.** Iran began dropping *all* fragmented
`tlshello` packets around late July 2026, structurally rather than by depth,
even with a clean SNI
([net4people/bbs #640](https://github.com/net4people/bbs/issues/640)). Adding
`fragment` would make a two-segment hello a *target* instead of an accident, so
the fix is a hello that never needs splitting, and the ladder deliberately
contains no fragment settings. Recorded here so nobody re-adds it.

### Why the community pool keeps dying anyway

Borrowed SNI is fingerprintable without touching the payload: log the
`(SNI, destination IP)` pair, resolve the SNI, compare. nDPI ships that check
today as `NDPI_UNRESOLVED_HOSTNAME`, motivated by "VPN-like applications that
connect to malicious IPs using popular SNIs", and same-/24 borrowing does not
defeat it ([net4people/bbs #668](https://github.com/net4people/bbs/issues/668)).
Five of our nine relays also sit on ports 2053/2112/10105, which is the other
half of that sweep -- "search certificate fingerprints of Apple, Microsoft and
Yahoo with port != 443, tens of thousands of hosts, easy list" (#668 comment,
2026-09-25), and #254 reports borrowed-SNI nodes getting cut at the first
handshake. This is why the fleet needs IP rotation rather than protocol
tweaks, and why the durable answer is a relay whose SNI resolves to its own IP
("steal your own"), which the import vault already accepts.

### Changes

- `reality_relay.dart:115` -- `handshakeLadder`: `hellochrome_120` (597 B),
  `ios` (512 B), `hellochrome_106_shuffle` (512 B), all one segment. `android`
  and `360` are excluded because they offer no TLS 1.3 and the core refuses them
  with "REALITY handshake cannot establish" (`reality.go:186`).
- `reality_relay.dart:126` -- `wideHelloShapes`, the measured >1448 B names, so
  a relay whose author already publishes a narrow hello is not re-dialled.
- `reality_relay.dart:162` -- `dialPlan()`: address and hello shape are separate
  axes. The head relay gets the whole ladder (a shape block hits every relay at
  once, so the question is answered in one place); later relays get the narrow
  shape plus the published one. Imported links are dialled exactly as pasted --
  rewriting a fingerprint there would override a deliberate choice.
- `vpn_controller.dart:3357` -- relays with no local history are now tried
  443-first, by partition rather than sort so the measured health order inside
  each group survives.
- `vpn_controller.dart:3368` -- the connect loop dials
  `dialPlan(queue, preferredShape:)`, and a relay's failure is charged to its
  history once, on its last shape, not once per shape.
- `vpn_controller.dart:266` -- `_maxRealityAttempts` 3 → 6. Re-dialling after a
  reset carries no penalty on these networks: the Iran whitelist study observed
  connections behaving identically immediately after a block lifted ("no
  residual effects", [#630](https://github.com/net4people/bbs/issues/630)), so
  extra dials are yield, and the existing 35 s reserve is what bounds the pass.
- Every dial now logs its shape (`REALITY dial <endpoint> hello <fp> attempt
  n/6`), which is what makes a captured live-user log able to answer this
  question for us.
- `vpn_controller.dart:3256` -- the gate that declines to run REALITY at all
  (nothing imported, community switch off) now logs why instead of returning
  `false` in silence. Before this, a log pulled off a phone on LTE showed
  SoftEther attempts and nothing else, which reads exactly like "REALITY was
  tried and failed" -- the one misreading that would have sent the next round
  of work down the wrong axis. (The sentence above this one predates 6 Nov:
  the community pool is now on by default, so the gate fires only when the
  user threw the switch -- see §19.)

### Verify

```bash
cd tool/hellosize && go run main.go            # the byte table above
flutter analyze lib/modules/core/reality/reality_relay.dart \
                lib/modules/core/vpn_controller.dart   # pre-existing lint only
flutter test test/reality_catalog_test.dart    # 13 tests, 4 new
```

The new tests pin the ladder names against Xray's fingerprint table
(transcribed from `transport/internet/tls/tls.go` at `v26.10.21`), because a
name the core does not know returns nil from `GetFingerprint` and kills every
REALITY dial with "failed to get fingerprint" before a packet leaves.

**Not device-verified.** `adb devices -l` is empty on this host and the build
proxy at `127.0.0.1:7897` is closed, so nothing here was dialled from an
Iranian cell tower. What is proven: the hello our build emitted was 1819 B, the
shapes now tried first are ≤661 B, the targets satisfy the #6861 contract, and
the plan ordering is tested. What is still a claim: that the smaller hello
completes on Irancell/MCI. The falsification is one press on the phone -- if it
still hangs, the log line names the shape that hung, and the next axis from the
sources is the transport (`tcp` → `xhttp`/`grpc`, which #5332 reports working
where tcp+REALITY is blocked), not a bigger retry list. That axis has a
precondition this repo cannot satisfy alone: `xhttp` and `grpc` are listened
for by the relay, not chosen by the client, so re-dialling a tcp-only community
relay over `xhttp` is a guaranteed handshake failure rather than an experiment.
The transport path already works for anything a user pastes -- `link`-based
relays are regenerated by the bundled config builder, so an `xhttp`+REALITY
server from a subscription is dialled exactly as its operator built it.

### The second connect stops re-asking the question

The ladder answers "which hello does this carrier drop" by spending up to three
dials to find out, and then forgot the answer: every reconnect -- after a radio
handover, a sleep, a rotate -- walked it again from the top. On a slow LTE link
that repeated search is itself the "hang up" the user reports.

- `relay_memory.dart:368` -- `recordHandshakeShape()` / `recallHandshakeShape()`:
  the hello that last carried a *verified transfer* on this network, keyed by
  network fingerprint alone. The shape is a property of the carrier, not of the
  relay -- a network that drops a two-segment hello drops it from every address
  at once -- so a per-relay record would be the wrong granularity, and a
  per-network one is the whole point.
- It is written only from `_markRealityConnected`, which the connect loop
  reaches after the data gate. A handshake alone cannot earn it, so this memory
  obeys the same rule as every other claim in this file: a low ping is not
  success.
- `reality_relay.dart:162` -- `dialPlan(queue, preferredShape:)`. The
  remembered hello leads, the head relay keeps the ladder behind it as
  insurance against a carrier that changed its mind, and later relays are
  dialled at the proven shape alone because the only question left for them is
  the address. A pasted link is still never rewritten.
- `vpn_controller.dart:3371` logs `REALITY leading with hello <fp>` so an
  exported log says whether the memory was being trusted or was stale.
- The success and data-gate lines now name the shape too
  (`CONNECTED via REALITY <endpoint> (hello <fp>, …)`), which is the datum a
  fleet-wide decision would need: which shape to publish in the catalog.

### Verify

```bash
flutter test test/reality_catalog_test.dart test/relay_memory_test.dart
```

71 tests across the relay cluster, 6 new: the remembered shape leads and is not
dialled twice, a later relay walks addresses rather than shapes, a pasted link
survives a remembered shape untouched, and the memory is scoped per network and
refuses to record on `offline`/`unknown`. Full suite at that point: 224 tests.

---

## 19. Nothing upstream was refreshing what a phone reads

The instruction was to remove what blocks or half-works and make the connect
stop failing. Two findings below changed the plan; both were measured, and one
of them killed a hypothesis this repo had already written down.

### The pipeline was never running

`vpngate-servers.yml` (hourly) and `relay-health.yml` (every 3 h) exist on this
branch only. GitHub evaluates `schedule:` for the **default branch** and nothing
else, and the default branch is a July tip that carries neither the workflows
nor the `data/` directory they write. So no cron has ever fired in production,
and the two URLs the shipped app reads first answer 404 forever:

```bash
git log -1 --format='%h %ad' --date=short origin/main
# 59066ce 2026-07-18
git ls-tree -r --name-only origin/main | grep -cE '^data/|\.github/workflows/'
# 0
for u in https://raw.githubusercontent.com/hasanabbassorathiya/BULBVPN/main/data/reality_health.json \
         https://cdn.jsdelivr.net/gh/hasanabbassorathiya/BULBVPN@main/data/reality_health.json \
         https://raw.githubusercontent.com/hasanabbassorathiya/BULBVPN/main/data/vpngate.json \
         https://cdn.jsdelivr.net/gh/hasanabbassorathiya/BULBVPN@main/data/vpngate.json; do
  printf '%s %s\n' "$(curl -s -o /dev/null -w '%{http_code}' --max-time 25 "$u")" "$u"; done
# 404, four times
```

Two consequences, both now fixed in code:

- `vpnGatePublishedLists` tried those two 404s and then fell to
  `@redesign/production-grade`, a branch nobody builds from, whose roster was
  last committed **2026-10-18**. First-non-empty-wins meant every install read
  the 19-day-old list while a 9-day-old one sat on the branch that actually
  ships, unlisted. The list now names the shipping branch.
- The health file a device could reach was the 2026-11-01 commit -- the same
  bytes the build bundles -- so `refresh()` could not deliver anything the
  bundled asset did not already have.

### The pool rotted inside five days

`data/reality_health.json` claimed 8 of 9 community relays healthy. Re-running
the Action's own probe, with the same pinned core and the same 64 KiB payload,
returned 4 of 9 -- identically, twice:

```bash
V=26.10.31
curl -sSfL -o xray.zip \
  "https://github.com/XTLS/Xray-core/releases/download/v${V}/Xray-macos-arm64-v8a.zip"
unzip -oq xray.zip -d xray-core && ./xray-core/xray version   # 26.10.31, the version the Action pins
python3 scripts/probe_reality.py --catalog assets/relays/community_reality.json \
  --out /tmp/health-pass1.json --xray ./xray-core/xray
python3 scripts/probe_reality.py --catalog assets/relays/community_reality.json \
  --out /tmp/health-pass2.json --xray ./xray-core/xray
```

Both passes: `wrote 4/9 healthy`.

| relay | 2026-11-01 | 2026-11-06 |
|---|---|---|
| community-us-1 | ok 65536 B | ok 65536 B |
| community-de-2 | ok 65536 B | ok 65536 B |
| community-pl-4 | ok 65536 B | ok 65536 B |
| community-ua-8 | ok 65536 B | ok 65536 B |
| community-hk-3 | ok 65536 B | **bad** 5508 of 65536 B, then timeout |
| community-it-6 | ok 65536 B | **bad** connect timeout |
| community-pl-7 | ok 65536 B | **bad** connect timeout |
| community-us-9 | ok 65536 B | **bad** connect timeout |
| community-ee-5 | bad TLS EOF | bad TLS EOF |

Four rented VPSes lapsed between runs. That inverts the value of an old
measurement: a dead box is usually still dead a week later, so "do not dial
this" keeps its worth, while "this forwarded 64 KiB" becomes a claim that buys
the relay the first dial. With the 2026-11-01 file a phone would rank five dead
relays as good and spend `_maxRealityAttempts` 6 of its 100 s budget on them
before reaching SoftEther -- which is the shape of the reported failure.

So `RealityHealth.scoreFor` splits by age now: inside `maxAge` it ranks both
ways, past it only the penalty is returned and a stale `ok` yields `null`. The
single production call site already read `null` as "no opinion".

### The roster-decay theory this replaced (do not re-litigate)

Earlier work concluded the bundled VPN Gate roster was ~98 % dead because only
2 of 98 bundled IPs appeared in a freshly fetched list. That is wrong. VPN Gate
returns a Score-sorted slice of a far larger pool, so leaving the list is not
dying: two consecutive fetches of the official CSV returned the same 96 IPs, and
40 sampled addresses from each of served-only, bundled-only and today's list
were 40/40 open on 443 (`Socket.connect`, 3 s timeout, from this host).
`219.100.37.105` answers on 443 and 1194 and is absent from today's list. The
bundled roster was restored byte-identical after a same-day attempt to replace
it briefly dropped that relay; `git status --porcelain data/vpngate.json` is
empty.

### The default that was blocking the fix

REALITY is on unless the user turns it off (`reality_engine.dart`,
`RealitySettings.enabled = true`). With the switch off and an empty vault --
every fresh install -- the connect never reached the engine that survives DPI;
it went straight to the blackholed SoftEther path. The consequence is stated
where the pool is offered rather than hidden behind a switch: the sheet notice
now reads "They are dialled unless you switch them off above", the switch and
the NOT PRIVATE pill are unchanged, and `fromJson` still requires an explicit
boolean, so a user who turned it off stays off across upgrades.

### Verify

```bash
flutter test test/reality_health_test.dart test/reality_settings_test.dart \
             test/server_sheet_test.dart      # 11 + 4 + 4 = 19
flutter test --no-pub                          # 231, all passed
flutter analyze --no-pub lib/ test/ tool/      # the two pre-existing items only
```

New: the stale-claim test, and a guard that reads the two shipped artifacts
against each other -- relay ids are the join key, so renaming one in the
catalog silently switches its measurements off. That guard also refuses to pass
vacuously when nothing is measured dead, and asserts no two relays share a host
(scores are keyed by host, so a shared host would hand both the same rank).

**Still not device-verified.** No adb target on this host, the build proxy is
closed, and every probe above leaves from an uncensored egress: "4 of 9
forward" is not "4 of 9 reachable from Irancell", and the four survivors may be
blocked there while the five dead are not. What is fixed regardless of that is
that a phone no longer orders its first attempts by a five-day-old assurance.

---

## Files touched by these solutions

- `android/app/src/main/kotlin/app/bulbvpn/com/SoftEtherVpnService.kt`
- `android/app/src/main/kotlin/app/bulbvpn/com/MainActivity.kt`
- `test/docs_vpn_issues_contract_test.dart` (source-level guards for the
  rules `docs/vpn-issues.md` says must not come back)
- `android/app/src/main/cpp/softether_jni.c`
- `lib/modules/core/softether_vpn.dart`
- `lib/modules/core/tunnel_liveness.dart`
- `test/tunnel_liveness_test.dart`
- `lib/modules/core/vpn_controller.dart`
- `lib/modules/core/reality/reality_engine.dart`
- `lib/modules/core/relay_target.dart`
- `lib/modules/core/relay_port_agility.dart`
- `lib/modules/core/relay_memory.dart`
- `lib/modules/core/reality/reality_health.dart`
- `lib/modules/core/data_plane_probe.dart`
- `lib/modules/core/watchdog_policy.dart`
- `lib/modules/core/log.dart`
- `lib/shared/providers/exit_ip_provider.dart`
- `lib/shared/providers/data_proof_provider.dart`
- `lib/main.dart`
- `assets/relays/community_reality.json`
- `data/reality_health.json`
- `scripts/probe_reality.py`
- `.github/workflows/relay-health.yml`
- `.github/workflows/ci.yml`
- `test/data_plane_probe_test.dart`
- `test/watchdog_policy_test.dart`
- `test/reality_health_test.dart`
- `test/relay_memory_test.dart`
- `lib/modules/core/relay_reachability.dart`
- `test/relay_port_agility_test.dart`
- `test/relay_memory_test.dart`
- `test/relay_reachability_test.dart`
- `lib/modules/core/vpn_session_store.dart`
- `lib/shared/providers/connection_state_provider.dart`
- `lib/modules/main/presentation/screens/main_screen.dart`
- `lib/modules/settings/presentation/screens/settings_screen.dart`
- `lib/core/utils/screen_security.dart`
- `ios/PacketTunnel/SoftEtherSession.swift`
- `macos/PacketTunnel/SoftEtherSession.swift`
- `lib/shared/widgets/staggered_in.dart` (`formatDuration` negative clamp)
- `lib/modules/core/split_tunnel.dart` (read for `appliedMode` vs `isSplit`; unchanged)
- `docs/research-vpn-architecture.md` (next-generation protocol/client/control-plane research)
- `tool/hellosize/` (Go: measures the ClientHello each fingerprint sends)
- `lib/modules/core/reality/reality_relay.dart` (`handshakeLadder`,
  `wideHelloShapes`, `dialPlan`)
- `test/reality_catalog_test.dart` (ladder names pinned against Xray's
  fingerprint table, dial-plan order, remembered shape, link passthrough)
- `docs/connection-solutions.md` (this log)

---

## Server supply and speed ranking (2026-12-13)

**Problem.** The bundled VPN Gate list held 106 rows pulled from five API
samples, and the app ranked relays by the CSV score. That score is published by
the volunteer, not measured, so a fast-looking row could be a host that no
longer answered. The first dial window spent its budget on those rows.

**What changed.**

- `scripts/fetch_vpngate.py` takes up to 12 samples (`--samples`) and stops at
  400 rows (`--max-rows`). The public endpoint returns one cached sample of
  about 95-100 hosts, so this alone cannot grow the list; the value is a wider
  union when the endpoint rotates.
- The same script keeps the relays that carried verified sessions before
  (`PINNED`: `219.100.37.105`, `219.100.37.187`) even when the sample drops
  them. Both answered the handshake in 1271 ms and 1259 ms on 2026-12-13.
- `scripts/probe_vpngate.py` now handshakes each relay twice and publishes the
  faster sample plus `jitter_ms` (the spread between the two). One sample on a
  volunteer host can pay a cold start the next dial never pays, so a single
  number misranks a fast relay.
- The catalog ranks two measured-alive relays by a coarse latency bucket
  (<=400 ms, <=900 ms, <=1800 ms, slower), then by the capacity the catalog
  measured, then by the CSV score. A 20 ms handshake difference across an ocean
  is noise; a relay with ten times the published bandwidth is the faster
  connection.
- A relay measured alive only on 992 or 1194 is now dialled on that listener.
  `VpnServer.port` carries it through the catalog, both connect paths and the
  TLS sweep, and port agility still adds the 443 fallback.
- The on-device latency sweep skips relays the published file measured dead,
  so a 99-row catalog no longer costs 99 four-second timeouts.
- `.github/workflows/vpngate-servers.yml` probes the new roster in the same
  hourly run, so the health file always describes the list that is published.

**Measured on 2026-12-13 (local run).**

| Item | Result |
|---|---|
| Catalog rows | 99, across 14 countries |
| Relays answering the handshake | 20 / 99 |
| Fastest measured handshake | 500 ms (`130.49.155.123`), 556 ms (`150.40.105.25`) |
| Next group | 1149-1157 ms, all `219.100.*` volunteer hosts |
| Handshake jitter (best vs second sample) | 6-164 ms on the live relays |
| `flutter analyze` | 62 pre-existing info/warning issues, 0 errors |
| `flutter test` | 236 tests, all pass |

### REALITY pool refresh

`scripts/refresh_reality_pool.py` pulled the community aggregators and dialled
300 candidates with a real Xray session. Only relays that moved a 64 KiB
payload are shipped, ranked by measured throughput:

| Item | Before | After |
|---|---|---|
| RELAY pool | 28 (8 share-link) | 36 (26 REALITY + 10 share-link) |
| Data-plane gate | 4 / 28 healthy | 36 / 36 shipped after a live download |
| Live session, 3 runs | 669-1472 ms to first byte | 626-653 ms to first byte |

The live session test (`flutter test tool/live/reality_session_live_test.dart`)
ran green against the new pool: host direct IP `192.228.119.22`, exit
`152.53.239.182` (DE) through `vc-877b51a928`, and the same relay returned the
DE IPv6 address on another run. A dial to an address that cannot answer ended
at the 15 s budget the test applies around the dial, which is the app's 14 s
phase cap plus slack.

**Not measured.** The new ranking was not run on a device or an emulator, so
the effect on a real connect time is unknown, and no relay in this sample
answered only on an alternate port, so that path is covered by tests, not by a
live dial.

---

## Live VPN Gate parse and the connect request (2026-12-13)

**Symptom.** The catalog showed relays, a connect press ended on "Finding a
fast path…" and then an error. The on-device fetch of the official list could
also find nothing to dial.

**Root cause found.** `VpnGateCandidates._fromCsv` split the response on `\n`
only. The live endpoint answers with CRLF, so the header's last column was
named `OpenVPN_ConfigData_Base64\r`, `indexOf` returned -1, and the parser
returned an empty list. It did that without a log line: the catalog looked
loaded and nothing was ever attempted. Replayed against a captured response,
the shipped parser returned **0 candidates from 95 relay rows**.

**Fix.**

- Split the body on `\r?\n`, trim the header, and trim every column name.
- Read the address column by the name the header gives it (`IP`), not by a
  fixed position, so a reordered mirror cannot make the tunnel dial the wrong
  cell.
- Log why a body is refused (missing header, missing base64 column) instead of
  returning an empty list in silence.
- `candidateDialTargets` is now the one place that turns ranked candidates into
  dial targets; the controller's fresh-list path calls it, so the test drives
  the same code the app runs.
- `SoftEtherVpn.connectArgs` is the one place that builds the tunnel request,
  and the channel is public so a test can answer the call the app really makes.

**Evidence, replayed in `test/vpngate_live_connect_test.dart`.**

| Item | Result |
|---|---|
| Fixture | `test/fixtures/vpngate_live.csv`, fetched 2026-12-13, 95 rows, unedited |
| Mirror fixture | `test/fixtures/vpngate_mirror.json`, same day, 98 rows |
| Parse after fix | 67 candidates (40 preferred + TCP/443 clones) |
| First candidate | `219.100.37.55:443` tcp, SNI `public-vpn-90.opengw.net`, JP |
| Credentials in profile | inline `<auth-user-pass>` with `vpn`/`vpn` |
| Pick | 8 dial targets, first on 443, one address dialled once |
| Connect request | `{host, sni, port: 443, mode: all, apps: []}`, native reply `ok` |
| Rejection path | native `{ok:false, detail:'AUTH failed'}` returns that detail |

**OpenVPN is not shipped.** The engine was removed because its AGPL-3.0 license
cannot sit in a closed-source App Store build (see `pubspec.yaml`). The tunnel
layer this app ships for VPN Gate data is SoftEther over TLS, so that is the
request the test pins. An OpenVPN request test would describe a code path the
app no longer has.

**Not proven here.** The request is proven up to the platform channel. Whether
the phone's native SoftEther client completes the hub handshake and forwards
bytes needs a device; no test in this repository can run that layer.

---

## 2026-12-13 — Android emulator: a relay connects, and where it stopped

Run on the `aafaq_pixel8` emulator (API arm64, `-gpu swiftshader_indirect`)
with the debug APK from `feat/titan-rebuild`. Host exit IP was
`192.228.119.22` (AE / Dubai, M247), measured with `curl https://ipwho.is/`.

**The app never started (found and fixed first).** `main()` awaited
`dotenv.load()` before `runApp`. `.env` is gitignored, so Flutter leaves it out
of the APK, `load()` throws `FileNotFoundError`, `main` aborts and the process
sat on the native launch window forever. Every install from a clean checkout
had this. The load is now wrapped; an empty map falls back to build-time keys.

**The launch window was light.** `splash_color` was `#E9F0EC` in both themes
and the iOS `LaunchBackground` was near-white. Both are now `#0A1523`.

**SoftEther did connect.** Log, first relay:

```
DHCP: Your IP 10.211.1.211 / Router 10.211.254.254
assigned 10.211.1.211/16
FdAdapter swapped rx_fd 185 -> 188
session up tun=10.211.1.211 effective=115.179.206.241
result ok=true detail=10.211.1.211
```

The app then refused to claim it. Its one proof was a 64 KiB download from
`speed.cloudflare.com`, which returned 0 bytes through that relay, so
`_verifyTunnelThroughput` logged "carried only 0 KiB; switching" and tore the
tunnel down. Two things show that call was wrong:

- The library was carrying packets (`DIAG dl=0.2Mbps(62p)`).
- `ipwho.is` answered through the tunnel with `186.247.39.73`, an address that
  is not the host's. The exit IP did change.

**Fix.** When the bulk probe returns 0, the controller now asks a small lookup
(`ipwho.is`, then `1.1.1.1/cdn-cgi/trace`). A body received through the tunnel
proves the data path. It claims the session, records no throughput figure (a
300-byte answer says nothing about speed) and lets the watchdog measure again
on its next interval.

**Result after the fix.** With the SoftEther streak spent, the dial policy put
REALITY first. A real connect:

```
REALITY dial 152.53.239.182 (DE) hello chrome attempt 1/12
RealityEngine CONNECTED DE/152.53.239.182 in 4577ms
CONNECTED via REALITY ... 134769B in 2465ms, rtt 976ms, exit 152.53.239.182 DE
[ExitIp] resolved 152.53.239.182 (DE)
[IpWho] AFTER resolved 152.53.239.182 (DE/Nuremberg)
Data plane verified through 152.53.239.182
```

The orb reached Connected, the location card read Germany, and the exit IP
shown (`152.53.239.182`, DE / Nuremberg via ipwho.is) differs from the host
(`192.228.119.22`, AE). The speed face measured 8.4 Mbps down / 5.8 up /
223 ms on the emulator with the tunnel off.

**Not proven.** Community SoftEther relays on this emulator did not pass the
bulk host, and DNS inside both tunnels timed out for `speed.cloudflare.com`
and `www.cloudflare.com`; `ipwho.is` answered. A phone on a real carrier is
still the place to judge relay quality.
