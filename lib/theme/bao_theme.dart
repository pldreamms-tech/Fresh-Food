import 'package:material_ui/material_ui.dart';

abstract final class BaoColors {
  static const background = Color(0xFFFFF8EC);
  static const ink = Color(0xFF2F241C);
  static const inkSoft = Color(0xFF8C7364);
  static const primary = Color(0xFFE36B43);
  static const primaryDeep = Color(0xFFC24E2E);
  static const primarySoft = Color(0xFFF6D3C4);
  static const card = Color(0xFFFFFBF5);
  static const cardPeach = Color(0xFFFDE6D4);
  static const cardPink = Color(0xFFF8E0DA);
  static const line = Color(0xFFF0E0D0);
  static const tape = Color(0xFFE7B89A);
  static const sage = Color(0xFF5E8A62);
  static const sageSoft = Color(0xFFE5F0DC);
  static const danger = Color(0xFFC4473A);
  static const white = Color(0xFFFFFCF8);
}

const cjkFallback = <String>[
  'Noto Sans SC',
  'Noto Sans CJK SC',
  'Source Han Sans SC',
  'DroidSansFallback',
  'sans-serif',
];

const logoStyle = TextStyle(
  fontFamily: 'MaShanZheng',
  fontFamilyFallback: cjkFallback,
  fontSize: 46,
  height: 1.05,
  color: BaoColors.primaryDeep,
);

ThemeData baoTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: BaoColors.primary,
    brightness: Brightness.light,
  ).copyWith(
    primary: BaoColors.primary,
    onPrimary: Colors.white,
    secondary: BaoColors.primaryDeep,
    onSecondary: Colors.white,
    surface: BaoColors.card,
    onSurface: BaoColors.ink,
    error: BaoColors.danger,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamilyFallback: cjkFallback,
    scaffoldBackgroundColor: BaoColors.background,
    splashColor: BaoColors.primarySoft,
    textTheme: const TextTheme(
      bodyLarge: TextStyle(fontSize: 18, height: 1.35, color: BaoColors.ink),
      bodyMedium: TextStyle(fontSize: 16, height: 1.35, color: BaoColors.ink),
      titleLarge: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: BaoColors.ink, height: 1.2),
    ),
    appBarTheme: const AppBarThemeData(
      backgroundColor: BaoColors.background,
      foregroundColor: BaoColors.ink,
      elevation: 0,
      centerTitle: true,
    ),
    datePickerTheme: const DatePickerThemeData(
      backgroundColor: BaoColors.card,
      headerBackgroundColor: BaoColors.primary,
      headerForegroundColor: Colors.white,
      dayForegroundColor: WidgetStatePropertyAll(BaoColors.ink),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: BaoColors.card,
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: BaoColors.ink),
      contentTextStyle: TextStyle(fontSize: 16, height: 1.4, color: BaoColors.ink),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: BaoColors.ink,
      contentTextStyle: TextStyle(fontSize: 16, color: Colors.white, height: 1.35),
      behavior: SnackBarBehavior.floating,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: BaoColors.primary,
      selectionColor: BaoColors.primarySoft,
      selectionHandleColor: BaoColors.primary,
    ),
  );
}
