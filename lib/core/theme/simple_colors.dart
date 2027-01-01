import 'package:material_ui/material_ui.dart';

/// BULB design language v2 — dark-first, in the grammar of the best consumer
/// VPN apps (Proton, Surfshark, Nord).
///
/// One accent (electric teal) and one cool grey family. Depth comes from
/// layered near-black surfaces, never from borders or shadows on every card.
/// The mint is reserved for "bytes are crossing"; red only for fault.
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
  /// the product is dark-first like the major consumer VPNs. One cool grey
  /// family; the teal is the only hue spent on action.
  static const light = SimpleColors(
    brightness: Brightness.light,
    primary: Color(0xFF0D9488),
    accent: Color(0xFF0D9488),
    accentInk: Color(0xFFF7FAFA),
    background: Color(0xFFF4F7F6),
    backgroundTop: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surfaceVariant: Color(0xFFE7EDEC),
    ink: Color(0xFF0B1517),
    inkSoft: Color(0xFF3D5250),
    inkFaint: Color(0xFF71827F),
    hairline: Color(0xFFD8E2E0),
    connected: Color(0xFF059669),
    connectedInk: Color(0xFFF7FAFA),
    error: Color(0xFFDC2626),
    errorInk: Color(0xFFF7FAFA),
  );

  /// Dark-first palette: near-black cool ground, layered surfaces, one
  /// electric teal that means "on". High contrast, WCAG AAA. Depth is tone —
  /// no card carries a border.
  static const dark = SimpleColors(
    brightness: Brightness.dark,
    primary: Color(0xFF2DD4BF),
    accent: Color(0xFF2DD4BF),
    accentInk: Color(0xFF03110E),
    background: Color(0xFF060A0C),
    backgroundTop: Color(0xFF0A1114),
    surface: Color(0xFF0F171A),
    surfaceVariant: Color(0xFF162226),
    ink: Color(0xFFF2F7F6),
    inkSoft: Color(0xFFAEC2BE),
    inkFaint: Color(0xFF6E8280),
    hairline: Color(0xFF1C2A2E),
    connected: Color(0xFF34D399),
    connectedInk: Color(0xFF03110E),
    error: Color(0xFFF87171),
    errorInk: Color(0xFF2A0808),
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
