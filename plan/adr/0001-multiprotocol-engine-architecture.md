# ADR 0001: Multi-Protocol Engine Architecture

- **Status:** Accepted
- **Date:** 2026-11-21
- **Source:** `plan/vpn-plan.md`, `plan/vpn-protocol-plan.md`

## Context

BULBVPN must deliver censorship-resistant connectivity across high-restriction
networks (Iran, Iraq, Syria, and others), where different carriers block
different protocols. A single tunnel type cannot survive every network. The
existing VPN core on the `fullvpn` branch already implements REALITY/VLESS,
SoftEther, and the supporting machinery (kill switch, split tunnel, VPN Gate
catalog, relay memory, data-plane verification), but protocol coverage is
partial: VMess, Trojan, Shadowsocks, Hysteria2, and WireGuard are planned but
not yet wired.

## Decision

Adopt a **protocol abstraction layer** with an `VpnEngine` interface
(`connect`, `disconnect`, `status`, `statistics`) implemented per protocol, and
an **engine router** that selects an engine by protocol and platform.

- Apple (iOS/macOS): all engines available — REALITY first, then SoftEther as
  the fallback.
- Android: REALITY/XHTTP only; SoftEther and legacy paths are black-holed by
  carriers and must not be dialled.
- Windows: REALITY/XHTTP.

Each engine is bound to a permissively-licensed implementation (MIT / MPL 2.0 /
Apache 2.0). The engine does its own transport, and a common data-plane probe
confirms traffic actually crossed before the UI shows "Connected."

## Consequences

- One clean integration point for new protocols; new engines plug in without
  touching the connection controller's orchestration.
- Protocol fallback is a router concern, not a UI concern; the UI stays a
  single "Connect" surface with an honest witness line.
- Platforms intentionally diverge (Android never dials SoftEther), so engine
  selection must be explicit per platform, never a single global ordering.

## Protocol matrix (from `plan/vpn-plan.md` §3)

| Protocol | License | Status |
|---|---|---|
| VLESS + REALITY | per-real impl | Implemented (`reality/`) |
| SoftEther | Apache 2.0 | Implemented (`softvpn.dart`) |
| VMess | MIT | To wire |
| Trojan | MIT | To wire |
| Shadowsocks | MIT | To wire |
| Hysteria2 | MIT | To wire |
| WireGuard | MIT / Apache 2.0 | To wire |
| OpenVPN | AGPL 3.0 | Removed — see ADR 0002 |
