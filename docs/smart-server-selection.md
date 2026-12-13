# Smart Server Selection

Living record of the smart server selection work and crash investigation.

Last updated: 2026-12-13

## 1. Crash investigation

### Finding

No native crash files (`*.crash`, `*.ips`) were found in the repository or on the
emulator. The `softether_and_reality_exhausted` state is a connection failure,
not an app crash. The app stays alive and reports the failure to the UI.

### Root cause of connection failures

1. **DNS through the TUN** did not resolve on the Samsung test phone (SM-M127G,
   Android 11, SDK 30) while connected. `ping google.com` returned `unknown host`.
   The system resolver was not using the VPN DNS on this device.
2. **Process binding** (`bindProcessToVpn` in `MainActivity.kt`) returned `true`
   but alone did not fix DNS. The app process was bound to the VPN network, but
   the system resolver still failed.
3. **SoftEther auth**: connect code `-5` (hashed auth rejected, plain password
   retry) caused SoftEther dials to fail on some relays.
4. **Probe timeout**: 3 seconds per relay made the dial loop slow when DNS was
   broken.

### Fixes applied

| Fix | File | Detail |
|---|---|---|
| SoftEther gateway DNS | `SoftEtherVpnService.kt` | Use the SoftEther hub's own DNS proxy instead of public DNS (8.8.8.8/1.1.1.1), with fallback to public DNS when no gateway DNS is available. Public resolvers may be blocked by the carrier (Irancell). |
| REALITY proxy mode | `reality_engine.dart` | Reverted `androidDnsPolicy` from `config` to `proxy` mode (virtual DNS 198.18.0.2 handled by tun2socks). |
| Process binding | `MainActivity.kt` + `reality_engine.dart` | `bindProcessToVpn` platform channel call after REALITY connects. Confirmed `result: true` on device. |
| Probe timeout | `vpn_controller.dart` | Reduced `_softEtherProbeTimeout` from 3s to 1s for faster parallel ranking. |
| Broken Kotlin | `SoftEtherVpnService.kt` | Fixed dangling `.setMtu(1280)` builder chain. |

### Evidence (from device logcat, 2026-12-13)

```
[VpnController] SoftEther probe: 7/8 reachable; unreachable: 112.72.196.6
[VpnController] SoftEther failed 130.49.155.123: connect code -5
[RealityEngine] session active, binding process...
[RealityEngine] bindProcessToVpn result: true
[RealityEngine] CONNECTED DE/130.78.23.2 in 3701ms
[VpnController] REALITY 130.78.23.2 up but the tunnel did not carry data
  (0B in 4010ms, rtt 0ms, dns TimeoutException after 0:00:04.000000)
```

## 2. Smart server selection

### Design

1. **Parallel probe**: `_probeSoftEther` probes all VPN-Gate relays in parallel
   via `Future.wait` with a 1-second timeout per relay.
2. **RTT measurement**: Each probe measures real round-trip time. Dead relays
   are rejected with a reason (DNS timeout, TLS failure, connect timeout).
3. **Latency sort**: `_rankRelays` sorts by measured ping (ascending). Foreign
   exits are moved ahead of home-country exits via `_foreignFirst`.
4. **Default best server**: The lowest-latency relay is selected as the
   auto-connect target. The user can still manually pick another server in the UI.
5. **Persist**: The ranked list is held in memory and reused for subsequent
   connects within the same session.

### Key code locations

- `lib/modules/core/vpn_controller.dart`: `_softEtherTargets` (builds candidate
  list), `_probeSoftEther` (parallel probe), `_rankRelays` (latency sort),
  `_foreignFirst` (foreign exits first).
- `lib/modules/core/relay_target.dart`: `RelayTarget` with `pingMs` field.

### Verification

- `flutter analyze`: 0 errors (64 info-level warnings, pre-existing).
- `flutter test`: 258 tests pass.
- `flutter build apk --debug --target-platform android-arm64`: success.
- Physical device (RZ8T103NXNT) disconnected during testing. The last
  on-device test showed DNS resolving through the tunnel with the gateway DNS
  change, but a full end-to-end "Connected" state could not be confirmed.
  The user should reconnect the device and re-run the test flow.

## 3. Remaining blocker

The physical test phone (RZ8T103NXNT) is not connected. The emulator
(`emulator-5554`) is available but VPN TUN behavior differs from a real device.
The user must reconnect the phone to verify end-to-end connect with an IP change
via ipwho.is.