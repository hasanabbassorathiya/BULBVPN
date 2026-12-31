# Design System: BULBVPN — "Clear Air"

Source of truth for every screen, color, type style, and motion decision.
When code and this document disagree, this document wins or it gets amended
first.

Clear Air is light-first: warm atmospheric mist into paper, deep green-black
ink, one horizon teal, matte paper surfaces, and 1px hairlines. Night Air is
the dark variant. No glow, no neon, no centered orb, no shield, no purple.

---

## 1. What it is

**Operate mode.** The visitor completes a task: connect, check a reading, pick a
relay, change a setting. Scanability, consistency, and the real usage scene
outrank expression. Brand lives in precise details.

**Thesis:** a daylight instrument. The screen is a window; network haze is the
filtered path, and connecting clears it. One obvious control, measured figures
only. No glow orb, no map, no punch slot, no foil scratch, no tear strip.

Five rules:

- **One primary action per screen.** The aperture is the only emphasized
  control; every other action is subordinate text or a tinted icon.
- **Honest instruments.** Numbers are measured or shown as `—`. Never a
  plausible-looking sample, never "connecting…" for a state that is not
  connecting.
- **The trust contract is visible.** Public relays say `NOT PRIVATE` wherever
  they appear — never in small print.
- **Quiet by default.** Hairlines instead of cards, one accent instead of a
  gradient, motion only where it explains a state change.
- **No feature cut.** Connect, server picker, settings, speed test, paywall,
  i18n/RTL, splash, onboarding, legal — all kept, only the visual layer changed.

---

## 2. Color

`SimpleColors` is a `ThemeExtension` read as `context.simple`. Light mode is
Clear Air; dark mode is Night Air.

Clear Air:
- background `#E9F0EC`
- backgroundTop `#F7F4EC`
- surface `#F7F4EC`
- surfaceVariant `#DCE8E2`
- ink `#0E1B1D`
- inkSoft `#2F4A4D`
- inkFaint `#6B7F7C`
- hairline `#BFD0C8`
- accent / connected `#0E7C86`
- accentInk / connectedInk `#F7F4EC`
- error `#B42318`
- errorInk `#F7F4EC`

Night Air:
- background `#0B1416`
- backgroundTop `#101D20`
- surface `#122024`
- surfaceVariant `#1A2F33`
- ink `#E9F0EC`
- inkSoft `#B7C8C4`
- inkFaint `#7A8F8B`
- hairline `#2A3F42`
- accent / connected `#4FB3BF`
- accentInk / connectedInk `#0B1416`
- error `#FF6B6B`
- errorInk `#320A0A`

Rules:

- Text is ink, inkSoft, inkFaint, or a semantic ink — never a saturated
  accent body color.
- The horizon teal is the one accent that means action and bytes crossing;
  nothing else uses it decoratively.
- No pure black, no purple, no multi-stop decorative gradients. Shadows are
  hairlines, not elevation.

---

## 3. Type

Two families, both variable fonts registered in `pubspec.yaml`:

- **Schibsted Grotesk** (`AppTextStyles.sans`) — speaks. Vazirmatn remains a
  fallback for Persian and RTL.
- **Geist Mono** (`AppTextStyles.mono`) — every figure, label, log line, and
  unit. A reading gets fixed cells (tabular figures prevent layout shift).

Sizes are logical pixels. `flutter_screenutil`'s `.sp` is banned in this
codebase. Colors are always explicit at call sites (`context.simple.ink` etc.).

---

## 4. Layout

Every screen is a `Scaffold` with `backgroundColor: s.background`.

- `cardRadius = 20` for Clear Air surfaces.
- Bottom nav: `DefyxNavBar`, height 64, surface print with a hairline top rule.
  Four destinations: Connect, Servers, Speed, Settings — icon + label,
  active state underlined in `s.connected`. A gear action button sits apart
  from the rail.
- Every screen pads itself by the bottom nav extent so nothing lands under a
  torn tab.
- Rows, cards, inputs, and trust marks keep the existing component names and
  semantics; only their surfaces and colors follow Clear Air.

---

## 5. Components

Surfaces are matte paper with 1px hairlines. The connect control is a 96px
aperture on the horizon, not a centered glowing orb. No glass, no glow, no
ring motif. State changes use spring and opacity only; reduced motion
cross-fades.

---

## 6. State and copy

`AirPhase` has eight states, exactly one on screen:

| Phase | Word | Meaning |
|---|---|---|
| idle | Standby | Path closed; prepared relay shown from memory |
| preparing | Preparing | Waking the engine |
| connecting | Connecting | Opening tunnel |
| verifying | Verifying | Checking the first byte |
| connected | Connected | Traffic confirmed · relay |
| closing | Closing | Closing the tunnel |
| failed | Blocked | No working path on this network |
| offline | No internet | This network is offline |

`RelayVerdict` is one vocabulary printed by both the connect surface and the
relay sheet:

| Verdict | Word | Meaning |
|---|---|---|
| carried | CARRIED | Bytes crossed this relay on this device |
| probed | PROBED | Someone else's probe moved bytes |
| unproven | NOT PROVEN | Something answered, nothing carried |
| blocked | BLOCKED | A measurement came back refused or empty |
| untried | — | No measurement yet |

---

## 7. Motion

| Element | Duration | Curve |
|---|---|---|
| Key press / release | 90 ms / 150 ms | easeOut / easeOutBack |
| Page progress bar | 220 ms | easeOut |
| Panel crossfade | 150–300 ms | easeOut |

Reduced motion (`MediaQuery.disableAnimationsOf`) parks animations at their
final reading. State changes still happen; they stop being decorative.

---

## 8. Accessibility and privacy

- Contrast: Clear Air and Night Air meet WCAG AA for text and accents.
- Text scale: verified at 1.3×; rows grow rather than clip; notes wrap.
- Semantics: the key button exposes its label; the trust badge exposes the full
  disclosure; the destination row names relay and protocol.
- Selection is never the fill alone. A selected row also carries
  `Semantics(selected:)`.
- RTL: Vazirmatn sets Persian and Latin from one family; layouts mirror.
- Screen security: screenshots blocked while the tunnel is live in release
  builds (`ScreenSecurity`); debug builds stay capturable for QA.
- Public relays are opt-in, labeled `NOT PRIVATE`, and never described as
  secure or private anywhere in the interface or the store listing.

---

## 9. Don't

- Don't add cards, drop shadows to rows, a second accent, or glass/bloom on
  controls.
- Don't put a spinner where a state word belongs.
- Don't show a public relay without its badge, even on marketing surfaces.
- Don't invent numbers, "typical" speeds, or unverified claims.
- Don't revive the old dark "Filament" world or the Simple dark-only palette
  as a compromise. Clear Air is the pinned visual world.
