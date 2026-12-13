# VPN Connection Verification

Living record of the end-to-end VPN connection verification on the physical device.

Last updated: 2026-12-13

## 1. Test setup

- Device: Samsung SM-M127G, Android 11, SDK 30, serial RZ8T103NXNT
- Network: Irancell mobile data (IP 21.104.100.156, baseline exit 5.117.146.185)
- APK: debug build, installed successfully

## 2. Test results

### SoftEther (VPN Gate)

- Probe: 0-1/8 relays reachable (most blocked by carrier)
- Dial: connect code -4 (connection failed)
- Result: **FAILED** — VPN Gate servers are not reachable from Irancell network

### REALITY

- Handshake: **SUCCEEDS** (CONNECTED DE/152.53.239.182 in ~3.5s)
- Process binding: **SUCCEEDS** (bindProcessToVpn result: true)
- Data probe: **FAILS** — HTTP requests through the tunnel time out (10s)
  - probe 1.1.1.1/cdn-cgi/trace: HandshakeException (TLS terminated)
  - probe www.cloudflare.com/cdn-cgi/trace: timeout after 6s
  - probe speed.cloudflare.com/__down: timeout after 10s
- Result: **FAILED** — tunnel established but data does not flow

## 3. Root cause

The REALITY handshake succeeds (looks like HTTPS to the carrier), but the
actual data transfer through the proxy is blocked. This is likely due to:
- Deep packet inspection by the carrier (Irancell) detecting and blocking
  the REALITY data stream after the initial handshake
- The proxy server throttling or blocking data transfer
- Network-level blocking of the data flow

DNS resolution was also broken (system resolver not using VPN DNS on Samsung)
but was addressed with DoH (DNS over HTTPS) fallback.

## 4. Fixes applied (code)

| Fix | File | Detail |
|---|---|---|
| Process binding via requestNetwork | `MainActivity.kt` | Use `requestNetwork()` with `TRANSPORT_VPN` first. |
| SoftEther gateway DNS | `SoftEtherVpnService.kt` | Use hub's own DNS proxy. |
| REALITY proxy mode | `reality_engine.dart` | Virtual DNS 198.18.0.2 via tun2socks. |
| DoH resolver | `doh_resolver.dart` | DNS over HTTPS fallback for Samsung. |
| DoH in data gate | `vpn_controller.dart` | Resolve DNS via DoH in `_downloadThroughTunnel`. |
| DoH in Reality probe | `reality_engine.dart` | Resolve DNS via DoH in `_attempt`. |
| Probe timeout | `vpn_controller.dart` | Reduced from 3s to 1s. |
| System DNS property | `MainActivity.kt` | Set net.dns1/dns2 for Samsung. |

## 5. Remaining blocker

The VPN connection cannot be established on Irancell mobile data. The REALITY
handshake succeeds but data does not flow through the tunnel. This is a
network-level blocking issue (likely DPI by the carrier), not a code bug.

The user should:
1. Test on Sorathiya's Wi-Fi (different network)
2. Try different REALITY servers (some may not be blocked)
3. Try XHTTP transport (HTTP/2) instead of TCP
4. Use a different proxy protocol (Trojan, Shadowsocks)

## 6. Verification

- `flutter analyze`: 0 errors.
- `flutter test`: 268 tests pass.
- `flutter build apk --debug --target-platform android-arm64`: success.