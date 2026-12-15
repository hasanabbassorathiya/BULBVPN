import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One dial attempt's outcome, used by the debug/telemetry line on the connect
/// screen. Updated live during the REALITY ladder.
class VpnTelemetry {
  const VpnTelemetry({
    this.fingerprint = '',
    this.relay = '',
    this.bytes = 0,
    this.latencyMs = 0,
    this.result = '',
  });

  final String fingerprint;
  final String relay;
  final int bytes;
  final int latencyMs;
  final String result;

  String get line =>
      'fingerprint=$fingerprint relay=$relay bytes=$bytes latency=${latencyMs}ms';

  VpnTelemetry copyWith({
    String? fingerprint,
    String? relay,
    int? bytes,
    int? latencyMs,
    String? result,
  }) =>
      VpnTelemetry(
        fingerprint: fingerprint ?? this.fingerprint,
        relay: relay ?? this.relay,
        bytes: bytes ?? this.bytes,
        latencyMs: latencyMs ?? this.latencyMs,
        result: result ?? this.result,
      );
}

final vpnTelemetryProvider =
    StateProvider<VpnTelemetry>((ref) => const VpnTelemetry());