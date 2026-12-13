/// Timing and ordering policy for the two Android engines.
///
/// Android dials VPN Gate (SoftEther) and REALITY/XHTTP. Dialling them at the
/// same time is not safe: each installs a device-wide TUN and the second one
/// revokes the first, so only one engine may run at a time. The dead time on a
/// network that blocks VPN Gate therefore comes from the first phase, and this
/// policy shrinks that phase as the network keeps failing it.
///
/// Rules:
/// * a network with no history gives SoftEther one honest chance (30 s);
/// * every recorded failure shortens the next phase (16 s, then 14 s);
/// * no phase or dial window is shorter than [minimumDialWindow]: a handshake
///   needs about 12 s before the native session has an address, so a cap under
///   that can only ever cut a dial that was still working;
/// * after three failures SoftEther no longer leads, and REALITY goes first
///   unless REALITY is also failing;
/// * one REALITY dial (handshake plus data gate) is always reserved, so the
///   phase can never eat the budget the fallback needs;
/// * an imported REALITY profile is never dialled as SoftEther.
class AndroidDialPolicy {
  const AndroidDialPolicy({
    required this.softEtherFirst,
    required this.softEtherDials,
    required this.softEtherPhase,
    required this.softEtherDialTimeout,
  });

  /// Whether the SoftEther phase runs before REALITY.
  final bool softEtherFirst;

  /// Dial attempts allowed in the SoftEther phase (0 means skip it).
  final int softEtherDials;

  /// Wall-clock ceiling for the whole SoftEther phase, probing included.
  final Duration softEtherPhase;

  /// Ceiling for one dial, so a stalled handshake cannot outlive the phase.
  final Duration softEtherDialTimeout;

  /// `RealityEngine.connectTimeout + tunnelProbeTimeout`; one REALITY dial
  /// cannot finish with less time than this.
  static const Duration minimumRealityWindow = Duration(seconds: 22);

  /// Shortest window worth giving one SoftEther dial.
  ///
  /// The docs measure about 12 s from handshake start to an assigned IP
  /// (`softether_get_assigned_ip`), so a shorter cap cuts a dial that was
  /// still progressing. 14 s keeps that handshake plus a small margin.
  static const Duration minimumDialWindow = Duration(seconds: 14);

  /// Decides the phase that runs before REALITY.
  static AndroidDialPolicy decide({
    required bool importedProfile,
    required int softEtherStreak,
    required int realityStreak,
    required Duration remaining,
  }) {
    if (importedProfile) {
      return const AndroidDialPolicy(
        softEtherFirst: false,
        softEtherDials: 0,
        softEtherPhase: Duration.zero,
        softEtherDialTimeout: Duration.zero,
      );
    }
    final shape = _shapeFor(softEtherStreak);
    // Three failures on this network mean SoftEther is being throttled here.
    // REALITY leads, unless REALITY has failed here too — then the freshest
    // evidence is old and SoftEther gets a short probe instead.
    final realityFirst = softEtherStreak >= 3 && realityStreak < 3;
    final bounded = _bounded(shape.phase, remaining);
    final canRun = !realityFirst && bounded > Duration.zero;
    return AndroidDialPolicy(
      softEtherFirst: canRun,
      softEtherDials: canRun ? shape.dials : 0,
      softEtherPhase: canRun ? bounded : Duration.zero,
      softEtherDialTimeout: canRun
          ? _shorter(shape.dialTimeout, bounded)
          : Duration.zero,
    );
  }

  /// Phase allowed after REALITY failed in the same press.
  ///
  /// Uses whatever budget is left, still keeping a REALITY-sized reserve out
  /// of the calculation so this never invents time that does not exist.
  static AndroidDialPolicy fallback({
    required bool importedProfile,
    required int softEtherStreak,
    required Duration remaining,
  }) {
    if (importedProfile) {
      return const AndroidDialPolicy(
        softEtherFirst: false,
        softEtherDials: 0,
        softEtherPhase: Duration.zero,
        softEtherDialTimeout: Duration.zero,
      );
    }
    final shape = _shapeFor(softEtherStreak);
    // Falling back means REALITY already spent its dials, so the only rule
    // left is "do not start a dial that cannot finish before the press ends",
    // measured against a real handshake, not a token few seconds.
    final bounded = remaining < shape.phase ? remaining : shape.phase;
    final canRun = bounded >= minimumDialWindow;
    return AndroidDialPolicy(
      softEtherFirst: false,
      // Whatever is left is a last attempt, not a second full phase.
      softEtherDials: canRun ? 1 : 0,
      softEtherPhase: canRun ? bounded : Duration.zero,
      softEtherDialTimeout: canRun
          ? _shorter(shape.dialTimeout, bounded)
          : Duration.zero,
    );
  }

  static ({int dials, Duration phase, Duration dialTimeout}) _shapeFor(
    int streak,
  ) {
    if (streak <= 0) {
      return (
        dials: 2,
        phase: const Duration(seconds: 30),
        dialTimeout: const Duration(seconds: 24),
      );
    }
    if (streak == 1) {
      return (
        dials: 1,
        phase: const Duration(seconds: 16),
        dialTimeout: const Duration(seconds: 16),
      );
    }
    if (streak == 2) {
      return (
        dials: 1,
        phase: minimumDialWindow,
        dialTimeout: minimumDialWindow,
      );
    }
    return (
      dials: 1,
      phase: minimumDialWindow,
      dialTimeout: minimumDialWindow,
    );
  }

  /// Phase length that still leaves one REALITY dial of room.
  ///
  /// Returns zero when the room left is shorter than one honest dial, so the
  /// phase is skipped instead of cut.
  static Duration _bounded(Duration phase, Duration remaining) {
    final max = remaining - minimumRealityWindow;
    if (max < minimumDialWindow) return Duration.zero;
    return phase <= max ? phase : max;
  }

  static Duration _shorter(Duration a, Duration b) => a <= b ? a : b;
}
