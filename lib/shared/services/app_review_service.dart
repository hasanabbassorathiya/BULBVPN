import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Native store review prompts (Google Play in-app review on Android,
/// StoreKit requestReview on iOS).
///
/// The stores rate-limit how often a prompt can appear, so this service only
/// asks after a user has had a few good sessions and never more than once per
/// install. A prompt that the store declines (throttled, ineligible, or the
/// user already rated) is silently ignored — there is no fallback UI.
class AppReviewService {
  AppReviewService._();
  static final AppReviewService _instance = AppReviewService._();
  factory AppReviewService() => _instance;

  final InAppReview _review = InAppReview.instance;

  static const _sessionsKey = 'review_session_count';
  static const _askedKey = 'review_asked_v1';

  /// Sessions a user must complete before a prompt is worth spending. Three
  /// connected sessions is enough signal that the app delivered value.
  static const _minSessions = 3;

  /// Records one completed VPN session and asks for a review once the
  /// threshold is crossed. Safe to call on every successful connect.
  Future<void> noteSession() async {
    if (kDebugMode) return; // never prompt in debug builds
    try {
      final prefs = await SharedPreferences.getInstance();
      final asked = prefs.getBool(_askedKey) ?? false;
      if (asked) return;
      final sessions = (prefs.getInt(_sessionsKey) ?? 0) + 1;
      await prefs.setInt(_sessionsKey, sessions);
      if (sessions < _minSessions) return;
      await prefs.setBool(_askedKey, true);
      if (await _review.isAvailable()) {
        await _review.requestReview();
      }
    } catch (error) {
      debugPrint('[Review] prompt skipped: $error');
    }
  }

  /// A manual "Rate BULBVPN" action from Settings. Always opens the store
  /// listing directly; the throttled native prompt is a bonus, not a gate.
  Future<void> requestNow() async {
    try {
      if (await _review.isAvailable()) {
        await _review.requestReview();
      } else {
        await _review.openStoreListing(appStoreId: _appStoreId);
      }
    } catch (error) {
      debugPrint('[Review] manual request failed: $error');
    }
  }

  static const _appStoreId = '6822892688';
}
