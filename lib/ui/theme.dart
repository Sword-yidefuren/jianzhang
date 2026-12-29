import 'package:flutter/material.dart';

class AppThemePreset {
  const AppThemePreset({
    required this.id,
    required this.name,
    required this.tagline,
    required this.swatchLight,
    required this.swatchDark,
    required this.light,
    required this.dark,
  });

  final String id;
  final String name;
  final String tagline;
  final Color swatchLight;
  final Color swatchDark;
  final AppPalette light;
  final AppPalette dark;
}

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

  /// 根据用户自选种子色，推导整套克制的纸墨浅/深色盘，保持高对比度且避免荧光刺眼。
  static AppPalette fromSeed(Brightness brightness, Color seed) {
    final hsl = HSLColor.fromColor(seed);
    final hue = hsl.hue;
    final sat = hsl.saturation.clamp(0.16, 0.62);

    Color hslColor(double h, double s, double l) =>
        HSLColor.fromAHSL(1.0, h % 360, s.clamp(0.0, 1.0), l.clamp(0.0, 1.0))
            .toColor();

    if (brightness == Brightness.dark) {
      final bgSat = (sat * 0.34).clamp(0.06, 0.22);
      final accentSat = (sat * 0.72).clamp(0.20, 0.56);
      final paper = hslColor(hue, bgSat, 0.105);
      final paperDeep = hslColor(hue, bgSat * 1.1, 0.145);
      final card = hslColor(hue, bgSat * 1.08, 0.148);
      final ink = hslColor(hue, bgSat * 0.6, 0.935);
      final muted = hslColor(hue, bgSat * 0.55, 0.68);
      final faint = hslColor(hue, bgSat * 0.5, 0.58);
      final line = hslColor(hue, bgSat * 0.9, 0.23);
      final lineStrong = hslColor(hue, bgSat * 0.85, 0.44);
      final accent = hslColor(hue, accentSat, 0.74);
      final accentSoft = hslColor(hue, accentSat * 0.55, 0.21);
      final onPanel = hslColor(hue, accentSat * 0.6, 0.11);
      return AppPalette._(
        isDark: true,
        paper: paper,
        paperDeep: paperDeep,
        card: card,
        ink: ink,
        muted: muted,
        faint: faint,
        line: line,
        lineStrong: lineStrong,
        expense: const Color(0xFFE39B95),
        expenseSoft: const Color(0xFF382927),
        income: const Color(0xFF8EC3A8),
        incomeSoft: const Color(0xFF23382D),
        accent: accent,
        accentSoft: accentSoft,
        gold: const Color(0xFFD66B61),
        panel: accent,
        onPanel: onPanel,
        input: paperDeep,
      );
    }

    final bgSat = (sat * 0.38).clamp(0.08, 0.28);
    final accentSat = (sat * 0.82).clamp(0.24, 0.62);
    final paper = hslColor(hue, bgSat, 0.955);
    final paperDeep = hslColor(hue, bgSat * 1.15, 0.91);
    final card = hslColor(hue, bgSat * 0.65, 0.978);
    final ink = hslColor(hue, bgSat * 1.2, 0.145);
    final muted = hslColor(hue, bgSat * 0.75, 0.39);
    final faint = hslColor(hue, bgSat * 0.65, 0.46);
    final line = hslColor(hue, bgSat * 0.9, 0.86);
    final lineStrong = hslColor(hue, bgSat * 0.75, 0.56);
    final accent = hslColor(hue, accentSat, 0.28);
    final accentSoft = hslColor(hue, accentSat * 0.58, 0.89);
    final onPanel = hslColor(hue, bgSat * 0.5, 0.97);
    return AppPalette._(
      isDark: false,
      paper: paper,
      paperDeep: paperDeep,
      card: card,
      ink: ink,
      muted: muted,
      faint: faint,
      line: line,
      lineStrong: lineStrong,
      expense: const Color(0xFFA33B39),
      expenseSoft: const Color(0xFFF0E0DC),
      income: const Color(0xFF28614F),
      incomeSoft: const Color(0xFFE0EAE2),
      accent: accent,
      accentSoft: accentSoft,
      gold: const Color(0xFFA83228),
      panel: accent,
      onPanel: onPanel,
      input: paper,
    );
  }

  static AppPalette resolve(
    Brightness brightness, {
    String themeId = 'ink',
    int? customSeed,
  }) {
    if (themeId == 'custom' && customSeed != null) {
      return fromSeed(brightness, Color(customSeed));
    }
    final preset = appThemePresetById(themeId);
    return brightness == Brightness.dark ? preset.dark : preset.light;
  }
}

const appThemePresets = <AppThemePreset>[
  AppThemePreset(
    id: 'ink',
    name: '素纸墨韵',
    tagline: '暖素纸与沉墨，默认质感',
    swatchLight: Color(0xFF242924),
    swatchDark: Color(0xFFE6E3D8),
    light: AppPalette.light,
    dark: AppPalette.dark,
  ),
  AppThemePreset(
    id: 'pine',
    name: '松烟青',
    tagline: '淡青宣纸与深松墨',
    swatchLight: Color(0xFF234B3E),
    swatchDark: Color(0xFF8EC4AC),
    light: AppPalette._(
      isDark: false,
      paper: Color(0xFFEFF4F0),
      paperDeep: Color(0xFFE3ECE5),
      card: Color(0xFFF7FAF7),
      ink: Color(0xFF1C2922),
      muted: Color(0xFF55665D),
      faint: Color(0xFF66766D),
      line: Color(0xFFD2DED6),
      lineStrong: Color(0xFF7E9488),
      expense: Color(0xFFA33B39),
      expenseSoft: Color(0xFFF0E0DC),
      income: Color(0xFF28614F),
      incomeSoft: Color(0xFFE0EAE2),
      accent: Color(0xFF234B3E),
      accentSoft: Color(0xFFDCE9E1),
      gold: Color(0xFFA83228),
      panel: Color(0xFF234B3E),
      onPanel: Color(0xFFF4F8F5),
      input: Color(0xFFEFF4F0),
    ),
    dark: AppPalette._(
      isDark: true,
      paper: Color(0xFF131D19),
      paperDeep: Color(0xFF1B2823),
      card: Color(0xFF1B2823),
      ink: Color(0xFFEEF4F0),
      muted: Color(0xFF9FB3A8),
      faint: Color(0xFF83998E),
      line: Color(0xFF2B3C35),
      lineStrong: Color(0xFF5F7A6E),
      expense: Color(0xFFE39B95),
      expenseSoft: Color(0xFF382927),
      income: Color(0xFF8EC3A8),
      incomeSoft: Color(0xFF23382D),
      accent: Color(0xFF8EC4AC),
      accentSoft: Color(0xFF22362E),
      gold: Color(0xFFD66B61),
      panel: Color(0xFF8EC4AC),
      onPanel: Color(0xFF11201A),
      input: Color(0xFF1B2823),
    ),
  ),
  AppThemePreset(
    id: 'indigo',
    name: '靛蓝砚',
    tagline: '晴岚纸底与沉靛蓝',
    swatchLight: Color(0xFF2B4670),
    swatchDark: Color(0xFF9AB8E8),
    light: AppPalette._(
      isDark: false,
      paper: Color(0xFFEFF2F7),
      paperDeep: Color(0xFFE3E9F2),
      card: Color(0xFFF8FAFC),
      ink: Color(0xFF1C2331),
      muted: Color(0xFF556074),
      faint: Color(0xFF677387),
      line: Color(0xFFD4DCE8),
      lineStrong: Color(0xFF808FA8),
      expense: Color(0xFFA33B39),
      expenseSoft: Color(0xFFF0E0DC),
      income: Color(0xFF28614F),
      incomeSoft: Color(0xFFE0EAE2),
      accent: Color(0xFF2B4670),
      accentSoft: Color(0xFFDDE6F2),
      gold: Color(0xFFA83228),
      panel: Color(0xFF2B4670),
      onPanel: Color(0xFFF5F8FC),
      input: Color(0xFFEFF2F7),
    ),
    dark: AppPalette._(
      isDark: true,
      paper: Color(0xFF141923),
      paperDeep: Color(0xFF1D2432),
      card: Color(0xFF1D2432),
      ink: Color(0xFFEEF1F7),
      muted: Color(0xFFA2ADC2),
      faint: Color(0xFF8592A8),
      line: Color(0xFF2D3649),
      lineStrong: Color(0xFF60718F),
      expense: Color(0xFFE39B95),
      expenseSoft: Color(0xFF382927),
      income: Color(0xFF8EC3A8),
      incomeSoft: Color(0xFF23382D),
      accent: Color(0xFF9AB8E8),
      accentSoft: Color(0xFF243045),
      gold: Color(0xFFD66B61),
      panel: Color(0xFF9AB8E8),
      onPanel: Color(0xFF111824),
      input: Color(0xFF1D2432),
    ),
  ),
  AppThemePreset(
    id: 'amber',
    name: '暖陶茶',
    tagline: '温润暖宣与焙茶棕',
    swatchLight: Color(0xFF7B4B2A),
    swatchDark: Color(0xFFE4B382),
    light: AppPalette._(
      isDark: false,
      paper: Color(0xFFF7F1E8),
      paperDeep: Color(0xFFEDE3D5),
      card: Color(0xFFFCF8F2),
      ink: Color(0xFF2B2118),
      muted: Color(0xFF6E5D4F),
      faint: Color(0xFF806F60),
      line: Color(0xFFE2D5C4),
      lineStrong: Color(0xFFA18D78),
      expense: Color(0xFFA33B39),
      expenseSoft: Color(0xFFF0E0DC),
      income: Color(0xFF28614F),
      incomeSoft: Color(0xFFE0EAE2),
      accent: Color(0xFF7B4B2A),
      accentSoft: Color(0xFFEFE1D0),
      gold: Color(0xFFA83228),
      panel: Color(0xFF7B4B2A),
      onPanel: Color(0xFFFAF5EE),
      input: Color(0xFFF7F1E8),
    ),
    dark: AppPalette._(
      isDark: true,
      paper: Color(0xFF1E1814),
      paperDeep: Color(0xFF29211B),
      card: Color(0xFF29211B),
      ink: Color(0xFFF5EFE7),
      muted: Color(0xFFB8A99A),
      faint: Color(0xFF9B8C7E),
      line: Color(0xFF3E332B),
      lineStrong: Color(0xFF7E6A5B),
      expense: Color(0xFFE39B95),
      expenseSoft: Color(0xFF382927),
      income: Color(0xFF8EC3A8),
      incomeSoft: Color(0xFF23382D),
      accent: Color(0xFFE4B382),
      accentSoft: Color(0xFF382B21),
      gold: Color(0xFFD66B61),
      panel: Color(0xFFE4B382),
      onPanel: Color(0xFF211710),
      input: Color(0xFF29211B),
    ),
  ),
  AppThemePreset(
    id: 'berry',
    name: '暮霞梅',
    tagline: '藕荷浅纸与烟梅绛',
    swatchLight: Color(0xFF7E3B4E),
    swatchDark: Color(0xFFE3A3B5),
    light: AppPalette._(
      isDark: false,
      paper: Color(0xFFF7EFF1),
      paperDeep: Color(0xFFEDE0E4),
      card: Color(0xFFFCF7F8),
      ink: Color(0xFF2B1D22),
      muted: Color(0xFF6E5961),
      faint: Color(0xFF806B73),
      line: Color(0xFFE2CFD5),
      lineStrong: Color(0xFFA1838D),
      expense: Color(0xFFA33B39),
      expenseSoft: Color(0xFFF0E0DC),
      income: Color(0xFF28614F),
      incomeSoft: Color(0xFFE0EAE2),
      accent: Color(0xFF7E3B4E),
      accentSoft: Color(0xFFF0DDE3),
      gold: Color(0xFFA83228),
      panel: Color(0xFF7E3B4E),
      onPanel: Color(0xFFFAF4F6),
      input: Color(0xFFF7EFF1),
    ),
    dark: AppPalette._(
      isDark: true,
      paper: Color(0xFF1F161A),
      paperDeep: Color(0xFF2A1F24),
      card: Color(0xFF2A1F24),
      ink: Color(0xFFF5EDF0),
      muted: Color(0xFFBCA6AE),
      faint: Color(0xFF9F8891),
      line: Color(0xFF403037),
      lineStrong: Color(0xFF826672),
      expense: Color(0xFFE39B95),
      expenseSoft: Color(0xFF382927),
      income: Color(0xFF8EC3A8),
      incomeSoft: Color(0xFF23382D),
      accent: Color(0xFFE3A3B5),
      accentSoft: Color(0xFF3B2830),
      gold: Color(0xFFD66B61),
      panel: Color(0xFFE3A3B5),
      onPanel: Color(0xFF221419),
      input: Color(0xFF2A1F24),
    ),
  ),
  AppThemePreset(
    id: 'sage',
    name: '苔藓橄榄',
    tagline: '淡苔纸底与橄榄绿',
    swatchLight: Color(0xFF4B5D32),
    swatchDark: Color(0xFFB5C98E),
    light: AppPalette._(
      isDark: false,
      paper: Color(0xFFF2F4EC),
      paperDeep: Color(0xFFE6EAE0),
      card: Color(0xFFF9FAF4),
      ink: Color(0xFF22281C),
      muted: Color(0xFF5D6652),
      faint: Color(0xFF6E7763),
      line: Color(0xFFD8DDD0),
      lineStrong: Color(0xFF87927A),
      expense: Color(0xFFA33B39),
      expenseSoft: Color(0xFFF0E0DC),
      income: Color(0xFF28614F),
      incomeSoft: Color(0xFFE0EAE2),
      accent: Color(0xFF4B5D32),
      accentSoft: Color(0xFFE3E9D6),
      gold: Color(0xFFA83228),
      panel: Color(0xFF4B5D32),
      onPanel: Color(0xFFF6F8F1),
      input: Color(0xFFF2F4EC),
    ),
    dark: AppPalette._(
      isDark: true,
      paper: Color(0xFF171B13),
      paperDeep: Color(0xFF21271C),
      card: Color(0xFF21271C),
      ink: Color(0xFFF0F2EA),
      muted: Color(0xFFAAB29E),
      faint: Color(0xFF8E9782),
      line: Color(0xFF333B2C),
      lineStrong: Color(0xFF6C785F),
      expense: Color(0xFFE39B95),
      expenseSoft: Color(0xFF382927),
      income: Color(0xFF8EC3A8),
      incomeSoft: Color(0xFF23382D),
      accent: Color(0xFFB5C98E),
      accentSoft: Color(0xFF2D3624),
      gold: Color(0xFFD66B61),
      panel: Color(0xFFB5C98E),
      onPanel: Color(0xFF171D11),
      input: Color(0xFF21271C),
    ),
  ),
  AppThemePreset(
    id: 'plum',
    name: '紫藤暮灰',
    tagline: '浅烟灰紫与暮藤墨',
    swatchLight: Color(0xFF53436E),
    swatchDark: Color(0xFFBEB0DC),
    light: AppPalette._(
      isDark: false,
      paper: Color(0xFFF3F1F7),
      paperDeep: Color(0xFFE7E3EF),
      card: Color(0xFFFAF9FC),
      ink: Color(0xFF231E2C),
      muted: Color(0xFF615A70),
      faint: Color(0xFF726B82),
      line: Color(0xFFDAD5E4),
      lineStrong: Color(0xFF8C839E),
      expense: Color(0xFFA33B39),
      expenseSoft: Color(0xFFF0E0DC),
      income: Color(0xFF28614F),
      incomeSoft: Color(0xFFE0EAE2),
      accent: Color(0xFF53436E),
      accentSoft: Color(0xFFE5E0EE),
      gold: Color(0xFFA83228),
      panel: Color(0xFF53436E),
      onPanel: Color(0xFFF7F5FA),
      input: Color(0xFFF3F1F7),
    ),
    dark: AppPalette._(
      isDark: true,
      paper: Color(0xFF191720),
      paperDeep: Color(0xFF23202D),
      card: Color(0xFF23202D),
      ink: Color(0xFFF1EFF6),
      muted: Color(0xFFACA6BC),
      faint: Color(0xFF9089A1),
      line: Color(0xFF363145),
      lineStrong: Color(0xFF6E6586),
      expense: Color(0xFFE39B95),
      expenseSoft: Color(0xFF382927),
      income: Color(0xFF8EC3A8),
      incomeSoft: Color(0xFF23382D),
      accent: Color(0xFFBEB0DC),
      accentSoft: Color(0xFF302B3F),
      gold: Color(0xFFD66B61),
      panel: Color(0xFFBEB0DC),
      onPanel: Color(0xFF191523),
      input: Color(0xFF23202D),
    ),
  ),
];

AppThemePreset appThemePresetById(String id) {
  return appThemePresets.firstWhere(
    (preset) => preset.id == id,
    orElse: () => appThemePresets.first,
  );
}

String themeColorDisplayName(String themeId) {
  if (themeId == 'custom') return '自定义配色';
  return appThemePresetById(themeId).name;
}

class AppColors {
  const AppColors._();

  static Brightness _brightness = Brightness.light;
  static String _themeId = 'ink';
  static int? _customSeed;
  static bool get isDark => _brightness == Brightness.dark;
  static String get themeId => _themeId;
  static int? get customSeed => _customSeed;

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

  static void apply(
    Brightness brightness, {
    String themeId = 'ink',
    int? customSeed,
  }) {
    _brightness = brightness;
    _themeId = themeId;
    _customSeed = customSeed;
    final palette = AppPalette.resolve(
      brightness,
      themeId: themeId,
      customSeed: customSeed,
    );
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

  static ThemeData current(
    Brightness brightness, {
    String themeId = 'ink',
    int? customSeed,
  }) {
    final palette = AppPalette.resolve(
      brightness,
      themeId: themeId,
      customSeed: customSeed,
    );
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
