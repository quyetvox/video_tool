/// Spacing tokens on a 4pt grid.
class AppSpace {
  const AppSpace._();

  static const double xxs = 2.0;
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
}

/// Corner radius tokens.
class AppRadius {
  const AppRadius._();

  static const double chip = 4.0;
  static const double control = 6.0;
  static const double card = 10.0;
}

/// Fixed component dimension tokens.
class AppSize {
  const AppSize._();

  static const double compact = 24.0;
  static const double control = 28.0;
  static const double form = 32.0;
  static const double bar = 40.0;
  static const double rail = 48.0;
  static const double nav = 224.0;
}

/// Motion duration tokens (all <= 200ms).
class AppMotion {
  const AppMotion._();

  static const Duration fast = Duration(milliseconds: 120);
  static const Duration panel = Duration(milliseconds: 180);
}
