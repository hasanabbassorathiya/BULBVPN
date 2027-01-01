import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bulbvpn/core/theme/simple_theme.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/vpngate_sheet.dart';

void main() {
  testWidgets('sheet shows host, L2TP credentials shape and honesty note',
      (tester) async {
    // The sheet body is a lazily-built ListView inside a DraggableScrollable
    // Sheet sized 0.92 of the viewport. On the default 800x600 test surface
    // the last credential rows sit at the build-window edge, and tiny metric
    // differences (CI vs local) decide whether they exist in the tree — the
    // SECRET assertion failed on CI for exactly that reason. An explicit
    // tall viewport makes every row buildable, independent of the surface.
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: SimpleTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showVpnGateSheet(context, onConnectInApp: () {}),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('VPN Gate — Japan'), findsOneWidget);
    expect(find.text('public-vpn-71.opengw.net'), findsWidgets);
    expect(find.text('COMMUNITY — not private. Volunteer-run relay; '
        'traffic exits through a stranger. Do not enter '
        'passwords or banking details through this exit.'),
        findsOneWidget);
    expect(find.text('L2TP/IPSEC — iOS · macOS · WINDOWS'), findsOneWidget);
    expect(find.text('Server'.toUpperCase()), findsOneWidget);
    expect(find.text('Account'.toUpperCase()), findsOneWidget);
    expect(find.text('Password'.toUpperCase()), findsOneWidget);
    expect(find.text('Secret'.toUpperCase()), findsOneWidget);
    expect(find.text('vpn'), findsNWidgets(3));
    expect(find.textContaining('L2TP'), findsWidgets);
  });
}
