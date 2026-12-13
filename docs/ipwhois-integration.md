# ipwho.is Integration

Living record of the ipwho.is IP information integration.

Last updated: 2026-12-13

## 1. Service

- File: `lib/services/ip_who_is.dart`
- Class: `IpWhoIsService` (injectable `http.Client`, configurable timeout)
- Model: `IpWhoIsInfo` (ip, city, region, country, countryCode, isp, asn,
  latitude, longitude, timezone, success)
- Fetches `https://ipwho.is/` (current IP) or `https://ipwho.is/<ip>` (specific IP)
- Handles timeouts, non-200 status, and network errors gracefully (returns
  `success: false`).

## 2. Unit tests

- File: `test/ip_who_is_test.dart`
- 10 tests: parse success, parse failure (success false), parse failure (empty ip),
  missing optional fields, asn as number, fetch current IP, fetch specific IP,
  non-200 status, timeout, network error.
- Uses `MockClient` from `package:http/testing.dart` for injectable HTTP.

## 3. Wiring

- `lib/shared/providers/ip_info_provider.dart` now delegates the HTTP fetch to
  `IpWhoIsService` instead of calling `http.get` directly. The existing
  `ipWhoProvider` state management and main screen UI remain unchanged.
- `lib/shared/providers/ip_who_is_provider.dart` adds a Riverpod
  `ipWhoIsServiceProvider` and an `ipWhoIsInfoProvider` for direct access.

## 4. Verification

- `flutter analyze`: 0 errors.
- `flutter test`: 268 tests pass (including 10 new ipwho.is tests).
- `flutter build apk --debug --target-platform android-arm64`: success.

## 5. Remaining blocker

Physical device (RZ8T103NXNT) is not connected. The emulator (emulator-5554)
is available but VPN TUN behavior differs from a real device. The user must
reconnect the phone to verify end-to-end connect with an IP change via ipwho.is.

Commands needed:
```
export PATH="/opt/homebrew/bin:$PATH"
export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools
adb devices
adb -s RZ8T103NXNT install -r build/app/outputs/flutter-apk/app-debug.apk
```