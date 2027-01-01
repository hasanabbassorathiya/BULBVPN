import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bulbvpn/core/theme/simple_theme.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_composition.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_screen.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';
import 'package:bulbvpn/design/components/connect_control.dart';
import 'package:bulbvpn/design/components/ip_card.dart';
import 'package:bulbvpn/design/components/server_selector.dart';
import 'package:bulbvpn/design/tokens.dart';
import 'package:bulbvpn/modules/core/trust_tier.dart';

HomeViewState _state({
  AirPhase phase = AirPhase.idle,
  String exitIp = '',
  String exitLocation = '',
  String exitIsp = '',
  String relayLabel = 'Auto · fastest',
  String flagCode = '',
  bool live = false,
  bool ipLoading = false,
  TrustTier? trustTier,
  String? busyWitness,
}) {
  return HomeViewState(
    phase: phase,
    statusTitle: phase.word,
    statusDetail: 'Ready when you are.',
    networkLabel: 'Network',
    clockLabel: '12:00',
    pingLabel: '—',
    downLabel: '—',
    upLabel: '—',
    trafficLabel: '0 B',
    protocolLabel: 'Automatic',
    relayLabel: relayLabel,
    exitIp: exitIp,
    exitLocation: exitLocation,
    exitIsp: exitIsp,
    flagCode: flagCode,
    trustTier: trustTier,
    live: live,
    ipLoading: ipLoading,
    busyWitness: busyWitness,
  );
}

void main() {
  testWidgets('HomeScreen renders the connect control', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(),
            onConnect: () {},
            onOpenRelays: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(ConnectControl.controlKey), findsOneWidget);
  });

  testWidgets('HomeScreen renders the server selector', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(relayLabel: 'Japan · Tokyo'),
            onConnect: () {},
            onOpenRelays: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(ServerSelector.selectorKey), findsOneWidget);
    expect(find.text('Japan · Tokyo'), findsOneWidget);
  });

  testWidgets('HomeScreen IP card renders loading state', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(live: true, exitIp: ''),
            onConnect: () {},
            onOpenRelays: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(IpCard.cardKey), findsOneWidget);
    expect(find.text('Checking your IP…'), findsOneWidget);
  });

  testWidgets('HomeScreen IP card renders loaded state from ipwho.is',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(
              live: true,
              exitIp: '203.0.113.9',
              exitLocation: 'Tokyo, Japan',
              exitIsp: 'Example ISP',
            ),
            onConnect: () {},
            onOpenRelays: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(IpCard.cardKey), findsOneWidget);
    expect(find.text('203.0.113.9'), findsOneWidget);
    expect(find.text('Tokyo, Japan'), findsOneWidget);
    expect(find.text('Example ISP'), findsOneWidget);
  });

  testWidgets('HomeScreen IP card renders error state when no IP',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(live: false, exitIp: ''),
            onConnect: () {},
            onOpenRelays: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(IpCard.cardKey), findsOneWidget);
    expect(find.text('IP not available yet'), findsOneWidget);
  });

  testWidgets('HomeScreen connect control tap fires onConnect',
      (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(),
            onConnect: () => tapped++,
            onOpenRelays: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byKey(ConnectControl.controlKey));
    await tester.pump(const Duration(milliseconds: 200));

    expect(tapped, 1);
  });

  testWidgets('HomeScreen blocked state shows banner and Try again',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(phase: AirPhase.failed),
            onConnect: () {},
            onOpenRelays: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('No working path on this network yet.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    // The banner and button used to sit in a Positioned under the bottom
    // cards, which covered them. They now stack above the server selector.
    final banner = tester.getRect(find.text('No working path on this network yet.'));
    final selector = tester.getRect(find.byType(ServerSelector));
    expect(
      banner.bottom,
      lessThanOrEqualTo(selector.top),
      reason: 'the failed-state banner is covered by the server card',
    );
    final tryAgain = tester.getRect(find.text('Try again'));
    expect(tryAgain.bottom, lessThanOrEqualTo(selector.top));
  });

  testWidgets('HomeScreen IP card keeps full width with a short exit line',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(
              phase: AirPhase.connected,
              live: true,
              exitIp: '79.182.55.37',
              exitLocation: 'NL',
            ),
            onConnect: () {},
            onOpenRelays: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    final card = tester.getSize(find.byKey(IpCard.cardKey));
    expect(
      card.width,
      closeTo(800 - 2 * BulbSpacing.md, 1),
      reason: 'a short exit line shrank the IP card',
    );
  });

  testWidgets('HomeScreen connect control reflects connected phase',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(phase: AirPhase.connected, live: true, exitIp: '1.2.3.4'),
            onConnect: () {},
            onOpenRelays: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(ConnectControl.controlKey), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('HomeScreen shows a checking state while the first IP loads',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(live: false, exitIp: '', ipLoading: true),
            onConnect: () {},
            onOpenRelays: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Checking your IP…'), findsOneWidget);
    expect(find.text('IP not available yet'), findsNothing);
  });

  testWidgets('HomeScreen shows the live dial witness while connecting',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(
              phase: AirPhase.connecting,
              busyWitness: 'SoftEther · path 1 of 1 · Japan',
            ),
            onConnect: () {},
            onOpenRelays: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const ValueKey('busy-witness')), findsOneWidget);
    expect(find.text('SoftEther · path 1 of 1 · Japan'), findsOneWidget);
  });

  testWidgets('HomeScreen marks community relays NOT PRIVATE',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(trustTier: TrustTier.community),
            onConnect: () {},
            onOpenRelays: () {},
            onOpenVpnGate: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // One on the relay card, one on the VPN Gate row.
    expect(find.text('NOT PRIVATE'), findsWidgets);
  });

  testWidgets('HomeScreen keeps a private relay unmarked', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: SimpleTheme.light,
          home: HomeScreen(
            state: _state(trustTier: TrustTier.byos, relayLabel: 'Germany · 1.2.3.4'),
            onConnect: () {},
            onOpenRelays: () {},
            onOpenVpnGate: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Germany · 1.2.3.4'), findsOneWidget);
    // Only the VPN Gate row carries the badge when the chosen relay is private.
    expect(find.text('NOT PRIVATE'), findsOneWidget);
  });

  testWidgets('HomeScreen renders all states with reduced motion',
      (tester) async {
    for (final phase in [
      AirPhase.connecting,
      AirPhase.connected,
      AirPhase.failed,
    ]) {
      await tester.pumpWidget(
        ProviderScope(
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              theme: SimpleTheme.light,
              home: HomeScreen(
                state: _state(
                  phase: phase,
                  live: phase == AirPhase.connected,
                  exitIp: phase == AirPhase.connected ? '203.0.113.9' : '',
                  busyWitness: 'REALITY · path 2 of 3 · Germany',
                ),
                onConnect: () {},
                onOpenRelays: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(ConnectControl.controlKey), findsOneWidget);
      expect(find.text(phase.word), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
