import 'package:flutter/foundation.dart';

/// Screenshot-safe redaction for anything that could identify a real device.
///
/// Store screenshots and site images must never ship a user's real IP, exit
/// address, or location. Set `-DSREENSHOT_MODE=true` (note: the define is
/// `SCREENSHOT_MODE`) when building a capture and every address-like string
/// passing through [maskIp] / [maskLocation] is replaced with a fixed
/// placeholder. The live app is never affected: the flag defaults to false and
/// is only ever set on a dedicated screenshot build.
class ScreenshotMask {
  const ScreenshotMask._();

  /// Compile-time switch. False in every normal build.
  static const bool enabled = bool.fromEnvironment('SCREENSHOT_MODE');

  /// Fixed placeholder shown instead of a real address in capture builds.
  static const String placeholderIp = '203.0.113.42';
  static const String placeholderLocation = 'Amsterdam, NL';

  /// Returns [ip] unchanged in normal builds; a fixed placeholder in capture
  /// builds. IPv4 and IPv6 both collapse to the same placeholder.
  static String maskIp(String ip) {
    if (!enabled || ip.isEmpty) return ip;
    return placeholderIp;
  }

  /// Returns [location] unchanged in normal builds; a fixed placeholder in
  /// capture builds.
  static String maskLocation(String location) {
    if (!enabled || location.isEmpty) return location;
    return placeholderLocation;
  }

  /// True when the current build redacts addresses (capture build).
  static bool get isCaptureBuild => enabled;

  /// Logs once at startup so a capture build is never mistaken for a live one.
  static void logIfCapture() {
    if (enabled) {
      debugPrint('[ScreenshotMask] CAPTURE BUILD — addresses redacted');
    }
  }
}
