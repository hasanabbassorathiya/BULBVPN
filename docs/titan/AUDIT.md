# TITAN — Connection failure audit

Branch: `feat/titan-rebuild`
Scope: every documented connection failure that the reconstruction must fix.
Sources: `docs/vpn-issues.md`, `docs/connection-solutions.md`,
`docs/research-vpn-architecture.md`, `docs/lantern-integration-progress.md`,
`docs/instruction.md`.

Evidence labels follow the existing docs: **device-proven**, **host-proven**,
**source-proven**, or **open**.

## P0 — the tunnel can be wrong or can lie

| # | Failure | Cause | Evidence | TITAN fix |
|---|---|---|---|---|
| 1 | UI says Connected over a dead tunnel | The engine flag and a persisted session were trusted independently | device-proven (`nread_max=0B`, `nc` timeout) | One state owner. A session is Connected only after a real transfer passes. |
| 2 | Picker country differs from exit country | Connect path and UI each chose a relay | device-proven | One `RelayTarget` written only by the dial that succeeded. The UI reads that target. |
| 3 | Catalog and health files are unsigned | Loaders trust remote metadata | source-proven | Signed catalog (Ed25519), expiry check, rollback check. No unsigned relay injection. |
| 4 | IPv6 bypasses the tunnel on iOS and macOS | Only IPv4 routes were installed | device-proven | Install an IPv6 ULA plus default route; drop non-IPv4 inside the pump. |
| 5 | App excluded from its own TUN | Exit lookup left directly and reported the carrier IP | device-proven | App stays inside the TUN; only the engine socket uses `protect()`. |
| 6 | Split allow-list can act as a full tunnel | The plugin cannot express an allow list | source-proven | Reject an unsupported mode. Never over-route silently. |

## P1 — connection is slow or unreliable

| # | Failure | Cause | Evidence | TITAN fix |
|---|---|---|---|---|
| 7 | Stale relay pool | Only the bundled catalog was used when the fresh fetch was blocked | device-proven | Per-relay reachability cache, warm probes, and a fresh fetch inside the connect budget. |
| 8 | One global last-good relay | A relay that worked on Wi-Fi was dialled first on mobile | device-proven | Per-network memory with 30-day TTL and bounded size. |
| 9 | Sequential catalog sources | The first source could time out and block the mirror | source-proven | Race all sources; first non-empty result wins; keep a disk cache. |
| 10 | Dead relays re-probed every press | No memory of recent failures | source-proven | Demote recent failures. Re-test only when every other target misses. |
| 11 | Recovery budget spent across a handover | The old network consumed the budget | device-proven | Reset the budget on a new network. Abort a dial bound to the old one. |
| 12 | Same-country exit in auto mode | Latency ranking prefers a local VPN Gate exit | device-proven | Move same-country exits behind foreign exits unless the user picked a country. |
| 13 | TCP accept counted as reachability | A middlebox answers the handshake | device-proven | Time a real TLS handshake. Show “—” when no handshake completes. |
| 14 | Hardcoded DNS | Every tunnel got `1.1.1.1` and `8.8.8.8` | device-proven | Use the DHCP gateway DNS first, public DNS second. |
| 15 | Android dials a dead data path | The remembered-TUN fast path reused an old address | device-proven | Always run placeholder → connect → DHCP → routed TUN swap. |
| 16 | Handshake teardown from another thread | A network callback stopped `nativeConnect` in flight | device-proven | Stop only while in flight; never free native state under a live call. |
| 17 | Session restore fights the OS | App process and tunnel do not share a lifetime | device-proven | Ask the OS for VPN state. Adopt a live daemon session. Clear a dead record. |

## P2 — platform and supply chain

| # | Failure | Cause | Evidence | TITAN fix |
|---|---|---|---|---|
| 18 | Android still carries SoftEther and OpenVPN native code | Legacy paths remain after the switch to Xray | source-proven | Android is Xray-only. Remove or hard-disable unused native paths. |
| 19 | Apple SoftEther has no buildable source and no simulator slice | Vendored arm64 archive; upstream is gone | source-proven | Keep it as a device-only legacy engine. Plan a replaceable engine seam. |
| 20 | Apple ordering contradicts source | Source says SoftEther-first; controller tries REALITY-first | source-proven | One explicit per-platform dial order, pinned by a test. |
| 21 | Native Xray logs are discarded | Plugin sets log level `none` | source-proven | Privacy-safe structured failure stages. No payload logging. |
| 22 | `.env` is tracked | Added before an ignore rule | source-proven | Remove from the index and rotate any secret. |
| 23 | Crashlytics native delivery is unverified | No release-build evidence | open | Prove mapping and native symbol upload on a release build. |
| 24 | Windows has no test hardware | No Windows machine in the lab | open | Keep Windows status separate. No reliability claim. |

## Lantern lessons to adopt (not its code)

Lantern is GPL-3.0. Do not link it or use its relays without a written
decision. Adopt these documented ideas:

1. Config-driven relay lists with protocol capability negotiation.
2. Background URL tests that keep a current ranking before the user taps.
3. Per-network selection history.
4. Network-change recovery that resets its budget.
5. One state owner and truthful UI.

## What TITAN changes first

1. A new server aggregation layer with source isolation and deterministic
   ranking (`lib/modules/titan/server_aggregator.dart`).
2. One connect state machine with a generation token (next phase).
3. Signed catalog verification before any relay is dialled (next phase).
4. A motion system and component architecture for the new UI
   (`docs/titan/UI-ARCHITECTURE.md`).

## Blockers this environment cannot close

- No Android/iOS device is attached. `adb devices` is empty. Native dials,
  TUN data, and store builds cannot be verified here.
- The Apple SoftEther binary has no source. A new Apple engine cannot be built
  from this tree.
- Lantern integration needs a license decision and is not started.
