# BULBVPN — Business Model Revamp Plan

## Problem

Users install BULBVPN, hit a bad UI, cannot connect, and uninstall. RevenueCat
shows installs but not retention or conversion. The current model sells
"Premium removes ads + priority relays" on top of a free, ad-supported tunnel.
That conflicts with the brand: a VPN that shows ads cannot claim privacy, and
AdMob is unavailable in censored regions (IR) where most growth comes from.

## Target

Compete with ExpressVPN / NordVPN / Surfshark on trust and value, not on price
alone. Privacy-first, subscription-first, no ads in any tier.

## New model

### Tiers

1. Free (always)
   - Core VPN connection on community/bootstrap relays.
   - Speed test, split tunneling (Android), kill switch.
   - No ads. No account required.
   - Limits: 3 countries, capped speed, 1 device.

2. Premium (subscription)
   - All countries and relays, priority (least-crowded first).
   - Faster speeds, multi-device (5 devices), dedicated IP option.
   - No logs promise backed by the trust tier labels (owned/byos relays).
   - 7-day free trial, then monthly or annual.

3. Family (subscription)
   - Premium for up to 6 accounts.

4. Lifetime (one-time, limited launch offer)
   - Premium forever. Creates urgency and cash flow for infrastructure.

### Pricing direction

- Annual first (lowest per-month), then monthly. Already ordered in paywall.
- Match Surfshark-style "best value" annual anchor.
- Regional pricing via RevenueCat offerings per store.

### Revenue levers to add

- Trial conversion funnel: in-app prompt after first successful connection
  (moment of value), not on install.
- Referral: 1 month free for both sides.
- Gift codes (already supported via redeemUniversal).
- B2B / enterprise tier: dedicated relays, SLA, invoicing.

### Revenue levers to remove

- AdMob banner ads. Privacy brand conflict and zero reach in IR.
- Keep the ad code behind a flag for one release, then delete.

### Metrics to track (RevenueCat + Firebase)

- Install -> first connection (activation).
- First connection -> trial start.
- Trial -> paid conversion.
- 30/60/90-day retention by tier.
- Churn reason (exit survey on cancel).

### Delivery order

1. Ship the UI/connectivity fixes (in progress) so activation rises.
2. Remove ads from the free tier; flip `ads_enabled` default to false and
   remove AdMob SDK in the next release.
3. Add 7-day trial to Premium offerings in RevenueCat; update paywall copy.
4. Add family plan and lifetime SKU.
5. Add referral and trial prompt after first successful connection.
6. Add enterprise tier (manual sales first).

### Out of scope for this pass

- Payment processor changes beyond RevenueCat.
- Server-side data-pack ledger (tracked separately in vpn-issues.md).
