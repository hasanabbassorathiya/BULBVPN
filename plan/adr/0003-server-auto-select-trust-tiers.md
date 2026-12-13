# ADR 0003: Server Auto-Select and Trust Tiers

- **Status:** Accepted
- **Date:** 2026-11-21
- **Source:** `plan/vpn-plan.md` §4 (Server Sourcing), §5 (relay memory)

## Context

BULBVPN has no owned fleet and cannot imply one. Server supply comes from
several sources with very different privacy and reliability properties, and
the app must (a) pick a working relay fast on censored networks and (b) never
misrepresent a public relay as private.

## Decision

### Tiered supply model

Every `RelayTarget` carries a `TrustTier`:

| Tier | Source | Privacy | UI label |
|---|---|---|---|
| `owned` | Free-tier/low-cost VPS operated by BULBVPN (future) | Private | `OWNED` |
| `byos` | User's own VPS / subscription URL / URI / QR | Private (user-chosen) | `YOURS` |
| `community` | Publicly listed volunteer relays | Not private | `COMMUNITY — not private` |
| `bootstrap` | VPN Gate public list | Not private | `BOOTSTRAP — not private` |

Community relays are opt-in only (settings toggle). VPN Gate is a labeled
fallback, never the fast tier, catalog TTL-aware (90s; 30s when empty).

### Auto-selection

- Candidate build order: last-good → on-device catalog (ping-ordered) →
  fresh VPN Gate fetch (budget-aware).
- Reachability ranking: subnet-spread, parallel probe batches of 10,
  proven-first, foreign-first (deprioritize same-country exits).
- Relay memory (`relay_memory.dart`, `relay_reachability.dart`) is keyed by
  network identity, not global, so what worked on this network is retried
  first.
- "Connected" is shown only after the data-plane probe confirms traffic
  crossed (`data_plane_probe.dart`).
- The connected relay shown to the user is always the one actually dialled;
  country is never inferred from the picker.

## Consequences

- Users on censored networks get a fast, honest path: the app remembers this
  network's working relays, probes in parallel, and labels every public relay
  clearly.
- The privacy contract is visible: `NOT PRIVATE` appears wherever a public
  relay appears, never in small print.
- No owned relays exist initially; supply is BYOS + community + VPN Gate
  bootstrap by design (roadmap Phase 2 adds 2–3 owned relays on Oracle Cloud
  Always Free).