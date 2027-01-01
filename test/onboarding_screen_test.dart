import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bulbvpn/core/theme/simple_theme.dart';
import 'package:bulbvpn/modules/onboarding/onboarding_screen.dart';

/// The tour is the first thing a new user reads. These tests pump it with the
/// real theme and check the three promises from the design notes: the first
/// frame teaches the object they will press, the keys move the tour forward,
/// and there is always a way out.
///
/// The tour's seal breathes forever, so the pump steps are explicit: a
/// `pumpAndSettle` would wait for an animation that never ends.
void main() {
  Future<void> pumpTour(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: const OnboardingScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('the first frame leads with the connect promise', (tester) async {
    await pumpTour(tester);

    expect(find.text('A faster first tap.'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
  });

  /// The page change is a scroll, so it needs a frame to start and frames to
  /// land. A fixed pump keeps the seal's endless breath out of the wait.
  Future<void> tapContinue(WidgetTester tester) async {
    await tester.tap(find.text('Continue').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets('Continue moves the tour to the next frame', (tester) async {
    await pumpTour(tester);

    await tapContinue(tester);

    expect(find.text('One relay never fits every network.'), findsOneWidget);
  });

  testWidgets('the last frame names the permission and offers a way past it',
      (tester) async {
    await pumpTour(tester);
    await tapContinue(tester);
    await tapContinue(tester);

    expect(find.text('One permission. That is all.'), findsOneWidget);
    expect(find.text('Turn on VPN'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
  });
}
