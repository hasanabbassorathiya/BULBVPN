import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which transport the user prefers to dial. `automatic` leaves the choice to
/// the engine and the relay pool; the other two pin a single engine.
enum PreferredProtocol { automatic, reality, softether }

extension PreferredProtocolX on PreferredProtocol {
  String get label => switch (this) {
    PreferredProtocol.automatic => 'Automatic',
    PreferredProtocol.reality => 'REALITY',
    PreferredProtocol.softether => 'SoftEther',
  };

  String get storageValue => name;
}

PreferredProtocol preferredProtocolFromStorage(String? raw) {
  if (raw == null || raw.isEmpty) return PreferredProtocol.automatic;
  for (final value in PreferredProtocol.values) {
    if (value.storageValue == raw) return value;
  }
  return PreferredProtocol.automatic;
}

class ProtocolPreferenceStore {
  static const _key = 'preferred_protocol';

  static PreferredProtocol? _cached;

  static PreferredProtocol? get cached => _cached;

  static Future<PreferredProtocol> load() async {
    final memo = _cached;
    if (memo != null) return memo;
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = preferredProtocolFromStorage(prefs.getString(_key));
      _cached = value;
      return value;
    } catch (_) {
      return PreferredProtocol.automatic;
    }
  }

  static Future<void> save(PreferredProtocol value) async {
    _cached = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, value.storageValue);
    } catch (_) {}
  }

  @visibleForTesting
  static void resetCache() => _cached = null;
}

class ProtocolPreferenceNotifier extends StateNotifier<PreferredProtocol> {
  ProtocolPreferenceNotifier()
    : super(ProtocolPreferenceStore.cached ?? PreferredProtocol.automatic) {
    _hydrate();
  }

  Future<void> _hydrate() async {
    final loaded = await ProtocolPreferenceStore.load();
    if (!mounted || loaded == state) return;
    state = loaded;
  }

  Future<void> setPreference(PreferredProtocol value) async {
    if (value == state) return;
    state = value;
    await ProtocolPreferenceStore.save(value);
  }
}

final protocolPreferenceProvider =
    StateNotifierProvider<ProtocolPreferenceNotifier, PreferredProtocol>(
  (ref) => ProtocolPreferenceNotifier(),
);
