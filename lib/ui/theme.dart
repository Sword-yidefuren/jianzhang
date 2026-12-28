import 'package:flutter/material.dart';

class AppPalette {
  const AppPalette._({
    required this.isDark,
    required this.paper,
    required this.paperDeep,
    required this.card,
    required this.ink,
    required this.muted,
    required this.faint,
    required this.line,
    required this.lineStrong,
    required this.expense,
    required this.expenseSoft,
    required this.income,
    required this.incomeSoft,
    required this.accent,
    required this.accentSoft,
    required this.gold,
    required this.panel,
    required this.onPanel,
    required this.input,
  });

  final bool isDark;
  final Color paper;
  final Color paperDeep;
  final Color card;
  final Color ink;
  final Color muted;
  final Color faint;
  final Color line;
  final Color lineStrong;
  final Color expense;
  final Color expenseSoft;
  final Color income;
  final Color incomeSoft;
  final Color accent;
  final Color accentSoft;
  final Color gold;
  final Color panel;
  final Color onPanel;
  final Color input;

  static const AppPalette light = AppPalette._(
    isDark: false,
    paper: Color(0xFFF4F3EE),
    paperDeep: Color(0xFFEAECE5),
    card: Color(0xFFF9F9F5),
    ink: Color(0xFF202520),
    muted: Color(0xFF62685F),
    faint: Color(0xFF6E756B),
    line: Color(0xFFDCE0D7),
    lineStrong: Color(0xFF899184),
    expense: Color(0xFFA33B39),
    expenseSoft: Color(0xFFF0E0DC),
    income: Color(0xFF28614F),
    incomeSoft: Color(0xFFE0EAE2),
    accent: Color(0xFF242924),
    accentSoft: Color(0xFFE6E6DF),
    gold: Color(0xFFA83228),
    panel: Color(0xFF242924),
    onPanel: Color(0xFFF4F3EE),
    input: Color(0xFFF4F3EE),
  );

  static const AppPalette dark = AppPalette._(
    isDark: true,
    paper: Color(0xFF181C1A),
    paperDeep: Color(0xFF212623),
    card: Color(0xFF212623),
    ink: Color(0xFFF2F0E8),
    muted: Color(0xFFA8AEA6),
    faint: Color(0xFF8F968D),
    line: Color(0xFF333A36),
    lineStrong: Color(0xFF6E7771),
    expense: Color(0xFFE39B95),
    expenseSoft: Color(0xFF382927),
    income: Color(0xFF8EC3A8),
    incomeSoft: Color(0xFF23382D),
    accent: Color(0xFFE6E3D8),
    accentSoft: Color(0xFF2E3430),
    gold: Color(0xFFD66B61),
    panel: Color(0xFFE6E3D8),
    onPanel: Color(0xFF181C1A),
    input: Color(0xFF212623),
  );

  static AppPalette of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

class AppColors {
  const AppColors._();

  static Brightness _brightness = Brightness.light;
  static bool get isDark => _brightness == Brightness.dark;

  static Color paper = AppPalette.light.paper;
  static Color paperDeep = AppPalette.light.paperDeep;
  static Color card = AppPalette.light.card;
  static Color ink = AppPalette.light.ink;
  static Color muted = AppPalette.light.muted;
  static Color faint = AppPalette.light.faint;
  static Color line = AppPalette.light.line;
  static Color lineStrong = AppPalette.light.lineStrong;
  static Color expense = AppPalette.light.expense;
  static Color expenseSoft = AppPalette.light.expenseSoft;
  static Color income = AppPalette.light.income;
  static Color incomeSoft = AppPalette.light.incomeSoft;
  static Color accent = AppPalette.light.accent;
  static Color accentSoft = AppPalette.light.accentSoft;
  static Color gold = AppPalette.light.gold;
  static Color panel = AppPalette.light.panel;
  static Color onPanel = AppPalette.light.onPanel;
  static Color input = AppPalette.light.input;

  static void apply(Brightness brightness) {
    _brightness = brightness;
    final palette = AppPalette.of(brightness);
    paper = palette.paper;
    paperDeep = palette.paperDeep;
    card = palette.card;
    ink = palette.ink;
    muted = palette.muted;
    faint = palette.faint;
    line = palette.line;
    lineStrong = palette.lineStrong;
    expense = palette.expense;
    expenseSoft = palette.expenseSoft;
    income = palette.income;
    incomeSoft = palette.incomeSoft;
    accent = palette.accent;
    accentSoft = palette.accentSoft;
    gold = palette.gold;
    panel = palette.panel;
    onPanel = palette.onPanel;
    input = palette.input;
  }
}

class AppTheme {
  const AppTheme._();

  static ThemeData current(Brightness brightness) {
    final palette = AppPalette.of(brightness);
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: palette.paper,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: palette.panel,
        onPrimary: palette.onPanel,
        secondary: palette.income,
        onSecondary: palette.onPanel,
        surface: palette.card,
        onSurface: palette.ink,
        error: palette.expense,
        onError: palette.isDark
            ? const Color(0xFF202520)
            : const Color(0xFFF4F3EE),
        outline: palette.lineStrong,
        outlineVariant: palette.line,
        surfaceContainerHighest: palette.paperDeep,
      ),
    );

    final textTheme = base.textTheme
        .copyWith(
          displayLarge: TextStyle(
            fontSize: 44,
            fontWeight: FontWeight.w600,
            letterSpacing: -2.2,
            height: 1.02,
            color: palette.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          displayMedium: TextStyle(
            fontSize: 40,
            fontWeight: FontWeight.w600,
            letterSpacing: -1.4,
            height: 1.08,
            color: palette.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          headlineLarge: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.8,
            height: 1.15,
            color: palette.ink,
          ),
          headlineMedium: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.4,
            height: 1.2,
            color: palette.ink,
          ),
          titleLarge: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            height: 1.3,
            color: palette.ink,
          ),
          titleMedium: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1.35,
            color: palette.ink,
          ),
          bodyLarge: TextStyle(
            fontSize: 15,
            height: 1.55,
            color: palette.ink,
          ),
          bodyMedium: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: palette.ink,
          ),
          bodySmall: TextStyle(
            fontSize: 12,
            height: 1.45,
            color: palette.muted,
          ),
          labelLarge: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
            color: palette.ink,
          ),
          labelSmall: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.8,
            color: palette.muted,
          ),
        )
        .apply(
          bodyColor: palette.ink,
          displayColor: palette.ink,
        );

    return base.copyWith(
      textTheme: textTheme,
      dividerTheme: DividerThemeData(
        color: palette.line,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.input,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        hintStyle: TextStyle(color: palette.faint, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: palette.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: palette.accent, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: palette.expense),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
          backgroundColor: palette.panel,
          foregroundColor: palette.onPanel,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.ink,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          side: BorderSide(color: palette.lineStrong),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.ink,
          textStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: palette.ink,
          highlightColor: palette.paperDeep,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.panel,
        contentTextStyle: TextStyle(color: palette.onPanel, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        actionTextColor: palette.onPanel,
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.card,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: const Color(0xFF202520).withValues(alpha: 0.48),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: palette.card,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        headerBackgroundColor: palette.paperDeep,
        headerForegroundColor: palette.ink,
        dayShape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        todayForegroundColor: WidgetStatePropertyAll(palette.accent),
        todayBorder: BorderSide(color: palette.accent),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.card,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        indicatorColor: palette.accentSoft,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? palette.accent
                : palette.muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? palette.accent
                : palette.muted,
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.accent,
      ),
    );
  }

  static TextStyle numeric({
    double size = 28,
    FontWeight weight = FontWeight.w600,
    Color? color,
    double letterSpacing = -0.8,
  }) {
    return TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppColors.ink,
      letterSpacing: letterSpacing,
      height: 1.08,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }
}
