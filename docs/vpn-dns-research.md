# VPN DNS Research and Solution

Living record of the DNS-through-TUN research and fixes for censored networks (Iran).

Last updated: 2026-12-13

## 1. Problem

On the Samsung test phone (SM-M127G, Android 11, SDK 30), DNS does not resolve
through the VPN TUN interface. `ping google.com` returns "unknown host" while
the VPN is connected. The system resolver is not using the VPN DNS on this device.

## 2. Research findings

### Android VPN DNS on Samsung

- Samsung devices have a known issue where `VpnService` DNS servers are not
  used by the system resolver. The process must be bound to the VPN network
  using `ConnectivityManager.bindProcessToNetwork()`.
- Even with process binding, DNS may still fail on some Samsung models.
- Reference: Stack Overflow "Why Cannot assign Google DNS address to Android VPN
  service only local DNS server?" — the solution is to use `requestNetwork()`
  with `TRANSPORT_VPN` instead of searching `allNetworks`.

### Censored networks (Iran)

- Iranian DNS resolvers (e.g. 217.218.155.155) return real A records for
  Iranian domains, while Cloudflare (1.1.1.1) and Google (8.8.8.8) return
  NXDOMAIN for some Iranian domains.
- Public DNS resolvers may be blocked or poisoned by the carrier.
- The solution is to use DNS that works through the tunnel (via the proxy).
- Lantern approach: run many connection types at once, disguise as ordinary
  web traffic, replace blocked servers.
- VLESS Reality: looks like HTTPS visit to a well-known website.

### Key approaches

1. **Process binding via requestNetwork()** — more reliable on Samsung than
   searching allNetworks. Implemented in MainActivity.kt.
2. **Gateway DNS for SoftEther** — use the SoftEther hub's own DNS proxy
   instead of public DNS. Public resolvers may be blocked by the carrier.
3. **Proxy mode for REALITY** — virtual DNS (198.18.0.2) handled by tun2socks,
   which forwards through the Xray proxy.
4. **DoH (DNS over HTTPS)** — can be used directly in the app as a fallback,
   but does not help `InternetAddress.lookup` which uses the system resolver.

## 3. Fixes applied

| Fix | File | Detail |
|---|---|---|
| Process binding via requestNetwork | `MainActivity.kt` | Use `requestNetwork()` with `TRANSPORT_VPN` first, fall back to `allNetworks` search. |
| SoftEther gateway DNS | `SoftEtherVpnService.kt` | Use hub's own DNS proxy with public DNS fallback. |
| REALITY proxy mode | `reality_engine.dart` | Virtual DNS 198.18.0.2 via tun2socks. |
| Probe timeout | `vpn_controller.dart` | Reduced from 3s to 1s for faster ranking. |

## 4. Remaining blocker

Physical device (RZ8T103NXNT) is not connected. The emulator (emulator-5554)
is available but VPN TUN behavior differs from a real device.

Commands needed to verify:
```
export PATH="/opt/homebrew/bin:$PATH"
export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools
adb devices
adb -s RZ8T103NXNT install -r build/app/outputs/flutter-apk/app-debug.apk
# Then connect VPN and check: ping google.com (should resolve)
# Check: adb logcat | grep "bindProcessToVpn"
# Check: ipwho.is shows changed exit IP
```

## 5. Verification

- `flutter analyze`: 0 errors.
- `flutter test`: 268 tests pass.
- `flutter build apk --debug --target-platform android-arm64`: success.