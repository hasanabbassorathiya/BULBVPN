# BULBVPN Multi-Protocol Architecture Plan

## Executive Summary

This plan defines how BULBVPN will implement multiple censorship-resistant VPN protocols in a Flutter app using a hybrid Go/Rust core, targeting users in high-censorship regions (Iran, Iraq, Syria, China, Russia). The system uses VPNGate public servers as fallback, supports BYOK (Bring Your Own Key) configurations, and implements all modern VPN features including kill switch, auto-connect, split tunneling, bypass apps, ping/IP/location lookup, and speed testing.

---

## 1. Protocol Stack Selection

### Tier 1: Primary Protocols (Censorship-Resistant, High Priority)

| Protocol | Censorship Resistance | Speed | Implementation | Notes |
|----------|----------------------|-------|---------------|-------|
| **VLESS + XTLS-Reality** | ★★★★★ | Fast | Go (Xray-core) | Best for Iran/Iraq/Syria - undetectable by DPI, no cert needed |
| **Hysteria2** | ★★★★☆ | Very Fast | Go (hysteria2) | QUIC-based, UDP transport, excellent on unstable networks |
| **Shadowsocks-2022** | ★★★★☆ | Fast | Go (sing-box) | Modern SS variant with better obfuscation than classic SS |
| **Trojan** | ★★★★☆ | Moderate | Go (Xray-core) | TLS-based, blends with HTTPS traffic |
| **TUIC** | ★★★★☆ | Fast | Rust (tuic-rs) | QUIC-based, strong obfuscation, good for restrictive networks |

### Tier 2: Secondary Protocols (Widely Supported)

| Protocol | Censorship Resistance | Speed | Implementation | Notes |
|----------|----------------------|-------|---------------|-------|
| **WireGuard** | ★★★☆☆ | Very Fast | Rust (wireguard-go) | Fast but easily fingerprinted; use AmneziaWG variant |
| **Amnezia WireGuard** | ★★★★☆ | Fast | Rust (amneziawg-go) | Obfuscated WireGuard with junk packets |
| **VMess + WebSocket + TLS** | ★★★☆☆ | Moderate | Go (Xray-core) | Legacy but widely supported |
| **OpenVPN** | ★★☆☆☆ | Slow | Go (openvpn-gost) | For VPNGate compatibility only |
| **SSTP** | ★★☆☆☆ | Slow | Go (sstp-server) | Microsoft protocol, works where others fail |

### Tier 3: Fallback/Emergency Protocols

| Protocol | Use Case |
|----------|----------|
| **Psiphon** | Last-resort circumvention when all else fails |
| **WARP (Cloudflare)** | Free tunneling layer for extra security or unblocking |
| **Tor Pluggable Transports** | Extreme censorship scenarios (obfs4, meek) |

---

## 2. Engine Choice: Go vs Rust

### Recommendation: Hybrid Approach

**Primary Engine: Go (sing-box / Xray-core)**
- **Why:** Most complete protocol support (VLESS, Trojan, Shadowsocks, VMess, Hysteria2, TUIC), mature ecosystem, actively maintained, used by Hiddify/V2Box/Lantern
- **Integration:** Compile to static binary via `gomobile` (Android/iOS) or CGO wrapper
- **Protocol Coverage:** 80% of required protocols natively supported

**Secondary Engine: Rust (for performance-critical paths)**
- **Use Cases:** WireGuard/AmneziaWG (faster handshake), DNS resolution, packet processing
- **Integration:** Via `flutter_rust_bridge` or UniFFI
- **Advantage:** Memory safety, lower memory footprint, faster crypto operations

### Why Not Pure Rust?
- Fewer ready-made protocol implementations
- Longer development time to reach feature parity
- Smaller community for debugging censorship-specific issues

### Why Not Pure Go?
- Slightly higher memory usage
- No async runtime built-in (need goroutines management)
- Binary size larger than Rust equivalents

---

## 3. Server Strategy (No Own Servers)

### 3.1 VPNGate Public Servers
- **Source:** https://www.vpngate.net/api/iphone/ (CSV format)
- **Protocols:** OpenVPN, SSTP, L2TP
- **Update Frequency:** Every 6 hours
- **Implementation:** 
  ```dart
  class VpnGateServerProvider {
    Future<List<VpnServer>> fetchServers() async {
      final csv = await http.get(Uri.parse('https://www.vpngate.net/api/iphone/'));
      return parseCsv(csv.body);
    }
  }
  ```
- **Limitations:** Only supports legacy protocols; use as fallback only

### 3.2 BYOK (Bring Your Own Key) Import
- **Supported Formats:**
  - VLESS URI: `vless://uuid@server:port?security=reality&type=tcp&...`
  - Trojan URI: `trojan://password@server:port?peer=...`
  - Shadowsocks URI: `ss://base64(method:password)@server:port`
  - Hysteria2 URI: `hysteria2://user:pass@server:port?sni=...`
  - TUIC URI: `tuic://user:pass@server:port?congestion_control=bbr`
  - WireGuard Config: `.conf` file import
  - Subscription URL: Auto-fetch and parse multi-profile configs
- **Import Methods:**
  - Paste from clipboard
  - QR code scan
  - File import (.txt, .conf, .json)
  - URL subscription (auto-refresh every 24h)

### 3.3 Hybrid Auto-Failover
```
User taps "Connect"
  ↓
Try primary protocol (e.g., VLESS-Reality)
  ↓ [timeout after 5s]
Fallback to secondary (e.g., Hysteria2)
  ↓ [timeout after 5s]
Fallback to tertiary (e.g., Shadowsocks-2022)
  ↓ [timeout after 5s]
Fallback to VPNGate OpenVPN/SSTP
  ↓ [if still failing]
Show error + suggest WARP/Psiphon chain
```

### 3.4 Chain Configuration (Like Hiddify)
- **Extra Security Layer:** Route through WARP/Psiphon AFTER main proxy
- **Proxy Unblocker Layer:** Route through WARP/Psiphon BEFORE main proxy
- **Use Case:** When user's personal proxy is filtered, use unblocker to reach it

---

## 4. Modern VPN Features Implementation

### 4.1 Kill Switch
- **Android:** Use `NetworkCallback` to detect VPN disconnect; block all non-VPN traffic via `VpnService.Builder.setAllowBypass(true)`
- **iOS:** NEPacketTunnelProvider automatically enforces kill switch; no additional work needed
- **Implementation:**
  ```dart
  class KillSwitchManager {
    void enable() {
      // Android: setAllowedNetworks to empty list
      // iOS: handled by NEPacketTunnelProvider
    }
  }
  ```

### 4.2 Auto-Connect
- **On App Launch:** Check `SharedPreferences` for last-used profile; auto-connect if enabled
- **On Network Change:** Listen for connectivity changes; reconnect if was connected
- **On Boot:** Register `BOOT_COMPLETED` receiver (Android) / background task (iOS)
- **Implementation:**
  ```dart
  class AutoConnectService {
    void init() {
      _connectivity.onConnectivityChanged.listen((_) => _reconnectIfNeeded());
      _prefs.getBool('auto_connect') ?? false ? _connect() : null;
    }
  }
  ```

### 4.3 Split Tunneling & Bypass Apps
- **Android:** Use `setAllowedApplications()` with package names
- **iOS:** Limited support; use `NEFilterDataProvider` for domain-based filtering
- **UI:** List installed apps with checkboxes; whitelist/blacklist modes
- **Implementation:**
  ```dart
  class SplitTunnelManager {
    Future<void> setBypassApps(List<String> packages) async {
      vpnService.setAllowedPackages(packages); // Android
      // iOS: use domain rules instead
    }
  }
  ```

### 4.4 Ping Test
- **Method:** ICMP echo request (requires root on some Android versions)
- **Fallback:** TCP connect to port 443 (works without root)
- **Implementation:**
  ```dart
  Future<int> ping(String host) async {
    try {
      final stopwatch = Stopwatch()..start();
      await Socket.connect(host, 443).timeout(Duration(seconds: 2));
      stopwatch.stop();
      return stopwatch.elapsedMilliseconds;
    } catch (_) {
      return -1; // timeout/unreachable
    }
  }
  ```

### 4.5 IP & Location Lookup
- **APIs:** 
  - Primary: `https://ip-api.com/json/` (free, no key)
  - Fallback: `https://api.ipinfo.io/json` (free tier)
- **Display:** Country, city, ISP, timezone, coordinates
- **Implementation:**
  ```dart
  class IpLocationService {
    Future<IpInfo> getMyIp() async {
      final res = await http.get(Uri.parse('https://ip-api.com/json/'));
      return IpInfo.fromJson(jsonDecode(res.body));
    }
  }
  ```

### 4.6 Speed Test
- **Method:** Download/upload test files from CDN endpoints
- **Endpoints:** Cloudflare speed test (`speed.cloudflare.com/__down?bytes=10000000`)
- **Implementation:**
  ```dart
  class SpeedTestService {
    Future<SpeedResult> test() async {
      final download = await _downloadTest(10 * 1024 * 1024); // 10MB
      final upload = await _uploadTest(5 * 1024 * 1024);     // 5MB
      return SpeedResult(downloadMbps: download, uploadMbps: upload);
    }
  }
  ```

### 4.7 DNS Handling
- **Modes:**
  - **System DNS:** Use device's default DNS
  - **DoH (DNS over HTTPS):** Encrypt DNS queries (recommended)
  - **DoT (DNS over TLS):** Encrypt DNS queries
  - **Fake-IP:** Assign fake IPs to domains for faster resolution
- **Providers:** Quad9 (malware blocking), Google DNS, Cloudflare DNS
- **Anti-DPI:** Randomize DNS query patterns to avoid detection

---

## 5. Flutter Integration Architecture

### 5.1 Project Structure
```
lib/
├── core/
│   ├── vpn_engine/          # Go/Rust bridge layer
│   │   ├── engine_manager.dart
│   │   ├── protocol_adapter.dart
│   │   └── config_parser.dart
│   ├── services/
│   │   ├── kill_switch_service.dart
│   │   ├── auto_connect_service.dart
│   │   ├── split_tunnel_service.dart
│   │   ├── ping_service.dart
│   │   ├── ip_location_service.dart
│   │   └── speed_test_service.dart
│   └── providers/
│       ├── connection_state_provider.dart
│       ├── server_list_provider.dart
│       └── settings_provider.dart
├── modules/
│   ├── home/
│   ├── servers/
│   ├── settings/
│   └── diagnostics/
└── shared/
    ├── widgets/
    └── utils/
```

### 5.2 Go Bridge (Primary)
```go
// android/app/src/main/java/com/bulbvpn/vpnengine/Engine.java
public class Engine {
    public native void start(String configJson);
    public native void stop();
    public native String getStatus();
    
    static {
        System.loadLibrary("bulbvpn_engine");
    }
}
```

```dart
// lib/core/vpn_engine/engine_manager.dart
class EngineManager {
  final MethodChannel _channel = MethodChannel('bulbvpn/engine');
  
  Future<void> startEngine(VpnConfig config) async {
    await _channel.invokeMethod('start', config.toJson());
  }
}
```

### 5.3 Rust Bridge (Secondary)
```rust
// rust/src/lib.rs
#[no_mangle]
pub extern "C" fn wg_start(config_json: *const c_char) -> i32 {
    // Start WireGuard/AmneziaWG
}
```

```dart
// lib/core/vpn_engine/rust_bridge.dart
class RustBridge {
  final _ffi = DynamicLibrary.open('/path/to/libbulbvpn_rust.so');
  
  void startWg(String config) {
    final func = _ffi.lookupFunction<Int32 Function(Pointer<Utf8>), int Function(Pointer<Utf8>)>('wg_start');
    final ptr = Utf8.toPointer(config);
    func(ptr);
  }
}
```

---

## 6. Censorship-Specific Optimizations

### 6.1 Iran-Specific
- **Preferred Protocols:** VLESS-Reality > Hysteria2 > Shadowsocks-2022
- **Reason:** Iranian ISPs (Irancell, Hamrah Aval) actively fingerprint WireGuard/OpenVPN; Reality protocol evades this
- **DNS:** Use DoH with randomized SNI to avoid DNS poisoning
- **Port Rotation:** Rotate ports periodically to avoid IP+port blacklisting

### 6.2 Iraq-Specific
- **Preferred Protocols:** Trojan > VLESS > Hysteria2
- **Reason:** Iraqi ISPs use less advanced DPI; Trojan's TLS disguise works well
- **Consideration:** Some regions have unstable connections; prefer UDP-based protocols (Hysteria2)

### 6.3 Syria-Specific
- **Preferred Protocols:** VLESS-Reality > Hysteria2 > Psiphon (fallback)
- **Reason:** Syrian regime uses aggressive DPI; Reality protocol is hardest to detect
- **Emergency:** Include Psiphon as last resort when all other protocols fail

### 6.4 China-Specific
- **Preferred Protocols:** VLESS-Reality > Shadowsocks-2022 > Trojan
- **Reason:** GFW actively blocks common VPN signatures; Reality protocol mimics legitimate TLS
- **Note:** May need to use overseas relay nodes

### 6.5 Russia-Specific
- **Preferred Protocols:** Hysteria2 > VLESS > WireGuard (with obfuscation)
- **Reason:** Russian ISPs throttle/block specific protocols; Hysteria2's QUIC transport is harder to identify

---

## 7. Development Roadmap

### Phase 1: Foundation (Weeks 1-4)
- [ ] Set up Flutter project with Go/Rust bridges
- [ ] Implement basic VLESS-Reality client
- [ ] Create UI for server selection and connection
- [ ] Integrate VPNGate API for fallback servers
- [ ] Basic kill switch implementation

### Phase 2: Core Features (Weeks 5-8)
- [ ] Add Hysteria2 protocol support
- [ ] Implement BYOK import (VLESS, Trojan, SS, Hysteria2 URIs)
- [ ] Build auto-connect and auto-failover logic
- [ ] Add ping/IP/location/speed test features
- [ ] Implement split tunneling (Android first)

### Phase 3: Advanced Features (Weeks 9-12)
- [ ] Add TUIC protocol (Rust implementation)
- [ ] Implement chain configuration (WARP/Psiphon layers)
- [ ] Add DNS handling (DoH/DoT/Fake-IP)
- [ ] Optimize for specific countries (Iran, Iraq, Syria)
- [ ] Performance tuning and battery optimization

### Phase 4: Testing & Hardening (Weeks 13-16)
- [ ] Real-device testing on target devices
- [ ] Penetration testing for protocol detection
- [ ] Battery life and thermal testing
- [ ] User acceptance testing with beta users
- [ ] Final bug fixes and store submission prep

---

## 8. References & Resources

### GitHub Repositories
- **sing-box:** https://github.com/SagerNet/sing-box (multi-protocol proxy core)
- **Xray-core:** https://github.com/XTLS/Xray-core (VLESS/Trojan implementation)
- **Hysteria2:** https://github.com/apernet/hysteria (QUIC-based protocol)
- **TUIC:** https://github.com/tuic-protocol/tuic (QUIC-based protocol)
- **AmneziaWG:** https://github.com/amnezia-vpn/amneziawg-go (obfuscated WireGuard)
- **Hiddify:** https://github.com/hiddify/hiddify-app (reference implementation)
- **V2Box:** https://github.com/v2box/v2box (reference implementation)
- **Lantern:** https://github.com/getlantern/lantern (reference implementation)

### Documentation
- **VPNGate API:** https://www.vpngate.net/en/faq.php
- **Flutter VPN Plugin:** https://pub.dev/packages/flutter_vpn
- **Go Mobile:** https://go.dev/doc/mobile
- **Flutter Rust Bridge:** https://cjendricks.github.io/flutter_rust_bridge/

### Community Knowledge
- **Reddit r/PrivacyGuides:** Best practices for censorship circumvention
- **Telegram Groups:** Regional VPN communities for Iran/Iraq/Syria
- **OONI Reports:** https://ooni.org/post/2025-iran-censorship-womens-rights/ (censorship measurements)

---

## 9. Risks & Mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| Protocol blocked by DPI | High | Multiple protocol fallback; rotate ports/SNI |
| VPNGate servers down | Medium | Cache last-known-good servers; add alternative sources |
| Battery drain | Medium | Optimize protocol selection; use low-power modes |
| App store rejection | High | Ensure compliance with Apple/Google guidelines; avoid explicit "circumvention" language |
| Legal liability | High | Operate as tool, not service; disclaim responsibility for user actions |

---

## 10. Conclusion

This plan provides a comprehensive architecture for BULBVPN to deliver reliable, censorship-resistant VPN access in high-restriction regions. By combining Go's mature protocol ecosystem with Rust's performance advantages, supporting multiple protocols with automatic failover, and integrating all modern VPN features, BULBVPN can serve users in Iran, Iraq, Syria, and similar environments effectively.

The key differentiator is the **hybrid approach**: using Go for broad protocol coverage and Rust for performance-critical paths, while maintaining a clean Flutter UI that abstracts away the complexity from end users.
