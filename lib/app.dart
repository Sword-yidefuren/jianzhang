import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'state/ledger_controller.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

class JianzhangApp extends StatefulWidget {
  const JianzhangApp({super.key, required this.controller});

  final LedgerController controller;

  @override
  State<JianzhangApp> createState() => _JianzhangAppState();
}

class _JianzhangAppState extends State<JianzhangApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.controller.handleAppResumed();
    }
  }

  ThemeMode get _themeMode {
    return switch (widget.controller.themeMode) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      _ => ThemeMode.system,
    };
  }

  Brightness _effectiveBrightness(BuildContext context) {
    if (widget.controller.themeMode == 'dark') return Brightness.dark;
    if (widget.controller.themeMode == 'light') return Brightness.light;
    return MediaQuery.maybePlatformBrightnessOf(context) ??
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final brightness = _effectiveBrightness(context);
        final themeColorId = widget.controller.themeColorId;
        final customSeed = widget.controller.customThemeSeed;
        AppColors.apply(
          brightness,
          themeId: themeColorId,
          customSeed: customSeed,
        );
        final dark = brightness == Brightness.dark;
        SystemChrome.setSystemUIOverlayStyle(
          SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            statusBarBrightness: dark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: AppColors.card,
            systemNavigationBarIconBrightness: dark
                ? Brightness.light
                : Brightness.dark,
          ),
        );
        return MaterialApp(
          title: '简账',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.current(
            Brightness.light,
            themeId: themeColorId,
            customSeed: customSeed,
          ),
          darkTheme: AppTheme.current(
            Brightness.dark,
            themeId: themeColorId,
            customSeed: customSeed,
          ),
          themeMode: _themeMode,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: AppShell(controller: widget.controller),
        );
      },
    );
  }
}
