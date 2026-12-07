import 'package:flutter/material.dart';

class AppColors {
  const AppColors._();

  static Brightness _brightness = Brightness.light;
  static bool get isDark => _brightness == Brightness.dark;

  static Color paper = const Color(0xFFF4F3EE);
  static Color paperDeep = const Color(0xFFEAECE5);
  static Color card = const Color(0xFFF9F9F5);
  static Color ink = const Color(0xFF202520);
  static Color muted = const Color(0xFF62685F);
  static Color faint = const Color(0xFF6E756B);
  static Color line = const Color(0xFFDCE0D7);
  static Color lineStrong = const Color(0xFF899184);
  static Color expense = const Color(0xFFA33B39);
  static Color expenseSoft = const Color(0xFFF0E0DC);
  static Color income = const Color(0xFF28614F);
  static Color incomeSoft = const Color(0xFFE0EAE2);
  static Color accent = const Color(0xFF28614F);
  static Color accentSoft = const Color(0xFFE0EAE2);
  static Color gold = const Color(0xFF28614F);
  static Color panel = const Color(0xFF28614F);
  static Color onPanel = const Color(0xFFF4F3EE);
  static Color input = const Color(0xFFF4F3EE);

  static void apply(Brightness brightness) {
    _brightness = brightness;
    if (brightness == Brightness.dark) {
      paper = const Color(0xFF18201C);
      paperDeep = const Color(0xFF202923);
      card = const Color(0xFF202923);
      ink = const Color(0xFFF4F3EE);
      muted = const Color(0xFFB2B9AF);
      faint = const Color(0xFF9AA396);
      line = const Color(0xFF354138);
      lineStrong = const Color(0xFF74816F);
      expense = const Color(0xFFE39B95);
      expenseSoft = const Color(0xFF382927);
      income = const Color(0xFF98C8AE);
      incomeSoft = const Color(0xFF263C30);
      accent = const Color(0xFF98C8AE);
      accentSoft = const Color(0xFF263C30);
      gold = const Color(0xFF98C8AE);
      panel = const Color(0xFF98C8AE);
      onPanel = const Color(0xFF18201C);
      input = const Color(0xFF202923);
    } else {
      paper = const Color(0xFFF4F3EE);
      paperDeep = const Color(0xFFEAECE5);
      card = const Color(0xFFF9F9F5);
      ink = const Color(0xFF202520);
      muted = const Color(0xFF62685F);
      faint = const Color(0xFF6E756B);
      line = const Color(0xFFDCE0D7);
      lineStrong = const Color(0xFF899184);
      expense = const Color(0xFFA33B39);
      expenseSoft = const Color(0xFFF0E0DC);
      income = const Color(0xFF28614F);
      incomeSoft = const Color(0xFFE0EAE2);
      accent = const Color(0xFF28614F);
      accentSoft = const Color(0xFFE0EAE2);
      gold = const Color(0xFF28614F);
      panel = const Color(0xFF28614F);
      onPanel = const Color(0xFFF4F3EE);
      input = const Color(0xFFF4F3EE);
    }
  }
}

class AppTheme {
  const AppTheme._();

  static const _font = 'Segoe UI';

  static ThemeData current(Brightness brightness) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: _font,
      scaffoldBackgroundColor: AppColors.paper,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: AppColors.panel,
        onPrimary: AppColors.onPanel,
        secondary: AppColors.income,
        onSecondary: AppColors.onPanel,
        surface: AppColors.card,
        onSurface: AppColors.ink,
        error: AppColors.expense,
        onError: AppColors.isDark
            ? const Color(0xFF202520)
            : const Color(0xFFF4F3EE),
        outline: AppColors.lineStrong,
        outlineVariant: AppColors.line,
        surfaceContainerHighest: AppColors.paperDeep,
      ),
    );

    final textTheme = base.textTheme
        .copyWith(
          displayLarge: TextStyle(
            fontSize: 44,
            fontWeight: FontWeight.w600,
            letterSpacing: -2.2,
            height: 1.02,
            color: AppColors.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          displayMedium: TextStyle(
            fontSize: 40,
            fontWeight: FontWeight.w600,
            letterSpacing: -1.4,
            height: 1.08,
            color: AppColors.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          headlineLarge: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.8,
            height: 1.15,
            color: AppColors.ink,
          ),
          headlineMedium: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.4,
            height: 1.2,
            color: AppColors.ink,
          ),
          titleLarge: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            height: 1.3,
            color: AppColors.ink,
          ),
          titleMedium: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1.35,
            color: AppColors.ink,
          ),
          bodyLarge: TextStyle(
            fontSize: 15,
            height: 1.55,
            color: AppColors.ink,
          ),
          bodyMedium: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: AppColors.ink,
          ),
          bodySmall: TextStyle(
            fontSize: 12,
            height: 1.45,
            color: AppColors.muted,
          ),
          labelLarge: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
            color: AppColors.ink,
          ),
          labelSmall: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.8,
            color: AppColors.muted,
          ),
        )
        .apply(
          fontFamily: _font,
          bodyColor: AppColors.ink,
          displayColor: AppColors.ink,
        );

    return base.copyWith(
      textTheme: textTheme,
      dividerTheme: DividerThemeData(
        color: AppColors.line,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.input,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        hintStyle: TextStyle(color: AppColors.faint, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.accent, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.expense),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
          backgroundColor: AppColors.panel,
          foregroundColor: AppColors.onPanel,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontFamily: _font,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          side: BorderSide(color: AppColors.lineStrong),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontFamily: _font,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.ink,
          textStyle: const TextStyle(
            fontFamily: _font,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: AppColors.ink,
          highlightColor: AppColors.paperDeep,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.panel,
        contentTextStyle: TextStyle(color: AppColors.onPanel, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        actionTextColor: AppColors.onPanel,
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.card,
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
        backgroundColor: AppColors.card,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        headerBackgroundColor: AppColors.paperDeep,
        headerForegroundColor: AppColors.ink,
        dayShape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        todayForegroundColor: WidgetStatePropertyAll(AppColors.accent),
        todayBorder: BorderSide(color: AppColors.accent),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.card,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.accentSoft,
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
                ? AppColors.accent
                : AppColors.muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? AppColors.accent
                : AppColors.muted,
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.accent,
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
