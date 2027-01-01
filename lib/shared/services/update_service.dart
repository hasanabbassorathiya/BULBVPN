import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Result of comparing the installed build against the published version.
enum UpdateState { upToDate, updateAvailable, unknown }

class UpdateCheck {
  final UpdateState state;
  final String installed;
  final String latest;

  const UpdateCheck(this.state, {this.installed = '', this.latest = ''});
}

/// Checks whether a newer BULBVPN build is published and, if so, points the
/// user at the store they installed from.
///
/// There is no sanctioned programmatic install path on either store: Android
/// updates arrive through Play's own background sync (or a Play In-App Update
/// deep link) and iOS only ever allows redirecting to the App Store. So this
/// service only *detects* and *routes* — it never downloads or installs.
///
/// The latest version is read from a small public JSON endpoint
/// (`{"version": "x.y.z", "build": n, "url": "…"}`) served alongside the app's
/// static site. When the endpoint is unreachable the check stays silent and
/// reports [UpdateState.unknown] rather than nagging the user.
class UpdateService {
  UpdateService._();
  static final UpdateService _instance = UpdateService._();
  factory UpdateService() => _instance;

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
    ),
  );

  /// Public manifest URL. Overridable for staged rollouts / private channels.
  /// Default points at the Firebase Hosting site that is actually deployed
  /// (`site/` + firebase.json, project bulbvpn-e9b4c); the old
  /// bulbvpn.com/api/… domain does not resolve (NXDOMAIN, measured
  /// 2027-01-02), so the check could never succeed with it.
  static const _manifestUrl = String.fromEnvironment(
    'UPDATE_MANIFEST_URL',
    defaultValue:
        'https://bulbvpn-e9b4c.web.app/api/app-version.json',
  );

  /// Compares the installed build to the published manifest.
  Future<UpdateCheck> check() async {
    final installed = await _installedVersion();
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        _manifestUrl,
        options: Options(responseType: ResponseType.json),
      );
      final data = response.data;
      final latest = (data?['version'] ?? '').toString();
      final latestBuild = int.tryParse((data?['build'] ?? '').toString());
      if (latest.isEmpty) return UpdateCheck(UpdateState.unknown, installed: installed);

      final installedBuild = int.tryParse(installed.split('+').last);
      final newer = latestBuild != null && installedBuild != null
          ? latestBuild > installedBuild
          : _isNewerSemver(latest, installed);
      return UpdateCheck(
        newer ? UpdateState.updateAvailable : UpdateState.upToDate,
        installed: installed,
        latest: latest,
      );
    } catch (error) {
      debugPrint('[Update] manifest unreachable: $error');
      return UpdateCheck(UpdateState.unknown, installed: installed);
    }
  }

  /// Opens the store listing for this platform.
  Future<void> openStore() async {
    final url = Platform.isIOS
        ? 'https://apps.apple.com/app/id6822892688'
        : 'https://play.google.com/store/apps/details?id=app.bulbvpn.com';
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Future<String> _installedVersion() async {
    final info = await PackageInfo.fromPlatform();
    return '${info.version}+${info.buildNumber}';
  }

  /// Loose semver compare: splits on `.` and compares numerically where both
  /// sides are integers, falling back to string compare otherwise.
  static bool _isNewerSemver(String latest, String installed) {
    final a = latest.split('.').map((e) => int.tryParse(e)).toList();
    final b = installed.split('+').first.split('.').map((e) => int.tryParse(e)).toList();
    for (var i = 0; i < a.length && i < b.length; i++) {
      final x = a[i], y = b[i];
      if (x == null || y == null) return latest.compareTo(installed) > 0;
      if (x != y) return x > y;
    }
    return latest.compareTo(installed) > 0;
  }
}
