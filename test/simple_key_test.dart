import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bulbvpn/core/theme/simple_theme.dart';
import 'package:bulbvpn/shared/simple/simple_key.dart';

/// The one key every face shares. These tests pin the parts a user feels:
/// it prints its label, a tap reaches the caller once, and a disabled key is
/// inert.
void main() {
  testWidgets('a key prints its label and answers one tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: SimpleTheme.light,
        home: Scaffold(body: SimpleKey(label: 'Continue', onTap: () => taps++)),
      ),
    );

    expect(find.text('Continue'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(taps, 1);
  });

  testWidgets('a key with no callback cannot be pressed', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SimpleTheme.light,
        home: const Scaffold(body: SimpleKey(label: 'Later')),
      ),
    );

    await tester.tap(find.text('Later'));
    await tester.pump(const Duration(milliseconds: 200));

    // Nothing threw and no callback existed: the key stayed a label.
    expect(find.text('Later'), findsOneWidget);
  });

  testWidgets('a busy key shows progress beside its label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SimpleTheme.light,
        home: Scaffold(body: SimpleKey(label: 'Working', busy: true)),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Working'), findsOneWidget);
  });
}
