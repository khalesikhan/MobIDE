import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../features/home/screens/home_page.dart';
import '../features/onboarding/screens/language_selection_page.dart';
import '../features/projects/application/saf_project_controller.dart';
import '../features/projects/application/flutter_project_installation_coordinator.dart';
import '../features/projects/data/asset_flutter_template_source.dart';
import '../features/projects/data/flutter_template_archive_validator.dart';
import '../features/projects/data/flutter_template_extractor.dart';
import '../features/projects/data/saf_project_repository.dart';
import '../features/projects/data/saf_template_writer.dart';
import '../features/projects/data/saf_workspace_gateway.dart';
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
    final gateway = PluginSafWorkspaceGateway();
    final repository = SafProjectRepository(gateway: gateway);
    final writer = GatewaySafTemplateWriter(
      workspaceGateway: gateway,
      fileManagerGateway: gateway,
    );
    final extractor = FlutterTemplateExtractor(writer: writer);
    final installer = FlutterProjectInstallationCoordinator(
      templateSource: AssetFlutterTemplateSource(),
      templateValidator: const FlutterTemplateArchiveValidator(),
      extractor: extractor,
      workspaceGateway: gateway,
      fileManagerGateway: gateway,
      registerRecentProject: repository.registerRecentProject,
    );

    _projectController = SafProjectController(
      repository: repository,
      installer: installer,
    );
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
            ...GlobalMaterialLocalizations.delegates,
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
