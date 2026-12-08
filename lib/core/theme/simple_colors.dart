import 'package:flutter/material.dart';

/// Surfshark-style theme: dark mode only, OLED-safe.
///
/// Deep-navy ground (#021528), brand blue-green accent (#1EBFBF),
/// connected green (#22C55E), white foreground. No day/night split —
/// the app is dark everywhere, which matches a VPN that runs in the background
/// and only surfaces when it has something to say.
@immutable
class SimpleColors extends ThemeExtension<SimpleColors> {
  const SimpleColors({
    required this.brightness,
    required this.primary,
    required this.accent,
    required this.accentInk,
    required this.background,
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

  /// Navy primary brand color.
  final Color primary;

  /// OLED-safe background: near-black.
  final Color background;

  /// Slightly lighter surface for cards and sheets.
  final Color surface;

  /// Secondary surface for subtle grouping.
  final Color surfaceVariant;

  /// White foreground for high-contrast text.
  final Color ink;

  /// Secondary print, pulled toward the background.
  final Color inkSoft;

  /// Tertiary print: small text that is present but not urgent.
  final Color inkFaint;

  /// Subtle hairline for dividers and borders.
  final Color hairline;

  /// Connected green — the one accent that means "bytes are crossing".
  final Color connected;

  /// Text printed on the connected green.
  final Color connectedInk;

  /// Error red for failed states.
  final Color error;

  /// Text printed on the error red.
  final Color errorInk;

  /// Brand blue-green (#1EBFBF) — Surfshark's signature accent, used for
  /// focus, selection and secondary actions.
  final Color accent;

  /// Ink printed on the accent (dark teal-black for contrast on #1EBFBF).
  final Color accentInk;

  static const dark = SimpleColors(
    brightness: Brightness.dark,
    primary: Color(0xFF1EBFBF),
    accent: Color(0xFF1EBFBF),
    accentInk: Color(0xFF032B2B),
    background: Color(0xFF021528),
    surface: Color(0xFF0A2A43),
    surfaceVariant: Color(0xFF103153),
    ink: Color(0xFFFFFFFF),
    inkSoft: Color(0xFFB8C9D9),
    inkFaint: Color(0xFF5E7A94),
    hairline: Color(0x1FFFFFFF),
    connected: Color(0xFF22C55E),
    connectedInk: Color(0xFF052E16),
    error: Color(0xFFEF4444),
    errorInk: Color(0xFFFEE2E2),
  );

  bool get isDark => brightness == Brightness.dark;

  @override
  SimpleColors copyWith({
    Brightness? brightness,
    Color? primary,
    Color? accent,
    Color? accentInk,
    Color? background,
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
      Theme.of(this).extension<SimpleColors>() ?? SimpleColors.dark;
}
