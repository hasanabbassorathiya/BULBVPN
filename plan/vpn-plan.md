# BULBVPN — Detailed Working Plan

> **Status:** Working plan (v1)
> **Branch:** `fullvpn` (current, with uncommitted changes: `.env` modified; untracked: `base/`, `design-system/`, `ios/.asc/`, `ios/Target Support Files/`, `vibe_images/`)
> **Builds:** iOS 1.1.0 in review (submission `353049b0-4a38-473f-8acc-5bad1e1b6cd7`), Android 1.1.0 live, 1.2.0 builds on TestFlight and Play internal
> **Version:** 1.2.0+22 (pubspec.yaml)

---

## 0. Executive Summary

BULBVPN is a Flutter VPN app for censorship-resistant access, Iran-first and global-ready. It runs on the existing `fullvpn` branch infrastructure — a mature VPN engine already implements REALITY/VLESS, Trojan, Shadowsocks, OpenVPN/SoftEther, kill switch, split tunnel, VPN Gate catalog, per-network relay memory, data-plane verification, and honest "Connected only after probe" semantics.

This plan reconciles the brand contradiction (DESIGN.md's dark-only "Simple VPN" vs. PRODUCT.md's Clear Air light-first contract), removes OpenVPN (AGPL-3.0 conflicts with closed-source App Store distribution), adds VMess/Trojan/Shadowsocks/Hysteria2/WireGuard engines where not yet wired, hardens server sourcing (owned relays on free/low-cost VPS, BYOS import, community opt-in, VPN Gate bootstrap fallback), and sequences monetization (RevenueCat Premium, ads remote-gated off by default).

Persian RTL layouts, WCAG AA contrast, 44×44 touch targets, and color-independent connection state are first-class requirements throughout.

---

## 1. Product & Brand Contract

### 1.1 Positioning (from PRODUCT.md)

- **Primary:** Iran — students, remote workers, families, small businesses on MCI/Irancell and home Wi-Fi. Job: "get me to the site or app I need, now, without explaining why it failed." Low tolerance for waiting, limited data, no interest in protocol names.
- **Secondary:** Global restrictive networks wanting one fast, quiet VPN without setup.
- **Tertiary:** Users with their own VPS/config (VLESS, VMess, Trojan, Shadowsocks, Hysteria2, WireGuard) who want one app that runs it well.

**The claim is client intelligence and user-owned server support, not fleet size.** BULBVPN does not operate a fleet comparable to Lantern's and must never imply it does.

### 1.2 Product Principles

1. **Proof before "Connected."** The label appears only after traffic actually crosses the tunnel.
2. **Instant means prepared, not rushed.** Warm probes, cached last-good, pre-ranked candidates do the waiting before the user taps.
3. **Every network is different, and the app remembers.** Scores keyed by network and protocol, not global.
4. **Own the edge or say so.** Public/community relays labeled, opt-in, never disguised as private.
5. **Calm surface, loud engineering.** Interface stays quiet while the system races, verifies, fails over underneath.

### 1.3 Brand Commitments (supersede DESIGN.md where they conflict)

| Element | Rule |
|---|---|
| Name | BULBVPN stays |
| Visual world | Clear Air (light-first atmospheric) + Night Air (dark variant). The old dark "Filament"/"Simple VPN" world is retired |
| Forbidden | Dark-neon VPN cliché, no purple, no fake precision, no gamified streaks |
| Voice | Terse, technical, confident. Real readings only ("Connected · Frankfurt", "84.3 Mbps"), never decorative round numbers |
| Contrast | WCAG AA in both Clear Air and Night Air |
| Touch targets | 44×44 pt minimum |
| Color-independence | Connection state carries label + icon, never color alone |
| RTL | Persian first-class, Vazirmatn for Latin+Persian, Geist Mono for figures |

### 1.4 Design Reconciliation (DESIGN.md vs Clear Air)

DESIGN.md describes a dark-mode-only "Simple VPN" system (`#0F172A` OLED ground, navy `#1E3A5F`, green `#22C55E`) and explicitly deletes the Clear Air world. This directly contradicts PRODUCT.md and `clear-air-direction.md`, which pin Clear Air as the replacement visual world.

**Resolution:** The plan adopts Clear Air / Night Air as the authoritative design direction. DESIGN.md's component library (SimpleCard, SimpleKey, SimpleSection, SimpleTermRow, SimpleTrustMark, AirPhase, RelayVerdict) is preserved as the interaction vocabulary but re-themed to Clear Air colors:
- Ground: Clear Air warm mist `#E9F0EC` → paper `#F7F4EC`; Night Air `#0B1416`
- Ink: deep green-black `#0E1B1D`; Night Air lifts teal to `#4FB3BF`
- Horizon teal: `#0E7C86` (Clear Air) / `#4FB3BF` (Night Air)
- Connected: horizon teal, not green (green reserved for "bytes crossing" per DESIGN.md semantics, but color never alone)

The `design-system/` directory (untracked) is the working design-system source; MASTER.md there currently encodes the OLD dark/terminal world (JetBrains Mono, `#0F172A`, etc.) and must be regenerated to Clear Air as part of this plan.

---

## 2. Architecture

### 2.1 High-Level Stack

| Layer | Technology | Notes |
|---|---|---|
| UI | Flutter 3.x + Riverpod + go_router | Adaptive (mobile first, tablet/foldable-safe via ConstrainedBox maxWidth 720) |
| State | flutter_riverpod ^2.5.1 | Providers for connection, servers, ping, ads, monetization |
| Navigation | go_router ^14.3.1 | Deep linking, server sheet, speed test, settings, paywall |
| Local storage | shared_preferences ^2.2.2, flutter_secure_storage ^9.2.4 | Sessions, last-good, kill switch, split tunnel, prefs |
| HTTP/network | dio ^5.7.0, http ^1.2.0 | Catalog fetch, probe, subscription validation |
| VPN tunnel | openvpn_dart (git ref 0.1.3) — **to be removed** | AGPL-3.0 conflict; replaced by per-protocol engines |
| REALITY/VLESS | flutter_vless ^1.1.6 + reality/ engine | Primary censorship-resistant path |
| XHTTP | XHTTP fallback (to wire) | REALITY fallback transport |
| VMess | To wire (MIT engine) | Required protocol |
| Trojan | To wire (MIT engine) | Required protocol |
| Shadowsocks | To wire (MIT engine) | Required protocol |
| Hysteria2 | hysteria_flutter / native (MIT) | Required protocol, UDP-based |
| WireGuard | wireguard_flutter / native (MIT/Apache-2.0) | Required protocol |
| SoftEther | softether_vpn.dart native channel | Legacy, retained (Apache-2.0) |
| OpenVPN | openvpn_dart — **removed** | AGPL-3.0, conflicts with closed-source App Store distribution |
| Analytics | Firebase Analytics (named `bulbvpn` app) | Fix: Crashlytics/Analytics init against default Firebase app while only `bulbvpn` named instance exists |
| Crashlytics | Firebase Crashlytics | Same named-app fix |
| Remote Config | firebase_remote_config | ads_enabled switch, default false |
| Ads | google_mobile_ads ^9.1.0 | Remote-gated, off by default, test ads only until inventory replaced |
| IAP | RevenueCat | Free tier + Premium subscription |

### 2.2 License Inventory (verified)

| Component | License | Status |
|---|---|---|
| libXray wrapper | MIT | ✅ Usable |
| Xray-core | MPL-2.0 | ✅ Usable, file-level copyleft, notices required |
| Hysteria2 | MIT | ✅ Usable |
| WireGuard | MIT / Apache-2.0 | ✅ Usable |
| SoftEther | Apache-2.0 | ✅ Usable (legacy) |
| openvpn_dart / ics-openvpn | AGPL-3.0 | ❌ REMOVED — conflicts with closed-source App Store distribution |
| Lantern / radiance / lantern-box / sing-box | GPL-3.0 | Reference only, no copied code, no Lantern relays |

### 2.3 Core Module Map (existing, preserved)

```
lib/modules/core/
  vpn_controller.dart        — connect/rotate/recovery/watchdog, engine selection, candidate building
  vpn_service.dart           — openvpn_dart wrapper (to be removed/replaced)
  softether_vpn.dart         — SoftEther/VPNGate native channel, kill switch
  kill_switch.dart           — kill switch store/provider
  split_tunnel.dart          — TunnelMode all/bypass/allow, SplitTunnelStore
  reality/                   — REALITY engine, relay, health, vault, link
    reality_engine.dart
    reality_relay.dart
    reality_health.dart
  data_plane_probe.dart      — data-plane verification (proves tunnel carries traffic)
  network_identity.dart      — network identity (replaces connectivity_plus)
  network_watch.dart         — network change monitoring
  relay_target.dart          — dialable relay contract + connectedRelayProvider
  relay_memory.dart          — per-network relay history
  relay_reachability.dart    — per-network TLS reachability memory
  relay_port_agility.dart    — 443/992/1194 port agility
  relay_verdict.dart         — CARRIED/PROBED/NOT PROVEN/BLOCKED/untried
  server_catalog.dart        — bundled + remote catalog
  server_grouping.dart       — server grouping for UI
  vpngate_source.dart        — VPNGate published catalog URLs
  vpngate_candidates.dart    — Candidate parsing from .ovpn
  trust_tier.dart            — TrustTier enum (owned/byos/community/bootstrap)
  tunnel_liveness.dart       — tunnel liveness
  doh_resolver.dart          — DoH resolver
  log.dart                   — logging
```

### 2.4 Connection Flow (preserved, hardened)

1. **Network check** — `NetworkStatus.checkConnectivity()`; offline → "No internet"
2. **Permissions** — iOS/macOS: Apple VPN profile install; Android: VPN + notification permission
3. **Engine selection by platform** —
   - iOS/macOS: REALITY first → SoftEther → OpenVPN (legacy, being removed)
   - Android: REALITY/XHTTP only (SoftEther/OpenVPN black-holed by carriers)
   - Windows: REALITY/XHTTP only
4. **Candidate build** — last-good → on-device catalog (ping-ordered) → fresh VPN Gate fetch (budget-aware)
5. **Reachability ranking** — subnet-spread, parallel probe batches of 10, proven-first, foreign-first (deprioritize same-country exits)
6. **Dial loop** — up to `_maxAttempts`, generation-cancelled, user-disconnect respected
7. **Throughput probe** — `verifyTunnelThroughput` proves data crosses before "Connected"
8. **Recovery** — bounded auto-reconnect, slow rotation armed once, kill switch armed on stall

### 2.5 New Architecture Additions (this plan)

- **Protocol abstraction layer** — `VpnEngine` interface with `connect`, `disconnect`, `status`, `statistics`; implementations per protocol (REALITY, XHTTP, VMess, Trojan, Shadowsocks, Hysteria2, WireGuard, SoftEther)
- **Engine router** — selects engine by protocol + platform; Android → REALITY/XHTTP only; Apple → all engines
- **Subscription/URI importer** — parse VLESS/vmess/trojan/ss/hysteria2/wireguard URIs and subscription URLs; QR scan
- **Owned relay provisioner** — VPS provisioning runbook for Oracle Cloud Always Free / Hetzner-class; relay config generation (REALITY + XHTTP)
- **Catalog trust-tier labeling** — every catalog entry carries TrustTier; UI displays `OWNED` / `YOURS` / `COMMUNITY — not private` / `BOOTSTRAP — not private`

---

## 3. Protocol Roadmap

| Protocol | Port/Transport | Censorship Role | Status | Engine |
|---|---|---|---|---|
| VLESS + REALITY | TCP/443 (TLS) | Primary anti-censorship; mimics real TLS to allowed destination | Implemented (reality/*) | flutter_vless + reality engine |
| XHTTP fallback | HTTP/1.1 or HTTP/2 | REALITY transport fallback when TCP/443 probed | To wire | flutter_vless XHTTP support |
| VMess | TCP/WebSocket | Legacy proxy protocol, common in Iran configs | To wire | MIT VMess engine |
| Trojan | TCP/443 (TLS) | Looks like HTTPS to allowed domain | To wire | MIT Trojan engine |
| Shadowsocks | TCP/UDP | Simple obfuscated proxy | To wire | MIT Shadowsocks engine |
| Hysteria2 | UDP | UDP-based, resists TCP reset/throttling | To wire | hysteria (MIT) |
| WireGuard | UDP | Fast modern VPN, easily blocked; fallback | To wire | wireguard_flutter (MIT/Apache-2.0) |
| SoftEther | TCP/443 TLS | Legacy, retained for Apple platforms | Implemented | softether_vpn.dart |
| OpenVPN | TCP/UDP | **REMOVED** — AGPL-3.0 | Removing | openvpn_dart (deleted) |

**Protocol selection logic:**
- Auto mode: app picks fastest proven path per network (REALITY preferred on Android, SoftEther preferred on Apple as backup)
- Manual mode: user picks protocol + server from sheet; strict selection locks country/server
- Premium: spare-capacity weighting (speed per session, uptime) in tie-breaks

---

## 4. Server Sourcing

### 4.1 Tiered Supply Model

| Tier | Source | Privacy | Label | Default |
|---|---|---|---|---|
| Owned | Free-tier/low-cost VPS (Oracle Cloud Always Free, Hetzner-class) operated by BULBVPN | Private | OWNED | Optimal (when available) |
| BYOS | User's own VPS / subscription URL / URI / QR | Private (user-chosen) | YOURS | First-class import |
| Community | Publicly listed volunteer relays | Not private | COMMUNITY — not private | Opt-in only |
| Bootstrap | VPN Gate (public academic relay list) | Not private | BOOTSTRAP — not private | Labeled fallback, never fast tier |

### 4.2 Owned Relays (no owned servers initially — roadmap item)

- **Phase 1 (this release):** Zero owned servers; app works entirely via BYOS + community + VPN Gate bootstrap
- **Phase 2:** Provision 2–3 relays on Oracle Cloud Always Free (Japan, Singapore, Germany) running REALITY + XHTTP
- **Phase 3:** Expand to Hetzner-class low-cost VPS (US East, UK, Netherlands) as budget allows
- Relay config generated from template; health-monitored via data_plane_probe; reachability memory per network

### 4.3 BYOS Import (first-class, not hidden)

Supported input methods:
- Subscription URL (fetch & parse base64/JSON config list)
- Single URI (vless://, vmess://, trojan://, ss://, hysteria2://, wireguard://)
- QR code scan (camera + photo library)
- Manual text entry

Parsed configs normalized to `RelayTarget` with `TrustTier.byos`. Import sheet already exists (`relay_import_sheet.dart`).

### 4.4 Community & VPN Gate

- Community relays opt-in via settings toggle; always labeled `COMMUNITY — not private`
- VPN Gate fetched on-device when catalog empty; `BOOTSTRAP — not private`; never sold as fast tier; catalog TTL 90s (30s when empty)
- `vpngate_source.dart` holds published catalog URLs (official + mirror); GitHub blocked on some IR networks → on-device fetch with fallback

### 4.5 Catalog Trust-Tier Labeling

Every `RelayTarget` carries `trustTier` (nullable). UI:
- `OWNED` — private, BULBVPN-operated
- `YOURS` — private, your server
- `COMMUNITY — not private` — public volunteer
- `BOOTSTRAP — not private` — VPN Gate fallback
- `null` — UI must not claim either way

Per `relay_target.dart` contract: the connected relay shown to user is always the one actually dialled; never infer country from picker.

---

## 5. Features

### 5.1 Core Connection

| Feature | Description | Status |
|---|---|---|
| One-tap connect | App picks fastest proven path per network | Implemented |
| Protocol picker | Manual protocol + server selection | Implemented (SoftEther); extend to all engines |
| Auto connect | Connect on network change / app launch | Implemented |
| Kill switch | Blocks all traffic when tunnel drops | Implemented (SoftEther-backed); extend to all engines |
| Split tunnel / bypass | TunnelMode all / bypass / allow per-app | Implemented (split_tunnel.dart) |
| Auto-reconnect | Bounded retry on drop; slow rotation once | Implemented |
| Per-network memory | Relay scores keyed by network | Implemented (relay_memory, relay_reachability) |
| Data-plane probe | "Connected" only after traffic crosses | Implemented (data_plane_probe.dart) |
| Port agility | 443/992/1194 SoftEther TLS | Implemented (relay_port_agility.dart) |

### 5.2 Diagnostics & Measurements

| Feature | Description | Status |
|---|---|---|
| Ping | Per-relay latency (TLS handshake, not TCP connect) | Implemented |
| IP | Exit IP display | To wire |
| Location | Exit country from catalog trust tier | Implemented (countryCode/countryName) |
| Speed test | Upload/download through tunnel | To wire (data_plane_probe measures throughput) |
| Connection trace | Engine, attempt, relay, witness line | Implemented (connect_trace_provider) |

### 5.3 Monetization

| Feature | Description | Status |
|---|---|---|
| Free tier | Full protocol access, community + bootstrap relays, ads off | Implemented |
| Premium | RevenueCat subscription; spare-capacity relay weighting, faster rotation, no ads | Partially (store metadata gaps) |
| Ads (remote-gated) | AdMob, `ads_enabled` Remote Config default false | Wired, not served |
| Paywall | Premium upsell screen | Exists (paywall_screen.dart) |

**Store metadata gaps to close before enabling:**
- ASC: 1 of 175 territories priced; missing Terms of Use link and review screenshot
- Play: zero subscription products; unresolved payments-account notification

### 5.4 Accessibility & Internationalization

| Requirement | Implementation |
|---|---|
| Persian RTL | Vazirmatn (Latin+Persian), layouts mirror; RTL first-class |
| WCAG AA contrast | Clear Air + Night Air, verified at 1.3× text scale |
| 44×44 touch targets | SimpleKey, SimpleTermRow, all interactive rows |
| Color-independent state | Label + icon + semantic, never color alone |
| Reduced motion | MediaQuery.disableAnimationsOf; cross-fade fallbacks |
| Screen reader | Labels on connect control, server rows, live metrics |
| Screenshot block | Release builds while tunnel live (`ScreenSecurity`) |

---

## 6. Censorship Evasion (Iran, Iraq, Syria)

### 6.1 Threat Model

- Active DNS poisoning, SNI filtering, TCP reset, UDP throttling on Iranian mobile (MCI, Irancell) and home/office Wi-Fi
- GitHub and some catalog mirrors blocked on IR networks
- Carriers black-hole SoftEther/OpenVPN handshakes on Android

### 6.2 Evasion Strategy

| Tactic | Implementation |
|---|---|
| REALITY on TCP/443 | Mimics TLS to allowed destination; primary anti-censorship engine |
| XHTTP fallback | HTTP transport when TCP/443 probed/blocked |
| UDP protocols (Hysteria2, WireGuard) | Resist TCP reset/throttling |
| Dial by IP | Bypasses carrier DNS poisoning in handshake path |
| Per-network memory | Remembers what worked on this network; avoids re-probing dead paths |
| Port agility | 443/992/1194 SoftEther TLS |
| Foreign-first ordering | Deprioritizes same-country exits; local exit kept as last-resort tunnel |
| Subnet-spread probing | Avoids burning budget on one dead operator cluster |
| Bounded connect budget | Hard ceiling so UI never stuck "Connecting" |

### 6.3 Evidence on Hand

- On-device connection logs from OnePlus (Iran Wi-Fi) and Samsung M12 (Irancell LTE) in `docs/connection-solutions.md` and `docs/lantern-integration-progress.md`
- Clean-room Lantern mechanism study (reference only — no code copied, no Lantern relays used)

---

## 7. Detailed Roadmap

### Phase 0 — Stabilize 1.1.0 / 1.2.0 (Immediate, this release)

- [ ] Ship iOS 1.1.0 (in review, WAITING_FOR_REVIEW, AFTER_APPROVAL release type)
- [ ] Ship Google Play 1.1.0 production (draft committed; send for review from Play Console)
- [ ] Close subscription metadata gaps: ASC price all 175 territories, Terms of Use link, review screenshot; Play subscription products; fix payments-account notification
- [ ] Fix Firebase named-app initialization (Crashlytics/Analytics against `bulbvpn` only)
- [ ] Fix macOS Runner tunnel link (undefined Flutter symbols from Firebase pods)
- [ ] Remove OpenVPN dependency (openvpn_dart, AGPL-3.0)
- [ ] Remove `connectivity_plus` (already done; network_identity used instead)

### Phase 1 — Protocol Completion (1.2.0)

- [ ] Wire VMess engine (MIT)
- [ ] Wire Trojan engine (MIT)
- [ ] Wire Shadowsocks engine (MIT)
- [ ] Wire Hysteria2 engine (MIT, UDP)
- [ ] Wire WireGuard engine (MIT/Apache-2.0)
- [ ] VLESS + REALITY XHTTP fallback wired
- [ ] Protocol abstraction layer + engine router
- [ ] Android: REALITY/XHTTP only; SoftEther/OpenVPN fallback removed

### Phase 2 — Server Sourcing Hardening (1.2.0 → 1.3.0)

- [ ] BYOS import: subscription URL, single URI, QR scan, manual entry (UI exists; wire to engine router)
- [ ] Catalog trust-tier labeling on all surfaces
- [ ] Community opt-in toggle with `COMMUNITY — not private` label
- [ ] VPN Gate bootstrap fallback (labeled, TTL-aware)
- [ ] Owned relay provisioning runbook (Oracle Cloud Always Free → Hetzner-class)

### Phase 3 — Design: Clear Air / Night Air (1.3.0)

- [ ] Regenerate `design-system/bulbvpn/MASTER.md` to Clear Air (light-first) + Night Air
- [ ] Re-theme Simple* component library to Clear Air colors (mist `#E9F0EC` → paper `#F7F4EC`, ink `#0E1B1D`, teal `#0E7C86` / Night Air `#4FB3BF`)
- [ ] Update DESIGN.md to reflect Clear Air; remove dark-only "Simple VPN" and deleted-world references
- [ ] Persian RTL verification on all screens
- [ ] WCAG AA contrast audit both themes
- [ ] 44×44 touch-target audit

### Phase 4 — Monetization Activation (1.3.0 → 1.4.0)

- [ ] Close all store subscription metadata gaps
- [ ] Enable `ads_enabled` Remote Config flag (default remains false until inventory replaced)
- [ ] Replace test ads with real inventory only after ToS/privacy compliance
- [ ] Premium features: spare-capacity relay weighting, faster rotation, no ads

### Phase 5 — Owned Relays (1.4.0+)

- [ ] Provision 2–3 relays on Oracle Cloud Always Free (REALITY + XHTTP)
- [ ] Health monitoring via data_plane_probe
- [ ] Expand to Hetzner-class VPS as budget allows

---

## 8. Known Issues & Risks

| Issue | Severity | Mitigation |
|---|---|---|
| Firebase Crashlytics/Analytics init against default app while only `bulbvpn` named instance exists | High | Fix initialization to use named `bulbvpn` app consistently |
| macOS Runner fails to link tunnel with undefined Flutter symbols from Firebase pods | Medium | Investigate pod integration; iOS targets unaffected |
| iOS 27 beta SIGSEGV from connectivity_plus | Fixed | Already removed; network_identity used |
| DESIGN.md / Clear Air contradiction | High | Reconcile in this plan; adopt Clear Air as authoritative |
| Ads Remote Config `ads_enabled` defaults false; test ads must be replaced before enabling | Medium | Keep off until inventory + compliance ready |
| Play subscription products missing; payments-account notification unresolved | Medium | Close before Premium launch |
| No owned servers initially (by design) | Low | BYOS + community + VPN Gate bootstrap cover supply |
| VPN Gate catalog can be hours stale; GitHub blocked on IR networks | Medium | On-device fetch with mirror fallback, TTL-aware |

---

## 9. Success Metrics

- **Connection success rate** on Iran mobile (MCI/Irancell) and home Wi-Fi: >90% within 30s
- **"Connected" accuracy:** label shown only after data-plane probe confirms traffic crosses
- **Reconnect time** on network change: <5s when last-good relay remembered
- **Ad revenue:** $0 until `ads_enabled` = true (remote-gated)
- **Premium attach:** measured after store metadata gaps closed
- **App store:** No rejections on privacy/encryption/subscription disclosures

---

## 10. Autoplan Readiness

The autoplan phases (CEO → Design → DX → Eng) apply to this plan. The plan is grounded in existing `fullvpn` infrastructure, with concrete file-level targets. Recommended sequence:

1. **CEO review** — scope, brand (Clear Air), monetization, server sourcing, censorship positioning
2. **Design review** — Clear Air / Night Air theming, RTL, accessibility, component library
3. **DX review** — BYOS import flow, onboarding, connect trace, error messaging
4. **Eng review** — protocol abstraction, engine removal (OpenVPN), Firebase fix, macOS link fix, roadmap sequencing

---

## 11. Immediate Next Steps (this session)

1. Write this plan document (done — `plan/vpn-plan.md`)
2. Run autoplan phases (CEO → Design → DX → Eng)
3. Begin Phase 0: OpenVPN removal, Firebase fix, macOS link fix, store metadata gaps
