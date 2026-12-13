# ADR 0002: Remove OpenVPN (AGPL-3.0 licensing conflict)

- **Status:** Accepted
- **Date:** 2026-11-21
- **Source:** `plan/vpn-plan.md` §2.2, `pubspec.yaml`

## Context

The VPN core previously depended on `openvpn_dart` (git ref `0.1.3`, wrapping
ics-openvpn) for the OpenVPN protocol. OpenVPN is AGPL-3.0 licensed.

BULBVPN is distributed as a closed-source app through the App Store and Google
Play. AGPL-3.0 requires source distribution to any network user of the
software, which conflicts with closed-source App Store distribution. The
project's license inventory (in `plan/vpn-plan.md` §2.2) lists this explicitly
as a blocker.

## Decision

Remove OpenVPN support entirely:

- Delete the `openvpn_dart` dependency from `pubspec.yaml` (done — the comment
  in the manifest marks the removal).
- Replace the OpenVPN dial path with the per-protocol engines described in
  ADR 0001 (REALITY/VLESS first, SoftEther as the legacy fallback on Apple).
- Remove any remaining OpenVPN references in code, README, and the runbook
  (`README.md` still mentions an OpenVPN-first connect and
  `scripts/patch_openvpn_adapter.sh`).

## Consequences

- AGPL-3.0 source-distribution obligations are eliminated; the app can ship
  closed-source on both stores.
- OpenVPN configs from VPN Gate can no longer be dialled directly. VPN Gate
  remains a bootstrap relay source, but relays are dialled with the supported
  engines only.
- The connection controller's fallback chain shortens: what used to spend the
  whole connect budget on OpenVPN timeouts now fails over to working engines
  sooner (see `test/docs_vpn_issues_contract_test.dart` for the old
  behaviour).