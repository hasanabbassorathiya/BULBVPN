import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:bulbvpn/app/app.dart';
import 'package:bulbvpn/modules/core/vpn_controller.dart';
import 'package:bulbvpn/shared/providers/connection_state_provider.dart';
import 'package:bulbvpn/shared/providers/exit_ip_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('VPN Gate connect/disconnect cycle', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: App()));
    // Wait for startup + VPN init.
    for (int i = 0; i < 60; i++) {
      await tester.pump(const Duration(seconds: 1));
      try {
        final container = ProviderScope.containerOf(tester.element(find.byType(App)));
        final state = container.read(connectionStateProvider);
        if (state.status == ConnectionStatus.disconnected ||
            state.status == ConnectionStatus.connected) {
          break;
        }
      } catch (_) {}
    }

    final container = ProviderScope.containerOf(tester.element(find.byType(App)));
    final vpn = VpnController();

    // Baseline IP.
    String? baselineIp;
    try {
      baselineIp = container.read(exitIpProvider)?.ip;
    } catch (_) {}
    // ignore: avoid_print
    print('BASELINE_IP=$baselineIp');

    // Connect.
    await vpn.handleConnectionButton();
    // Wait up to 90s for connected.
    bool connected = false;
    for (int i = 0; i < 90; i++) {
      await tester.pump(const Duration(seconds: 1));
      final st = container.read(connectionStateProvider);
      if (st.status == ConnectionStatus.connected) {
        connected = true;
        break;
      }
      if (st.status == ConnectionStatus.error ||
          st.status == ConnectionStatus.noInternet) {
        break;
      }
    }
    // ignore: avoid_print
    print('CONNECTED=$connected');
    String? exitIp;
    if (connected) {
      try {
        exitIp = container.read(exitIpProvider)?.ip;
      } catch (_) {}
    }
    // ignore: avoid_print
    print('EXIT_IP=$exitIp');

    // Disconnect.
    await vpn.handleConnectionButton();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(seconds: 1));
      final st = container.read(connectionStateProvider);
      if (st.status == ConnectionStatus.disconnected) break;
    }
    final finalStatus = container.read(connectionStateProvider).status;
    // ignore: avoid_print
    print('FINAL_STATUS=$finalStatus');

    expect(connected, isTrue, reason: 'VPN did not connect');
    expect(exitIp, isNotNull, reason: 'exit IP not captured');
    expect(finalStatus, ConnectionStatus.disconnected,
        reason: 'app not disconnected at end');
  });
}
