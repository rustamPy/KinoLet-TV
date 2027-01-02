import 'package:flutter/material.dart';

import '../core/tizen.dart';

/// The palette, type and motion, taken from Kinolet (lib/ui/theme.dart there). Every screen takes
/// them from here, or from [AppColors], which points here.
abstract final class K {
  // The midnight cinema.
  static const ink = Color(0xFF07080C);
  static const night = Color(0xFF10131C);
  static const slate = Color(0xFF1C2130);
  static const line = Color(0x24F4EFE6);
  static const screen = Color(0xFFF4EFE6); // the warm white of a lit screen
  static const muted = Color(0xFFA9AEBB);
  static const faint = Color(0xFF6F7584);
  static const glass = Color(0x2EF4EFE6);
  // The projector's light.
  static const amber = Color(0xFFF5B342);
  static const gold = Color(0xFFFFE3A6);

  /// The side rail's strip, and where a page's content starts after it.
  static const rail = 88.0, pad = 16.0;

  static const quick = Duration(milliseconds: 160);
  static const move = Duration(milliseconds: 240);
  static const scene = Duration(milliseconds: 520);
  static const ease = Curves.easeOutCubic;

  static const _display = 'Sofia Sans Condensed', _text = 'Sofia Sans';

  static const hero = TextStyle(fontFamily: _display, fontWeight: FontWeight.w900, fontSize: 74, height: .95, color: screen);
  static const headline = TextStyle(fontFamily: _display, fontWeight: FontWeight.w900, fontSize: 46, height: .98, color: screen);
  static const card = TextStyle(fontFamily: _display, fontWeight: FontWeight.w900, fontSize: 23, height: 1, color: screen);
  static const shelf = TextStyle(fontFamily: _text, fontWeight: FontWeight.w800, fontSize: 18, height: 1.2, color: screen);
  static const label = TextStyle(fontFamily: _text, fontWeight: FontWeight.w600, fontSize: 15, height: 1.25, color: screen);
  static const body = TextStyle(fontFamily: _text, fontSize: 16, height: 1.45, color: screen);
  static const small = TextStyle(fontFamily: _text, fontWeight: FontWeight.w600, fontSize: 13, height: 1.3, color: muted);

  /// A title as large as it can be and still fit its two lines: Russian ones run long.
  static TextStyle heroFor(String title, {double most = 74}) =>
      hero.copyWith(fontSize: title.length > 40 ? most * .62 : title.length > 24 ? most * .78 : most);

  /// The app's theme. [tv]: a button is quiet glass until the remote is on it, then a solid light;
  /// with touch or a mouse nothing is ever "on", so the main buttons are lit all the time.
  static ThemeData theme({required bool tv}) {
    bool lit(Set<WidgetState> s) => !tv || s.contains(WidgetState.focused);
    final button = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled)
          ? const Color(0x1AF4EFE6)
          : lit(s)
              ? amber
              : glass),
      foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? faint : lit(s) ? ink : screen),
      overlayColor: const WidgetStatePropertyAll(Color(0x14FFFFFF)),
      textStyle: WidgetStatePropertyAll(label.copyWith(fontWeight: FontWeight.w800)),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
      elevation: const WidgetStatePropertyAll(0),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: _text,
      colorScheme: const ColorScheme.dark(
        primary: amber,
        onPrimary: ink,
        primaryContainer: slate,
        onPrimaryContainer: screen,
        secondary: gold,
        onSecondary: ink,
        secondaryContainer: slate,
        onSecondaryContainer: screen,
        surface: ink,
        onSurface: screen,
        onSurfaceVariant: muted,
        surfaceContainerLowest: ink,
        surfaceContainerLow: night,
        surfaceContainer: night,
        surfaceContainerHigh: night,
        surfaceContainerHighest: slate,
        outline: faint,
        outlineVariant: line,
      ),
      // Presses shade white, not in the accent: a coloured flash on every button looked odd.
      splashColor: const Color(0x1AFFFFFF),
      highlightColor: const Color(0x0FFFFFFF),
      hoverColor: const Color(0x0AFFFFFF),
      focusColor: const Color(0x1FF4EFE6),
      scaffoldBackgroundColor: ink,
      canvasColor: night,
      appBarTheme: AppBarTheme(
        backgroundColor: ink,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        toolbarHeight: tv ? 76 : null,
        actionsPadding: EdgeInsets.only(right: tv ? 16 : 0),
        titleTextStyle: headline.copyWith(fontSize: 34),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xF207080C),
        indicatorColor: Colors.transparent,
        height: 64,
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? amber : muted)),
        labelTextStyle:
            WidgetStateProperty.resolveWith((s) => small.copyWith(fontSize: 11, color: s.contains(WidgetState.selected) ? amber : muted)),
      ),
      filledButtonTheme: FilledButtonThemeData(style: button),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: amber, textStyle: label)),
      chipTheme: ChipThemeData(
        backgroundColor: night,
        // The one picked: lighter glass and amber words; solid amber stays for what the remote is on.
        selectedColor: glass,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: label.copyWith(fontSize: 14, color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? amber : screen)),
        showCheckmark: false,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: night,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: line)),
        titleTextStyle: headline.copyWith(fontSize: 26, height: 1.1),
      ),
      bottomSheetTheme: const BottomSheetThemeData(backgroundColor: night, surfaceTintColor: Colors.transparent),
      popupMenuTheme: PopupMenuThemeData(
        color: slate,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: slate,
        contentTextStyle: label,
        actionTextColor: amber,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: amber),
      // On a TV a page comes up out of the dark; elsewhere each system's own way, with its gestures.
      pageTransitionsTheme: tv ? PageTransitionsTheme(builders: {for (final p in TargetPlatform.values) p: const _Dissolve()}) : null,
    );
  }
}

class _Dissolve extends PageTransitionsBuilder {
  const _Dissolve();

  @override
  Duration get transitionDuration => Tizen.light ? Duration.zero : K.move;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> a, Animation<double> b, Widget child) =>
      FadeTransition(opacity: CurvedAnimation(parent: a, curve: K.ease), child: child);
}
