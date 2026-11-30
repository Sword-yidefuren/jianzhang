import 'package:flutter/material.dart';

class AppColors {
  const AppColors._();

  static Brightness _brightness = Brightness.light;
  static bool get isDark => _brightness == Brightness.dark;

  static Color paper = const Color(0xFFF4F1EA);
  static Color paperDeep = const Color(0xFFECE7DD);
  static Color card = const Color(0xFFFFFCF6);
  static Color ink = const Color(0xFF232320);
  static Color muted = const Color(0xFF7E7A70);
  static Color faint = const Color(0xFFA9A499);
  static Color line = const Color(0xFFE3DDD1);
  static Color lineStrong = const Color(0xFFD3CCBE);
  static Color expense = const Color(0xFFC05135);
  static Color expenseSoft = const Color(0xFFF2E0DA);
  static Color income = const Color(0xFF3E7864);
  static Color incomeSoft = const Color(0xFFDDEAE4);
  static Color accent = const Color(0xFF25473F);
  static Color accentSoft = const Color(0xFFE2E9E4);
  static Color gold = const Color(0xFFB08B52);
  static Color panel = const Color(0xFF232320);
  static Color onPanel = const Color(0xFFF7F2E7);
  static Color input = const Color(0xFFF8F5EE);

  static void apply(Brightness brightness) {
    _brightness = brightness;
    if (brightness == Brightness.dark) {
      paper = const Color(0xFF121210);
      paperDeep = const Color(0xFF1B1A17);
      card = const Color(0xFF201E1A);
      ink = const Color(0xFFF4F1EA);
      muted = const Color(0xFFB6B0A4);
      faint = const Color(0xFF89847A);
      line = const Color(0xFF35312B);
      lineStrong = const Color(0xFF4B463D);
      expense = const Color(0xFFE18A6B);
      expenseSoft = const Color(0xFF3A2620);
      income = const Color(0xFF8DB9A2);
      incomeSoft = const Color(0xFF20342A);
      accent = const Color(0xFFD9D3C4);
      accentSoft = const Color(0xFF2E2A24);
      gold = const Color(0xFFD0AE72);
      panel = const Color(0xFF2A2722);
      onPanel = const Color(0xFFF7F2E7);
      input = const Color(0xFF26231E);
    } else {
      paper = const Color(0xFFF4F1EA);
      paperDeep = const Color(0xFFECE7DD);
      card = const Color(0xFFFFFCF6);
      ink = const Color(0xFF232320);
      muted = const Color(0xFF7E7A70);
      faint = const Color(0xFFA9A499);
      line = const Color(0xFFE3DDD1);
      lineStrong = const Color(0xFFD3CCBE);
      expense = const Color(0xFFC05135);
      expenseSoft = const Color(0xFFF2E0DA);
      income = const Color(0xFF3E7864);
      incomeSoft = const Color(0xFFDDEAE4);
      accent = const Color(0xFF25473F);
      accentSoft = const Color(0xFFE2E9E4);
      gold = const Color(0xFFB08B52);
      panel = const Color(0xFF232320);
      onPanel = const Color(0xFFF7F2E7);
      input = const Color(0xFFF8F5EE);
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
        onError: AppColors.onPanel,
        outline: AppColors.lineStrong,
        outlineVariant: AppColors.line,
        surfaceContainerHighest: AppColors.paperDeep,
      ),
    );

    final textTheme = base.textTheme
        .copyWith(
          displayLarge: TextStyle(
            fontSize: 56,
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
            fontSize: 13.5,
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
            fontSize: 11,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.8,
            color: AppColors.muted,
          ),
        )
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);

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
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppColors.accent, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: AppColors.expense),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.panel,
          foregroundColor: AppColors.onPanel,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.ink,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: AppColors.ink,
          highlightColor: AppColors.paperDeep,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.panel,
        contentTextStyle: TextStyle(color: AppColors.onPanel, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        actionTextColor: AppColors.onPanel,
        insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: AppColors.ink.withValues(alpha: 0.35),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        headerBackgroundColor: AppColors.paperDeep,
        headerForegroundColor: AppColors.ink,
        dayShape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        todayForegroundColor: WidgetStatePropertyAll(AppColors.expense),
        todayBorder: BorderSide(color: AppColors.expense),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.accentSoft,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 11,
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
