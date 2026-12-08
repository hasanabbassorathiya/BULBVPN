# Design System: BULB VPN — Surfshark Identity

## 1. Visual Theme & Atmosphere

A **cockpit-calm** interface: deep-navy ground, one confident blue-green accent, and a single
circular connect orb that owns the home face. Density is balanced (4–7) — a daily app that
shows real measurements without clutter. Variance is restrained (3–5): the orb is centered,
everything else stacks in a clean single column. Motion is fluid but purposeful (5–6): spring
physics on the orb, staggered reveals on lists, nothing that moves unless bytes moved.

The atmosphere is **clinical yet warm** — like a well-lit network operations room at night.
Dark everywhere (the tunnel runs in the background and only surfaces when it has something to
say). No day/night split.

## 2. Color Palette & Roles

One palette, dark only. Absolute navy neutrals, a single blue-green accent, one semantic green
for "bytes are crossing," one semantic red for failure. No purple, no neon, no pure black.

- **Abyss Navy** (#021528) — primary background canvas. OLED-safe deep navy.
- **Deep Surface** (#0A2A43) — card and container fill, one step above canvas.
- **Raised Surface** (#103153) — secondary surface for grouping, inputs, stat cells.
- **White Ink** (#FFFFFF) — primary text, high contrast on navy.
- **Soft Steel** (#B8C9D9) — secondary text, descriptions, metadata.
- **Faint Slate** (#5E7A94) — tertiary print, labels, small text present but not urgent.
- **Whisper Border** (rgba(255,255,255,0.12)) — 1px structural lines, card borders, dividers.
- **Surfshark Blue-Green** (#1EBFBF) — the single brand accent: focus rings, selection,
  secondary actions, links, progress. Saturation held below the neon line.
- **Accent Ink** (#032B2B) — dark teal-black text printed on the blue-green accent.
- **Connected Green** (#22C55E) — the one accent that means "bytes are crossing": live status,
  connect orb idle state, verdict words.
- **Connected Ink** (#052E16) — text printed on connected green.
- **Failure Red** (#EF4444) — failed states, disconnect orb, error text.
- **Failure Ink** (#FEE2E2) — text printed on failure red.

Banned: pure black (#000000), purple/violet glows, neon gradients, oversaturated accents,
warm/cool gray fluctuation (the neutrals are always navy-leaning).

## 3. Typography Rules

- **Display:** Inter — track-tight, weight-driven hierarchy (w700–w800). The status word and
  orb label carry the page; size is controlled, not screaming.
- **Body:** Inter — relaxed leading (1.4), neutral Soft Steel for secondary print.
- **Mono:** JetBrains Mono — every measured number (latency, rates, traffic, exit IP, timers).
  High-density readings are always monospaced so digits align.
- **Labels:** Inter w600–w700, uppercase, 10–11px, Faint Slate — section and stat labels.
- Banned: generic serif fonts in this software UI. No gradient text on headers.

## 4. Component Stylings

- **Connect Orb:** the signature component. A 168px circular button. Idle: green gradient
  (#34D399 → #16A34A) with a power glyph and a soft glow halo. Dialing: teal gradient
  (#2DD4BF → #14B8A6) with a white progress ring. Connected: red gradient (#F87171 → #DC2626)
  with a stop glyph. A 2px whisper track ring surrounds it. Tactile scale-down on press.
- **Buttons:** pill-shaped (radius 24), flat, no outer glow. Accent fill for primary, ghost for
  secondary. Tactile -1px translate on active.
- **Cards:** 16px radius, Deep Surface fill, whisper border. Used only when elevation serves
  hierarchy. Stat cells and relay rows are cards; the home face itself is not boxed.
- **Relay Chip:** a 24px-radius pill showing the exit location with a flag glyph and a chevron;
  tappable to open the server sheet.
- **Inputs:** 14px radius, Raised Surface fill, label above, accent focus ring (1.4px). No
  floating labels.
- **Loaders:** skeletal shimmer matching layout dimensions where a list is populating; the orb's
  progress ring is the one sanctioned circular indicator (it reports real dial work).
- **Empty States:** composed lines that say what is missing and how to populate it — never a
  bare "No data."

## 5. Layout Principles

- Single-column home face, max-width contained (720px), generous horizontal padding (24px).
- The orb is the only centered hero element; supporting rows stack below it in order of
  importance: status → orb → action label → relay chip → live stats → exit IP → relay list.
- No overlapping elements. Every element occupies its own spatial zone.
- Vertical gaps reduce proportionally on short viewports (the `tight` flag compresses spacing).
- Full-height layouts use the safe area; never a fixed viewport height that jumps on mobile.

## 6. Motion & Interaction

- Spring physics default (stiffness 100, damping 20) on the orb and chips — weighty, premium.
- Staggered cascade reveals on relay lists; never mount a list instantly.
- Perpetual micro-loop: the orb's glow halo pulses gently while idle and connectable.
- Animate exclusively via transform and opacity. Never animate width/height/top/left.
- Haptic feedback on connection edges (selection click on analyzing, medium impact on connected).

## 7. Anti-Patterns (Banned)

- No emojis as UI ornament (the flag glyph on the relay chip is a functional regional indicator,
  not decoration).
- No Inter-for-premium trap: Inter is acceptable here because this is a utility dashboard, but
  numbers must be monospaced.
- No pure black (#000000) — the canvas is Abyss Navy.
- No neon/outer glow shadows beyond the orb's single soft halo.
- No oversaturated or purple accents.
- No gradient text on large headers.
- No 3-column equal card rows on the home face.
- No AI copywriting clichés ("Elevate", "Seamless", "Unleash", "Next-Gen").
- No filler UI text ("Scroll to explore", bouncing chevrons).
- No fake round numbers — every reading is measured or shown as an em-dash.
- No invented progress percentages — the orb ring reports real dial stages only.