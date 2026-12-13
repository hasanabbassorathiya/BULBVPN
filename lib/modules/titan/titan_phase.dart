/// The single phase the connect face renders.
///
/// The UI never invents progress: "connected" requires a fresh data proof,
/// otherwise the face stays on "verifying".
enum TitanPhase {
  idle,
  preparing,
  dialing,
  verifying,
  connected,
  degraded,
  offline,
  error,
}

extension TitanPhaseX on TitanPhase {
  String get word => switch (this) {
        TitanPhase.idle => 'Not Connected',
        TitanPhase.preparing => 'Preparing',
        TitanPhase.dialing => 'Connecting',
        TitanPhase.verifying => 'Verifying',
        TitanPhase.connected => 'Connected',
        TitanPhase.degraded => 'Degraded',
        TitanPhase.offline => "You're Offline",
        TitanPhase.error => "Can't Connect",
      };

  bool get isFault =>
      this == TitanPhase.error || this == TitanPhase.offline;
}
