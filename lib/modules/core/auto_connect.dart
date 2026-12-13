import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether the app should connect on launch without a tap. Off by default:
/// a phone that opens the app to read a log or change a setting should not
/// start a tunnel on its own.
class AutoConnectStore {
  static const _key = 'auto_connect';

  static bool? _cached;

  static bool? get cached => _cached;

  static Future<bool> load() async {
    final memo = _cached;
    if (memo != null) return memo;
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getBool(_key) ?? false;
      _cached = value;
      return value;
    } catch (_) {
      return false;
    }
  }

  static Future<void> save(bool enabled) async {
    _cached = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, enabled);
    } catch (_) {}
  }

  @visibleForTesting
  static void resetCache() => _cached = null;
}

class AutoConnectNotifier extends StateNotifier<bool> {
  AutoConnectNotifier() : super(AutoConnectStore.cached ?? false) {
    _hydrate();
  }

  Future<void> _hydrate() async {
    final loaded = await AutoConnectStore.load();
    if (!mounted || loaded == state) return;
    state = loaded;
  }

  Future<void> setEnabled(bool enabled) async {
    if (enabled == state) return;
    state = enabled;
    await AutoConnectStore.save(enabled);
  }
}

final autoConnectProvider = StateNotifierProvider<AutoConnectNotifier, bool>(
  (ref) => AutoConnectNotifier(),
);
