import 'package:flutter/material.dart';

/// The player keeps Kinolet's own look (orange, the system's letters, a white frame under the remote)
/// while the rest of the app wears Kinolet's. Its files take their colours from here.
class AppColors {
  static const bg = Color(0xFF0D0D0F);
  static const card = Color(0xFF212121);
  static const cardHi = Color(0xFF2C2C2E);
  static const accent = Color(0xFFFF732E);
  static const secondary = Color(0x99FFFFFF);
}

/// Everything inside is the player: its pages, sheets and dialogs.
class PlayerLook extends StatelessWidget {
  const PlayerLook({super.key, required this.child});
  final Widget child;

  static bool around(BuildContext c) => c.findAncestorWidgetOfExactType<PlayerLook>() != null;

  static final ThemeData theme = _theme();

  static ThemeData _theme() {
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.accent, brightness: Brightness.dark).copyWith(
      primary: AppColors.accent,
      onPrimary: Colors.white,
      surface: AppColors.bg,
      surfaceContainerHighest: AppColors.card,
    );
    return ThemeData(
      colorScheme: scheme,
      // Presses shade white, not in the accent: an orange flash on every button looked odd.
      splashColor: const Color(0x1AFFFFFF),
      highlightColor: const Color(0x0FFFFFFF),
      hoverColor: const Color(0x0AFFFFFF),
      focusColor: const Color(0x1FFFFFFF),
      scaffoldBackgroundColor: AppColors.bg,
      canvasColor: AppColors.bg,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white),
      ),
      popupMenuTheme: const PopupMenuThemeData(color: AppColors.card),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      useMaterial3: true,
    );
  }

  @override
  Widget build(BuildContext context) => Theme(data: theme, child: child);
}
