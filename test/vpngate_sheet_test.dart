import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bulbvpn/core/theme/simple_theme.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_composition.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_screen.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';

const _state = HomeViewState(
  phase: AirPhase.idle,
  statusTitle: 'Not Connected',
  statusDetail: 'Tap to connect',
  networkLabel: 'Wi-Fi',
  clockLabel: '00:00',
  pingLabel: '—',
  downLabel: '—',
  upLabel: '—',
  trafficLabel: '0 B',
  protocolLabel: 'Auto',
  relayLabel: 'Automatic',
  exitIp: '',
  exitLocation: '',
  live: false,
);

void main() {
  testWidgets('home shows the VPN Gate entry and it opens the setup sheet',
      (tester) async {
    var opened = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state,
            onConnect: () {},
            onOpenRelays: () {},
            onOpenVpnGate: () => opened = true,
          ),
        ),
      ),
    );

    expect(find.text('VPN Gate'), findsOneWidget);
    await tester.tap(find.text('VPN Gate'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
  });
}
