# TITAN — UI and motion architecture

## Direction

A calm, premium tool. One face, one action, one truthful state. The light
store-screenshot palette is the base: pale sage ground, dark charcoal ink,
dark-green connected accent, teal brand accent.

The app must feel alive without noise:
- Motion explains a state change. It never decorates an idle screen.
- Every animation respects reduced motion.
- The tunnel state is the only source of truth. The UI never invents progress.

## Layers

```
presentation/
  titan_home/            connect face, status, metrics
  titan_servers/         source-aware server list
  titan_settings/        protocol, auto-connect, kill switch
motion/
  motion_tokens.dart     duration, curve, distance scales
  motion_scope.dart      reduced-motion switch
engine/
  server_aggregator      multi-source relay merge and ranking
```

## Wiring status

`server_aggregator.dart` is live: `server_catalog.dart` loads the bundled and
published lists as aggregator sources, so failures, de-duplication and ranking
have one code path.

A separate connect state machine was removed. `VpnController` already owns the
connect generations (`_rotationGeneration`) and the notifier behind
`connectionStateProvider` is the single published state. A second owner would
have duplicated that truth, and it could not be verified without a device.

## Motion tokens

| Token | Value | Use |
|---|---|---|
| `fast` | 120 ms | press feedback, icon swap |
| `base` | 220 ms | row reveal, cross-fade |
| `slow` | 420 ms | sheet enter, status change |
| `curveStandard` | `easeOutCubic` | most transitions |
| `curveEmphasized` | `easeOutBack` (small overshoot) | connect success only |
| `stagger` | 40 ms | metric rows on first paint |

Reduced motion: replace every transform with an opacity cross-fade, keep the
same end state, and stop the connect orb breathing.

## Component contracts

### ConnectFace
- Input: `TitanPhase` (`idle`, `preparing`, `dialing`, `verifying`,
  `connected`, `degraded`, `offline`, `error`) and optional `TitanRelay`.
- Output: one tap to connect or disconnect.
- Motion: orb breathes only while a dial runs. Status word cross-fades on a
  phase change. Metrics fade in only when they are live and measured.
- Truth rule: “Connected” requires a fresh data proof. Otherwise show
  “Verifying”.

### StatusStack
- Network label, session clock, exit IP, country.
- IP and country come from `ipwho.is` after the tunnel is up.
- Copy action on the exit IP.

### MetricsRow
- Ping, down, up. Values animate from the old to the new value.
- Show “—” instead of zero when a value is unknown.

### ServerList
- Grouped by country. Fastest first. Search.
- Each row shows the source and the trust tier.
- Show “Not private” on every community or bootstrap relay.

### TrustBadge
- Owned and BYOS are private. Community and bootstrap are not.
- The badge is text, not color alone.

## Accessibility

- Every icon button has a label.
- Text contrast is at least 4.5:1 on the light ground.
- Tap targets are at least 44×44.
- No animation runs longer than 500 ms.
- The app works with the screen reader on every state.

## Build order

1. Motion tokens and the reduced-motion scope.
2. ConnectFace and StatusStack against a fake state machine.
3. ServerList against the new aggregator.
4. Real engine wiring, then device verification.
