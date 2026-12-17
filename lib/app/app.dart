import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../features/home/screens/home_page.dart';
import '../features/onboarding/screens/language_selection_page.dart';
import '../features/projects/application/saf_project_controller.dart';
import '../l10n/generated/app_localizations.dart';
import 'app_theme.dart';
import 'locale_controller.dart';

class MobIDEApp extends StatefulWidget {
  const MobIDEApp({super.key});

  @override
  State<MobIDEApp> createState() => _MobIDEAppState();
}

class _MobIDEAppState extends State<MobIDEApp> {
  late final LocaleController _localeController;
  late final SafProjectController _projectController;

  @override
  void initState() {
    super.initState();

    _localeController = LocaleController();
    _projectController = SafProjectController();
    unawaited(_localeController.initialize());
    unawaited(_projectController.initialize());
  }

  @override
  void dispose() {
    _localeController.dispose();
    _projectController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _localeController,
      builder: (context, child) {
        final bool isInitialized =
            _localeController.isInitialized;

        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'MobIDE',
          theme: AppTheme.dark,
          locale: isInitialized
              ? _localeController.locale
              : LocaleController.defaultLocale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: !isInitialized
              ? const _StartupScreen()
              : _localeController.hasCompletedLanguageSelection
                  ? HomePage(
                      controller: _localeController,
                      projectController: _projectController,
                    )
                  : LanguageSelectionPage(
                      controller: _localeController,
                    ),
        );
      },
    );
  }
}

class _StartupScreen extends StatelessWidget {
  const _StartupScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFF111A27),
      body: Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}
