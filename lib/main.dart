import 'dart:async';

import 'package:bulbvpn/design/components/screenshot_mask.dart';
import 'package:bulbvpn/firebase_options.dart';
import 'package:bulbvpn/modules/core/log.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'app/app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Diagnostics run in the background. They must never delay the first frame:
  // on a loaded device the support-directory call was observed to take longer
  // than the timeout it was given, and deferring removes the dependency
  // entirely. Lines logged before the file opens are queued in memory.
  unawaited(_startDiagnostics());
  // `.env` is gitignored, so a build from a clean checkout has no such asset
  // and `load()` throws. Left uncaught it aborts `main` before `runApp` and
  // the app stays on the native launch window forever. Keys are optional:
  // an empty map falls back to the build-time values.
  try {
    await dotenv.load();
  } catch (_) {
    debugPrint('[main] no .env asset; using build-time defaults');
  }
  try {
    // The default app, not a named one: Analytics, Crashlytics, and Remote
    // Config all resolve `Firebase.app()`.
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
    await FirebaseCrashlytics.instance
        .setCrashlyticsCollectionEnabled(!kDebugMode);
  } catch (e, stack) {
    debugPrint('Firebase init skipped/failed: $e\n$stack');
  }
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  ScreenshotMask.logIfCapture();
  runApp(const ProviderScope(child: App()));
}

Future<void> _startDiagnostics() async {
  try {
    await Log().initializePersistence().timeout(
      const Duration(seconds: 4),
      onTimeout: () {},
    );
  } catch (_) {}
  try {
    await Log().logAppVersion();
  } catch (_) {}
}
