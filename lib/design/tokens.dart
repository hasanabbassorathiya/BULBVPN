import 'package:material_ui/material_ui.dart';

/// Design tokens for the BULBVPN home surface.
///
/// Colors come from [SimpleColors] via the theme; these constants cover the
/// non-color primitives (spacing, radii, motion) so every new component
/// shares one rhythm.
class BulbSpacing {
  BulbSpacing._();
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
}

/// The one corner-radius scale in the app, stated as a rule and never mixed:
/// actions are pills, cards 20, inputs 14, chips/small 10.
class BulbRadii {
  BulbRadii._();
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 20;
  static const double pill = 999;
}

class BulbMotion {
  BulbMotion._();
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 320);
  static const Curve ease = Curves.easeOutCubic;
  static const Curve spring = Curves.easeOutBack;
}
