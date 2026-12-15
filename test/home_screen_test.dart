import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bulbvpn/core/theme/simple_theme.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_composition.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/home_screen.dart';
import 'package:bulbvpn/shared/air/air_phase.dart';
import 'package:bulbvpn/design/components/connect_control.dart';
import 'package:bulbvpn/design/components/ip_card.dart';
import 'package:bulbvpn/design/components/server_selector.dart';

HomeViewState _state({
  AirPhase phase = AirPhase.idle,
  String exitIp = '',
  String exitLocation = '',
  String exitIsp = '',
  String relayLabel = 'Auto · fastest',
  String flagCode = '',
  bool live = false,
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
    live: live,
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
}
