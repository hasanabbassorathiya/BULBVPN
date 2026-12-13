# VPN Solutions for Iranian Networks (Irancell/MCI)

Research compiled from internet sources on 2026-12-13.

## 1. Problem

The VPN tunnel connects (REALITY handshake succeeds) but no data flows through it.
This is the #1 failure mode in Iran: "no answer through the tunnel" (10,596 cases
reported). The connection looks established but HTTP requests time out.

## 2. Root causes identified

1. **Deep Packet Inspection (DPI)**: Iranian carriers (Irancell, MCI) inspect
   traffic and block data flow after the initial handshake.
2. **MTU black hole**: Large packets are dropped, causing stalls. MTU must be 1280.
3. **SNI blocking**: The server name (SNI) in the TLS ClientHello is visible and
   blocked. ECH (Encrypted Client Hello) hides it.
4. **Fingerprint mismatch**: `fingerprint=chrome` causes no traffic on some devices;
   changing to `firefox` fixes it (AmneziaVPN #2704).
5. **Address == serverName**: When both are the same domain, ClientHello is sent
   without SNI. Using a literal IP for address fixes this (AmneziaVPN #3466).
6. **UDP blocking**: Hysteria2 (QUIC) often throttled on Irancell mobile data.

## 3. Solutions to try (in priority order)

### A. MTU 1280
Set TUN MTU to 1280. Clamp server MTU to 1280. This fixes PMTUD black holes.

### B. Fingerprint change
Change fingerprint from `chrome` to `firefox` or `safari`. This fixes no-traffic
issues on some Android devices.

### C. ECH (Encrypted Client Hello)
Hide the SNI so the carrier only sees `cloudflare-ech.com`. Requires Xray v1.8+
and a CDN server with ECH support.

### D. XHTTP transport
Use XHTTP instead of TCP. XHTTP hides traffic inside ordinary web requests,
which is harder to detect than TCP-based REALITY.

### E. Literal IP for address
Use a literal IP for the `address` field (not domain) while keeping the domain
in `serverName`. This ensures SNI is sent correctly.

### F. Hysteria2 (QUIC)
Try Hysteria2 as fallback. QUIC performs its own PMTU probing, immune to ICMP
black holes. But UDP is often throttled on Irancell.

### G. Intermediate server inside Iran
Route traffic through a server inside Iran first, then abroad. Harder to set up
but more reliable.

## 4. Recommended protocol priority for Irancell

| Priority | Protocol | Transport | Notes |
|---|---|---|---|
| 1 | VLESS + REALITY | TCP | Best masking, but data may be blocked |
| 2 | VLESS + XHTTP + TLS | TCP | Hides traffic in web requests |
| 3 | Trojan + TLS | TCP | Full TLS 1.3, strict DPI fallback |
| 4 | Hysteria2 | QUIC/UDP | Often throttled on Irancell |
| 5 | SoftEther VPN Gate | TCP | Community servers, often blocked |

## 5. Sources

- PremierVPN KB: VLESS on Iranian mobile data (IR-MCI, Irancell): CDN with ECH
- Windscribe: Iran Connection Issues Using Mobile App
- NexTunnel: Why Your VPN Disconnects on Iranian Mobile Networks
- FreeGuard VPN: Iran VPN Rescue Hub
- KRAKOBIT: Which VPN protocol works in Iran, China, Russia (128k attempts)
- AmneziaVPN GitHub #2704: Connected but no traffic with fingerprint=chrome
- AmneziaVPN GitHub #3466: ClientHello without SNI when address == serverName
- BessyConnect: VPN for Iran: Why It Says Connected but Nothing Loads