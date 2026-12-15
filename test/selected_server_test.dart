import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bulbvpn/modules/core/vpn_server.dart';
import 'package:bulbvpn/modules/main/presentation/widgets/server_sheet.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('select persists the server IP', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final server = VpnServer(
      hostName: 'h',
      ip: '1.2.3.4',
      countryLong: 'Japan',
      countryShort: 'JP',
      score: 1,
      ping: 10,
      speed: 1,
      numVpnSessions: 1,
      uptime: 1,
      openVpnConfigBase64: '',
    );

    await container.read(selectedServerProvider.notifier).select(server);
    expect(container.read(selectedServerProvider)?.ip, '1.2.3.4');
    expect(await SelectedServerNotifier.savedIp(), '1.2.3.4');
  });

  test('select(null) clears the persisted IP', () async {
    SharedPreferences.setMockInitialValues({'selected_server_ip': '1.2.3.4'});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await container.read(selectedServerProvider.notifier).select(null);
    expect(container.read(selectedServerProvider), isNull);
    expect(await SelectedServerNotifier.savedIp(), isNull);
  });

  test('savedIp returns null when nothing stored', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await SelectedServerNotifier.savedIp(), isNull);
  });
}
