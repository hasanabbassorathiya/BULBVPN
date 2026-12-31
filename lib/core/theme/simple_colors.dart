import 'package:flutter/material.dart';

/// Deep-navy theme in the grammar of the big consumer VPNs.
///
/// Near-black navy ground, white print, one bright teal that means "on", and a
/// soft mint for confirmed traffic. One palette only — no day/night split.
@immutable
class SimpleColors extends ThemeExtension<SimpleColors> {
  const SimpleColors({
    required this.brightness,
    required this.primary,
    required this.accent,
    required this.accentInk,
    required this.background,
    required this.backgroundTop,
    required this.surface,
    required this.surfaceVariant,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.hairline,
    required this.connected,
    required this.connectedInk,
    required this.error,
    required this.errorInk,
  });

  final Brightness brightness;

  /// Teal brand color.
  final Color primary;

  /// Screen ground: deep navy.
  final Color background;

  /// The lighter navy at the top of the screen, behind the status area.
  final Color backgroundTop;

  /// Raised card for rows and sheets.
  final Color surface;

  /// Second raised tone for grouped or pressed surfaces.
  final Color surfaceVariant;

  /// White print.
  final Color ink;

  /// Secondary print.
  final Color inkSoft;

  /// Tertiary print for hints and units.
  final Color inkFaint;

  /// Hairline for dividers and borders.
  final Color hairline;

  /// Mint — the one color that means "bytes are crossing".
  final Color connected;

  /// Text printed on the mint.
  final Color connectedInk;

  /// Error red for failed states.
  final Color error;

  /// Text printed on the error red.
  final Color errorInk;

  /// Brand teal (Surfshark-style #14D6C8), used for the primary action, focus
  /// and selection.
  final Color accent;

  /// Ink printed on the accent.
  final Color accentInk;

  /// Light theme kept for accessibility parity, but no longer the default —
  /// the product is dark-first like the major consumer VPNs.
  static const light = SimpleColors(
    brightness: Brightness.light,
    primary: Color(0xFF0E7C86),
    accent: Color(0xFF0E7C86),
    accentInk: Color(0xFFF7F4EC),
    background: Color(0xFFE9F0EC),
    backgroundTop: Color(0xFFF7F4EC),
    surface: Color(0xFFF7F4EC),
    surfaceVariant: Color(0xFFDCE8E2),
    ink: Color(0xFF0E1B1D),
    inkSoft: Color(0xFF2F4A4D),
    inkFaint: Color(0xFF6B7F7C),
    hairline: Color(0xFFBFD0C8),
    connected: Color(0xFF0E7C86),
    connectedInk: Color(0xFFF7F4EC),
    error: Color(0xFFB42318),
    errorInk: Color(0xFFF7F4EC),
  );

  /// Dark-first palette: deep near-black navy ground, one vibrant teal that
  /// means "on", soft mint for live traffic. High contrast, WCAG AAA.
  static const dark = SimpleColors(
    brightness: Brightness.dark,
    primary: Color(0xFF2DD4BF),
    accent: Color(0xFF2DD4BF),
    accentInk: Color(0xFF04110F),
    background: Color(0xFF070D10),
    backgroundTop: Color(0xFF0C181C),
    surface: Color(0xFF101E22),
    surfaceVariant: Color(0xFF182B30),
    ink: Color(0xFFF0F7F5),
    inkSoft: Color(0xFFB9CBC7),
    inkFaint: Color(0xFF7E938F),
    hairline: Color(0xFF24393D),
    connected: Color(0xFF34D399),
    connectedInk: Color(0xFF04110F),
    error: Color(0xFFFF6B6B),
    errorInk: Color(0xFF320A0A),
  );

  bool get isLight => brightness == Brightness.light;

  @override
  SimpleColors copyWith({
    Brightness? brightness,
    Color? primary,
    Color? accent,
    Color? accentInk,
    Color? background,
    Color? backgroundTop,
    Color? surface,
    Color? surfaceVariant,
    Color? ink,
    Color? inkSoft,
    Color? inkFaint,
    Color? hairline,
    Color? connected,
    Color? connectedInk,
    Color? error,
    Color? errorInk,
  }) {
    return SimpleColors(
      brightness: brightness ?? this.brightness,
      primary: primary ?? this.primary,
      accent: accent ?? this.accent,
      accentInk: accentInk ?? this.accentInk,
      background: background ?? this.background,
      backgroundTop: backgroundTop ?? this.backgroundTop,
      surface: surface ?? this.surface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      ink: ink ?? this.ink,
      inkSoft: inkSoft ?? this.inkSoft,
      inkFaint: inkFaint ?? this.inkFaint,
      hairline: hairline ?? this.hairline,
      connected: connected ?? this.connected,
      connectedInk: connectedInk ?? this.connectedInk,
      error: error ?? this.error,
      errorInk: errorInk ?? this.errorInk,
    );
  }

  @override
  SimpleColors lerp(covariant SimpleColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return SimpleColors(
      brightness: t < 0.5 ? brightness : other.brightness,
      primary: c(primary, other.primary),
      accent: c(accent, other.accent),
      accentInk: c(accentInk, other.accentInk),
      background: c(background, other.background),
      backgroundTop: c(backgroundTop, other.backgroundTop),
      surface: c(surface, other.surface),
      surfaceVariant: c(surfaceVariant, other.surfaceVariant),
      ink: c(ink, other.ink),
      inkSoft: c(inkSoft, other.inkSoft),
      inkFaint: c(inkFaint, other.inkFaint),
      hairline: c(hairline, other.hairline),
      connected: c(connected, other.connected),
      connectedInk: c(connectedInk, other.connectedInk),
      error: c(error, other.error),
      errorInk: c(errorInk, other.errorInk),
    );
  }
}

extension SimpleOnContext on BuildContext {
  SimpleColors get simple =>
      Theme.of(this).extension<SimpleColors>() ?? SimpleColors.light;
}
