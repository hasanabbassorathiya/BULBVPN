# BULB VPN — VPN-first recovery, then Surfshark-language redesign

Premise (confirmed by user, 2026-12-08): redo the app UI following Surfshark's
design language, on top of the live codebase (HEAD == release == the store
build), never discarding the VPN engine.

## What we take from Surfshark (interaction + visual language)
- Deep navy field (#0A2438 family) with a single teal accent (#1EBFBF family)
- One primary action: the circular power button. "QUICK CONNECT" label above/under it.
- Location row directly under the button: flag + country + chevron → full-screen
  server list (flags, ping, "fastest" pinning, search)
- Bottom bar: 3 tabs max (VPN / Stats disabled for guests? keep minimal: VPN + Settings)
- Type: Inter/SF-like sans, single weight ramp; numbers in tabular/mono
- Motion: 200-280ms ease-out, no bounce; ring pulse while connecting only
- States: one word + one sentence. No telemetry wall, no dev traces, no "RELAYS" rankings on the home face.

## What we never copy
- Surfshark name, logo, trade dress, app icons, store assets.

## Triage (from user 2026-12-08)
- "works on WiFi, fails on Irancell/MCI mobile" — relay/DPI problem, not UI.
  Do not "solve" it in the skin; fix engine path on device.
- "no servers / no protocols" — the location sheet exists but was undiscoverable;
  surface it. Protocol selection lives in Settings (like Surfshark), not home.

## Phase order
1. Connect face (done this session) — one orb, location pill, live strip.
2. Location sheet rebuild: search + flags + ping + "Fastest" first
3. Settings: protocol picker (WireGuard / Automatic / OpenVPN-tier options we ship),
   kill switch, auto-connect, about/licenses
4. Home logomark: replace wordmark with proper BULB mark + wordmark (asset needed from user)
5. Device pass on iPhone (Irancell LTE + home Wi-Fi) before any release

## Open items needing the user
- Phone reachable state (currently 'unavailable' per devicectl)
- Permission to make local WIP commits (protect uncommitted work from the
  environment's auto-stash behaviour)

## Problem statement
User verdict on current build: UI is confusing, engineer-brained, hides servers,
shows jargon, and does not feel trustworthy at a glance. Live app (HEAD) design
is preferred but also not competitive with Surfshark/Nord-class polish.
Second verdict: the app does not connect reliably, especially on Iranian
mobile data (works on Wi-Fi, fails on Irancell/MCI). That is the core product
failure and is handled by the VPN engine work, not by this redesign.

## Goals
1. One-thumb connect UX: land, tap orb, done.
2. Servers discoverable: location pill on home; sheet with flag, ping, pinned fastest.
3. Surfshark-grade visual finish: navy field, single teal accent, type led by Vazirmatn, Geist Mono for numerals.
4. Zero regression to the VPN engine (Iranian reliability work stays intact).

## Non-goals
- No VPN engine rewrite in this effort.
- No new server sources; the existing pool stays until separately approved.
- No trademarked assets or literal Surfshark marks; language and grammar only.

## Scope (this effort)
Screen order: (1) Connect face [done in code this session], (2) Location sheet,
(3) Settings (Protocol row -> AUTOMATIC explanation; kill switch; auto-connect),
(4) Splash + navbar alignment check, (5) speed test consistency pass.

## Constraints
- Flutter, existing state (Riverpod) and theme (context.simple / SimpleColors).
- Iran-first: Vazirmatn for Latin+Persian; RTL must stay legal; no fake scarcity.
- Release targets: builds must pass analyze + existing tests (195/196) plus goldens after.
- Device proof required before calling done: iPhone on Irancell LTE, compare Wi-Fi vs mobile.

## Verification
- flutter analyze clean; test suite green (pre-existing reality_health failure noted)
- macOS debug run for layout sanity; screenshots each phase
- On-device: tap Connect; pass if tunnel establishes on Wi-Fi AND mobile data with logs attached

## Risks
- iPhone currently unavailable to tooling (devicectl: unavailable) -> on-device gate blocked.
- Engine blocked on Irancell may not be solvable client-side; if so, scope shrinks to UI + honest failure states.

## Premises (confirmed by user, 2026-12-08)
1. Baseline = this branch (HEAD == store build). VPN engine is off-limits; redesign sits on top.
2. Surfshark = design language, not legal identity. Navy/teal, orb-first, location-first flow.
3. Iranian mobile-data connectivity is the core problem; UI cannot fix it, engine + relay pool + device proof must.
4. No "done" claims without on-device verification (iPhone via devicectl).

Refused/judged: "redo from scratch on main" — would drop 43 VPN-critical commits; rejected by user instruction to keep HEAD baseline.

## Decisions log
- 2026-12-08 D1: Branch = feat/android-ir-network-reliability (not main). User approved ("all").
- 2026-12-08 D2: Surfshark language, no trademarked assets. User approved.
- 2026-12-08 D3: Plan-gate auto-approve given; device verification still required.
- 2026-12-08 D4: User authorized one WIP commit to protect uncommitted work (committed as d797109).

## Triage (2026-12-08, user-approved: option A)
CEO-phase finding (independent review): on Iranian networks BOTH Wi-Fi and
mobile data are unproven — Sorathiyas Wi-Fi showed REALITY 0/9 with zero bytes
moved. Shipping the redesign first would polish a tunnel that does not carry
bytes. Plan re-ordered:

Phase 1 (now): VPN proof on Iranian networks
  1. Device matrix: iPhone on Irancell LTE + home Wi-Fi; Android if reachable
  2. Fail-closed connect semantics + verified-connected only (per docs/vpn-issues.md remediation order)
  3. IKEv2 path (owner-endorsed): client config + server for all 4 platforms
  4. Gate: IKEv2 connects + carries TCP bytes on Irancell, 10/10 attempts
Phase 2: Surfshark redesign (this doc's sections 1-5) — after Phase 1 gate
