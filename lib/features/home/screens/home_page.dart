import 'package:material_ui/material_ui.dart';

import '../../../app/locale_controller.dart';
import '../../../core/constants/app_colors.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/language_card.dart';
import '../../editor/screens/editor_page.dart';
import '../../editor/utils/project_file_support.dart';
import '../../projects/application/saf_project_controller.dart';
import '../../projects/data/saf_workspace_gateway.dart';
import '../../projects/application/saf_project_session.dart';
import '../../projects/data/saf_project_repository.dart';
import '../../projects/domain/flutter_project_installation.dart';
import '../../projects/domain/dart_package_name_validator.dart';
import '../../projects/domain/project_metadata_validator.dart';
import '../../projects/screens/platform_selection_page.dart';
import '../../settings/screens/settings_page.dart';

String _formatProgressPercent(double progress, bool isPersian) {
  final value = (progress * 100).round().toString();
  if (!isPersian) return '$value%';

  final localized = StringBuffer();
  for (final codeUnit in value.codeUnits) {
    if (codeUnit >= 48 && codeUnit <= 57) {
      localized.writeCharCode(0x06F0 + codeUnit - 48);
    } else {
      localized.writeCharCode(codeUnit);
    }
  }
  return '${localized.toString()}٪';
}

class HomePage extends StatelessWidget {
  final LocaleController controller;
  final SafProjectController projectController;

  const HomePage({
    super.key,
    required this.controller,
    required this.projectController,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bool isPersian =
        Localizations.localeOf(context).languageCode == 'fa';

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: AppBar(
            automaticallyImplyLeading: false,
            titleSpacing: 0,
            backgroundColor: AppColors.background,
            elevation: 0,
            title: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Image.asset(
                    'assets/images/mobide_logo.png',
                    width: 34,
                    height: 34,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(width: 10),
                  const Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Mob',
                          style: TextStyle(color: Colors.white),
                        ),
                        TextSpan(
                          text: 'IDE',
                          style: TextStyle(color: AppColors.orange),
                        ),
                      ],
                    ),
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: () {},
                    icon: const Icon(
                      Icons.notifications_none_rounded,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.settingsTitle,
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SettingsPage(
                            controller: controller,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(
            20,
            12,
            20,
            30,
          ),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      children: isPersian
                          ? [
                              _environmentIcon(),
                              const Spacer(),
                              _environmentTitle(l10n),
                            ]
                          : [
                              _environmentTitle(l10n),
                              const Spacer(),
                              _environmentIcon(),
                            ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    l10n.homeDescription,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 14,
                      height: 1.8,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: ElevatedButton.icon(
                        onPressed: () => _enterIde(context),
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: Directionality(
                          textDirection:
                              Localizations.localeOf(context).languageCode == 'fa'
                                  ? TextDirection.rtl
                                  : TextDirection.ltr,
                          child: Text(
                            l10n.enterIde,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.orange,
                          foregroundColor: const Color(0xFF20232A),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: isPersian
                    ? [
                        _newProjectButton(context, l10n),
                        _recentProjectsTitle(l10n),
                      ]
                    : [
                        _recentProjectsTitle(l10n),
                        _newProjectButton(context, l10n),
                      ],
              ),
            ),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: projectController,
              builder: (context, _) {
                final projects = projectController.recentProjects;
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.panel,
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: projectController.isLoading
                      ? const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : projects.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                children: [
                                  const Icon(
                                    Icons.folder_open_rounded,
                                    size: 43,
                                    color: AppColors.muted,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    l10n.noProjects,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    l10n.createFirstProject,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Column(
                              children: [
                                for (final project in projects)
                                  ListTile(
                                    leading: const Icon(
                                      Icons.folder_rounded,
                                      color: AppColors.orange,
                                    ),
                                    title: Text(
                                      project.displayName,
                                      textDirection: isPersian
                                          ? TextDirection.rtl
                                          : TextDirection.ltr,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      project.hasAccess
                                          ? project.uri
                                          : 'Access unavailable',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                    trailing: PopupMenuButton<String>(
                                      tooltip: l10n.projectActions,
                                      icon: const Icon(Icons.more_vert_rounded),
                                      onSelected: (action) {
                                        _handleProjectAction(
                                          context,
                                          project,
                                          action,
                                        );
                                      },
                                      itemBuilder: (menuContext) => [
                                        PopupMenuItem<String>(
                                          value: 'edit',
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.edit_outlined,
                                                size: 19,
                                              ),
                                              const SizedBox(width: 10),
                                              Text(l10n.projectMenuEditInfo),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem<String>(
                                          value: 'rename',
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.drive_file_rename_outline,
                                                size: 19,
                                              ),
                                              const SizedBox(width: 10),
                                              Text(l10n.projectMenuRename),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem<String>(
                                          value: 'remove_recent',
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.remove_circle_outline,
                                                size: 19,
                                              ),
                                              const SizedBox(width: 10),
                                              Text(l10n.projectMenuRemoveRecent),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem<String>(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.delete_outline_rounded,
                                                size: 19,
                                                color: Color(0xFFFF7547),
                                              ),
                                              const SizedBox(width: 10),
                                              Text(l10n.projectMenuDelete),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    onTap: project.hasAccess
                                        ? () => _openProject(context, project)
                                        : null,
                                  ),
                              ],
                            ),
                );
              },
            ),
            const SizedBox(height: 28),
            Align(
              alignment: isPersian
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Text(
                l10n.programmingLanguages,
                textAlign: isPersian
                    ? TextAlign.end
                    : TextAlign.start,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Row(
              children: [
                Expanded(
                  child: LanguageCard(
                    name: 'Python',
                    extension: '.py',
                    icon: Icons.code,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: LanguageCard(
                    name: 'Dart',
                    extension: '.dart',
                    icon: Icons.flutter_dash,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Row(
              children: [
                Expanded(
                  child: LanguageCard(
                    name: 'C#',
                    extension: '.cs',
                    icon: Icons.tag,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: LanguageCard(
                    name: 'Swift',
                    extension: '.swift',
                    icon: Icons.bolt,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Row(
              children: [
                Expanded(
                  child: LanguageCard(
                    name: 'HTML',
                    extension: '.html',
                    icon: Icons.html_rounded,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: LanguageCard(
                    name: 'CSS',
                    extension: '.css',
                    icon: Icons.palette_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Row(
              children: [
                Expanded(
                  child: LanguageCard(
                    name: 'JavaScript',
                    extension: '.js',
                    icon: Icons.javascript_rounded,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: LanguageCard(
                    name: 'Kotlin',
                    extension: '.kt',
                    icon: Icons.code,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static Widget _environmentIcon() {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: AppColors.orange.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(15),
      ),
      child: const Icon(
        Icons.terminal_rounded,
        color: AppColors.orange,
        size: 29,
      ),
    );
  }

  static Widget _environmentTitle(AppLocalizations l10n) {
    return Text(
      l10n.programmingEnvironment,
      style: const TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  static Widget _recentProjectsTitle(AppLocalizations l10n) {
    return Text(
      l10n.recentProjects,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _newProjectButton(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    return TextButton.icon(
      onPressed: () async {
        final platform =
            await Navigator.of(context).push<DevelopmentPlatform>(
          MaterialPageRoute<DevelopmentPlatform>(
            builder: (_) => const PlatformSelectionPage(),
          ),
        );
        if (platform == DevelopmentPlatform.flutter && context.mounted) {
          await _startNewProject(context);
        }
      },
      icon: const Icon(Icons.add, color: AppColors.orange),
      label: Text(
        l10n.newProject,
        style: const TextStyle(color: AppColors.orange),
      ),
    );
  }


  Future<void> _startNewProject(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final displayNameController =
        TextEditingController(text: 'My Name App');
    final directoryNameController =
        TextEditingController(text: 'my_name_app');
    final packageNameController =
        TextEditingController(text: 'my_name_app');
    final dartPackageNameController =
        TextEditingController(text: 'my_name_app');
    final organizationController =
        TextEditingController(text: 'com.example');

    var directoryNameEdited = false;
    var packageNameEdited = false;
    var dartPackageNameEdited = false;
    SafWorkspaceEntry? selectedLocation;
    ProjectInstallResult? result;

    String installErrorMessage(ProjectInstallError error) {
      return switch (error) {
        ProjectInstallError.invalidMetadata => l10n.invalidProjectMetadata,
        ProjectInstallError.templateUnavailable =>
          l10n.installTemplateUnavailable,
        ProjectInstallError.invalidTemplate => l10n.installInvalidTemplate,
        ProjectInstallError.destinationUnavailable =>
          l10n.installDestinationUnavailable,
        ProjectInstallError.destinationConflict =>
          l10n.installDestinationConflict,
        ProjectInstallError.storageFailure => l10n.installStorageFailure,
        ProjectInstallError.verificationFailed =>
          l10n.installVerificationFailed,
        ProjectInstallError.recentRegistrationFailed =>
          l10n.installRecentRegistrationFailed,
        ProjectInstallError.cancelled => l10n.installCancelled,
        ProjectInstallError.unknown => l10n.installUnknownError,
      };
    }

    try {
      result = await showDialog<ProjectInstallResult>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          var attemptedContinue = false;
          var isInstalling = false;
          var progress = 0.0;
          String? installError;

          return StatefulBuilder(
            builder: (context, setDialogState) {
              final organization =
                  organizationController.text.trim().isEmpty
                      ? 'com.example'
                      : organizationController.text.trim();

              final metadata = ProjectMetadata(
                displayName: displayNameController.text.trim(),
                directoryName: directoryNameController.text.trim(),
                packageName: packageNameController.text.trim(),
                organization: organization,
                dartPackageName: dartPackageNameController.text.trim(),
              );

              final validation = const ProjectMetadataValidator()
                  .validateForCreation(metadata);

              Future<void> startInstallation() async {
                if (!validation.isValid) {
                  setDialogState(() {
                    attemptedContinue = true;
                    installError = null;
                  });
                  return;
                }

                final location = selectedLocation;
                if (location == null || isInstalling) return;

                setDialogState(() {
                  isInstalling = true;
                  progress = 0;
                  installError = null;
                });

                final installResult =
                    await projectController.installFlutterProject(
                  metadata: metadata,
                  destinationDirectoryUri: location.uri,
                  onProgress: (value) {
                    if (!dialogContext.mounted) return;
                    setDialogState(() {
                      progress = value.clamp(0.0, 1.0).toDouble();
                    });
                  },
                );

                if (!dialogContext.mounted) return;

                if (installResult == null || !installResult.isSuccess) {
                  final error =
                      installResult?.error ?? ProjectInstallError.unknown;

                  setDialogState(() {
                    isInstalling = false;
                    installError = installErrorMessage(error);
                  });
                  return;
                }

                Navigator.pop(dialogContext, installResult);
              }

              return AlertDialog(
                title: Text(l10n.newProject),
                content: SizedBox(
                  width: 420,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: displayNameController,
                          autofocus: true,
                          enabled: !isInstalling,
                          maxLength: 50,
                          textCapitalization: TextCapitalization.words,
                          textDirection: Localizations.localeOf(context)
                                      .languageCode ==
                                  'fa'
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: l10n.projectDisplayName,
                            hintText: l10n.enterProjectDisplayName,
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (value) {
                            if (!directoryNameEdited) {
                              directoryNameController.text =
                                  _suggestProjectDirectoryName(value);
                              directoryNameController.selection =
                                  TextSelection.collapsed(
                                offset: directoryNameController.text.length,
                              );
                            }
                            if (!packageNameEdited) {
                              packageNameController.text =
                                  _suggestProjectDirectoryName(value);
                              packageNameController.selection =
                                  TextSelection.collapsed(
                                offset: packageNameController.text.length,
                              );
                            }
                            if (!dartPackageNameEdited) {
                              dartPackageNameController.text =
                                  _suggestProjectDirectoryName(value);
                              dartPackageNameController.selection =
                                  TextSelection.collapsed(
                                offset: dartPackageNameController.text.length,
                              );
                            }
                            setDialogState(() { installError = null; });
                          },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: directoryNameController,
                          textDirection: TextDirection.ltr,
                          enabled: !isInstalling,
                          maxLength: 50,
                          decoration: InputDecoration(
                            labelText: l10n.projectDirectoryName,
                            hintText: l10n.enterProjectDirectoryName,
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) {
                            directoryNameEdited = true;
                            setDialogState(() { installError = null; });
                          },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: organizationController,
                          textDirection: TextDirection.ltr,
                          enabled: !isInstalling,
                          maxLength: 255,
                          decoration: InputDecoration(
                            labelText: l10n.organization,
                            hintText: l10n.organizationHint,
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) => setDialogState(() { installError = null; }),
                        ),
                        const SizedBox(height: 12),
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: const EdgeInsets.only(bottom: 8),
                          title: Text(l10n.advancedSettings),
                          children: [
                            TextField(
                              controller: packageNameController,
                              textDirection: TextDirection.ltr,
                              enabled: !isInstalling,
                              maxLength: 50,
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: InputDecoration(
                                labelText: l10n.packageName,
                                hintText: l10n.packageNameHint,
                                border: const OutlineInputBorder(),
                              ),
                              onChanged: (_) {
                                packageNameEdited = true;
                                setDialogState(() { installError = null; });
                              },
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: dartPackageNameController,
                              textDirection: TextDirection.ltr,
                              enabled: !isInstalling,
                              maxLength: 50,
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: InputDecoration(
                                labelText: l10n.dartPackageName,
                                hintText: l10n.dartPackageNameHint,
                                border: const OutlineInputBorder(),
                              ),
                              onChanged: (_) {
                                dartPackageNameEdited = true;
                                setDialogState(() { installError = null; });
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          l10n.projectLocation,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.panel,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  selectedLocation == null
                                      ? l10n.noFolderSelected
                                      : selectedLocation!.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: l10n.chooseFolder,
                              onPressed: isInstalling
                                  ? null
                                  : () async {
                                      final location =
                                          await projectController
                                              .pickProjectLocation();

                                      if (!dialogContext.mounted) return;

                                      if (location != null) {
                                        setDialogState(() {
                                          selectedLocation = location;
                        installError = null;
                                        });
                                      } else if (projectController
                                              .errorMessage !=
                                          null) {
                                        ScaffoldMessenger.of(dialogContext)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              projectController.errorMessage!,
                                            ),
                                          ),
                                        );
                                      }
                                    },
                              icon: const Icon(
                                Icons.more_horiz_rounded,
                                color: AppColors.orange,
                              ),
                            ),
                          ],
                        ),
                        if (selectedLocation != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            selectedLocation!.uri,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                        if (attemptedContinue && !validation.isValid) ...[
                          const SizedBox(height: 10),
                          Text(
                            l10n.invalidProjectMetadata,
                            style: const TextStyle(color: Colors.redAccent),
                          ),
                        ],
                        if (installError != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            installError!,
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                        if (isInstalling) ...[
                          const SizedBox(height: 18),
                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(
                              begin: 0,
                              end: progress,
                            ),
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeInOut,
                            builder: (context, animatedProgress, child) {
                              return LinearProgressIndicator(
                                value: animatedProgress,
                                color: AppColors.orange,
                                backgroundColor: AppColors.panel,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(8),
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _formatProgressPercent(
                              progress,
                              Localizations.localeOf(context).languageCode ==
                                  'fa',
                            ),
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              color: AppColors.orange,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: isInstalling
                        ? null
                        : () => Navigator.pop(dialogContext),
                    child: Text(l10n.cancel),
                  ),
                  FilledButton(
                    onPressed: selectedLocation == null || isInstalling
                        ? null
                        : startInstallation,
                    child: isInstalling
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.orange,
                            ),
                          )
                        : Text(l10n.continueLabel),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      displayNameController.dispose();
      directoryNameController.dispose();
      packageNameController.dispose();
      dartPackageNameController.dispose();
      organizationController.dispose();
    }

    if (!context.mounted || result == null || !result.isSuccess) return;

    final projectName = result.projectName;
    final projectUri = result.projectUri;

    if (projectName == null || projectUri == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.installUnknownError)),
      );
      return;
    }

    final project = SafProjectRecord(
      displayName: projectName,
      folderName: result.folderName ??
          projectUri.split('/').where((part) => part.isNotEmpty).last,
      organization: result.organization,
      packageName: result.packageName,
      uri: projectUri,
      lastOpenedAt: DateTime.now(),
      hasAccess: true,
    );

    if (result.mediaScanProtectionWarning) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.installMediaScanProtectionWarning),
        ),
      );
    }

    await _openCreatedProject(context, project);
  }

  Future<void> _openCreatedProject(
    BuildContext context,
    SafProjectRecord project,
  ) async {
    SafProjectSession? session;

    try {
      session = await projectController.openProject(project);
      const initialPath = 'lib/main.dart';
      final document = await session.openFile(initialPath);

      if (!context.mounted) return;

      final navigation = Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => EditorPage(
            session: session!,
            workspaceController: projectController,
            initialPath: initialPath,
            initialDocument: document,
          ),
        ),
      );

      await navigation;
    } catch (_) {
      if (context.mounted) {
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.installUnknownError)),
        );
      }
    } finally {
      if (session != null) {
        session.close(discardChanges: true);
      }
    }
  }

  void _enterIde(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditorPage(workspaceController: projectController),
      ),
    );
  }

  Future<void> _handleProjectAction(
    BuildContext context,
    SafProjectRecord project,
    String action,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    switch (action) {
      case 'edit':
        await _showProjectInfoDialog(context, project);
        break;
      case 'rename':
        if (!project.hasAccess) {
          _showProjectMessage(context, l10n.projectActionFailed);
          return;
        }
        await _showProjectFolderRenameDialog(context, project);
        break;
      case 'remove_recent':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(l10n.projectRemoveRecentTitle),
            content: Text(l10n.projectRemoveRecentMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(l10n.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(l10n.projectMenuRemoveRecent),
              ),
            ],
          ),
        );
        if (confirmed != true || !context.mounted) return;
        try {
          await projectController.removeRecentProject(project.uri);
          if (!context.mounted) return;
          _showProjectMessage(context, l10n.projectRemoveRecentSuccess);
        } catch (_) {
          if (!context.mounted) return;
          _showProjectMessage(context, l10n.projectActionFailed);
        }
        break;
      case 'delete':
        if (!project.hasAccess) {
          _showProjectMessage(context, l10n.projectActionFailed);
          return;
        }

        final result = await showDialog<ProjectDeletionResult?>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) {
            var isDeleting = false;
            var progress = 0.0;

            return StatefulBuilder(
              builder: (context, setDialogState) {
                return PopScope(
                  canPop: !isDeleting,
                  child: AlertDialog(
                    title: Text(l10n.projectDeleteConfirmTitle),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.projectDeleteConfirmMessage),
                        if (isDeleting) ...[
                          const SizedBox(height: 20),
                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(
                              begin: 0,
                              end: progress,
                            ),
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeInOut,
                            builder: (context, animatedProgress, child) {
                              return LinearProgressIndicator(
                                value: animatedProgress,
                                color: AppColors.orange,
                                backgroundColor: AppColors.panel,
                                minHeight: 6,
                                borderRadius: BorderRadius.circular(8),
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.center,
                            child: Text(
                              _formatProgressPercent(
                                progress,
                                Localizations.localeOf(context).languageCode ==
                                    'fa',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    actions: [
                      if (!isDeleting)
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: Text(l10n.cancel),
                        ),
                      TextButton(
                        onPressed: isDeleting
                            ? null
                            : () async {
                                setDialogState(() {
                                  isDeleting = true;
                                  progress = 0;
                                });

                                try {
                                  final deletionResult =
                                      await projectController.deleteProject(
                                    project.uri,
                                    onProgress: (value) {
                                      if (!dialogContext.mounted) return;
                                      setDialogState(() {
                                        progress = value
                                            .clamp(0.0, 1.0)
                                            .toDouble();
                                      });
                                    },
                                  );

                                  if (!dialogContext.mounted) return;
                                  Navigator.pop(
                                    dialogContext,
                                    deletionResult,
                                  );
                                } catch (_) {
                                  if (!dialogContext.mounted) return;
                                  Navigator.pop(dialogContext);

                                  if (context.mounted) {
                                    _showProjectMessage(
                                      context,
                                      l10n.projectActionFailed,
                                    );
                                  }
                                }
                              },
                        child: Text(
                          l10n.projectMenuDelete,
                          style: const TextStyle(
                            color: Color(0xFFFF7547),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );

        if (result == null || !context.mounted) return;

        _showProjectMessage(
          context,
          result == ProjectDeletionResult.deletedButRecentCleanupFailed
              ? l10n.projectDeleteCleanupFailed
              : l10n.projectDeleteSuccess,
        );
        break;
    }
  }

  Future<void> _showProjectInfoDialog(
    BuildContext context,
    SafProjectRecord project,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final displayNameController =
        TextEditingController(text: project.displayName);
    final organizationController =
        TextEditingController(text: project.organization ?? '');
    final packageNameController =
        TextEditingController(text: project.packageName ?? '');
    final dartPackageNameController = TextEditingController(
      text: project.technicalMetadata?.dartPackageName ?? '',
    );
    final folderNameController =
        TextEditingController(text: project.folderName);
    final packageIdController = TextEditingController(
      text: project.technicalMetadata?.androidApplicationId ?? '',
    );

    final technical = project.technicalMetadata;
    final currentPackageId = project.organization == null ||
            project.packageName == null
        ? null
        : '${project.organization}.${project.packageName}';
    final knownPlatformIds = [
      technical?.androidNamespace,
      technical?.androidApplicationId,
      technical?.kotlinPackage,
      technical?.iosBundleIdentifier,
      technical?.macosBundleIdentifier,
      technical?.linuxApplicationId,
    ].whereType<String>().toList();
    final expectedKotlinPath = currentPackageId == null
        ? null
        : 'android/app/src/main/kotlin/${currentPackageId.replaceAll('.', '/')}/MainActivity.kt';
    final hasAndroidIdentifiers = technical?.androidNamespace != null ||
        technical?.androidApplicationId != null;
    final canEditPlatformMetadata = currentPackageId != null &&
        knownPlatformIds.isNotEmpty &&
        knownPlatformIds.every((value) => value == currentPackageId) &&
        (!hasAndroidIdentifiers ||
            (technical?.androidNamespace == currentPackageId &&
                technical?.androidApplicationId == currentPackageId &&
                technical?.kotlinPackage == currentPackageId &&
                technical?.kotlinSourcePath == expectedKotlinPath));

    final result = await showDialog<ProjectMetadata>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(l10n.projectMenuEditInfo),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: displayNameController,
                    autofocus: true,
                    maxLength: 50,
                    textCapitalization: TextCapitalization.words,
                    textDirection: Localizations.localeOf(context)
                                .languageCode ==
                            'fa'
                        ? TextDirection.rtl
                        : TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: l10n.projectDisplayName,
                      hintText: l10n.enterProjectDisplayName,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    enabled: false,
                    controller: folderNameController,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: l10n.projectFolderName,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    enabled: canEditPlatformMetadata,
                    controller: organizationController,
                    textDirection: TextDirection.ltr,
                    maxLength: 255,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: l10n.organization,
                      hintText: l10n.organizationHint,
                      helperText: canEditPlatformMetadata
                          ? null
                          : l10n.projectTechnicalMetadataUnavailable,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    enabled: canEditPlatformMetadata,
                    controller: packageNameController,
                    textDirection: TextDirection.ltr,
                    maxLength: 50,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: l10n.packageName,
                      helperText: canEditPlatformMetadata
                          ? null
                          : l10n.projectTechnicalMetadataUnavailable,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    enabled: technical?.dartPackageName != null,
                    controller: dartPackageNameController,
                    textDirection: TextDirection.ltr,
                    maxLength: 50,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: l10n.dartPackageName,
                      helperText: technical?.dartPackageName == null
                          ? l10n.projectTechnicalMetadataUnavailable
                          : null,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    enabled: false,
                    controller: packageIdController,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: l10n.projectPackageId,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () {
                final metadata = ProjectMetadata(
                  displayName: displayNameController.text.trim(),
                  directoryName: project.folderName,
                  organization: organizationController.text.trim(),
                  packageName: packageNameController.text.trim(),
                  dartPackageName: technical?.dartPackageName == null
                      ? null
                      : dartPackageNameController.text.trim(),
                );
                final displayName = metadata.displayName;
                final displayNameIsValid = displayName.isNotEmpty &&
                    displayName != '.' &&
                    displayName != '..' &&
                    displayName.length <= 50 &&
                    !displayName.contains('/') &&
                    !displayName.contains(String.fromCharCode(92)) &&
                    !RegExp(r'[\x00-\x1F\x7F]').hasMatch(displayName);
                final technicalIsValid = !canEditPlatformMetadata ||
                    const ProjectMetadataValidator().validate(
                      ProjectMetadata(
                        displayName: displayName,
                        directoryName: 'valid_folder',
                        organization: metadata.organization,
                        packageName: metadata.packageName,
                      ),
                    ).isValid;
                final dartNameIsValid = technical?.dartPackageName == null ||
                    DartPackageNameValidator.isValid(
                      metadata.dartPackageName ?? '',
                    );
                if (!displayNameIsValid ||
                    !technicalIsValid ||
                    !dartNameIsValid) {
                  _showProjectMessage(
                    context,
                    l10n.invalidProjectMetadata,
                  );
                  return;
                }
                Navigator.pop(dialogContext, metadata);
              },
              child: Text(l10n.saveChanges),
            ),
          ],
        ),
      ),
    );

    displayNameController.dispose();
    organizationController.dispose();
    packageNameController.dispose();
    dartPackageNameController.dispose();
    folderNameController.dispose();
    packageIdController.dispose();

    if (result == null || !context.mounted) return;
    try {
      await projectController.updateProjectInfo(
        project.uri,
        displayName: result.displayName,
        organization: canEditPlatformMetadata ? result.organization : null,
        packageName: canEditPlatformMetadata ? result.packageName : null,
        dartPackageName: project.technicalMetadata?.dartPackageName == null
            ? null
            : result.dartPackageName,
      );
      if (!context.mounted) return;
      _showProjectMessage(context, l10n.projectInfoSaved);
    } catch (_) {
      if (!context.mounted) return;
      _showProjectMessage(context, l10n.projectActionFailed);
    }
  }

  Future<void> _showProjectFolderRenameDialog(
    BuildContext context,
    SafProjectRecord project,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final nameController =
        TextEditingController(text: project.folderName);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.projectMenuRename),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: nameController,
            autofocus: true,
            maxLength: 50,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: l10n.projectFolderName,
              hintText: l10n.enterProjectDirectoryName,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (value) {
              final name = value.trim();
              if (name.isNotEmpty) {
                Navigator.pop(dialogContext, name);
              }
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              final value = nameController.text.trim();
              if (value.isNotEmpty) {
                Navigator.pop(dialogContext, value);
              }
            },
            child: Text(l10n.saveChanges),
          ),
        ],
      ),
    );
    nameController.dispose();

    if (result == null || !context.mounted) return;
    try {
      await projectController.renameProject(project.uri, result);
      if (!context.mounted) return;
      _showProjectMessage(context, l10n.projectRenameSuccess);
    } catch (_) {
      if (!context.mounted) return;
      _showProjectMessage(context, l10n.projectActionFailed);
    }
  }

  void _showProjectMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openProject(
    BuildContext context,
    SafProjectRecord project,
  ) async {
    SafProjectSession? session;

    try {
      session = await projectController.openProject(project);
      final files = await session.listFiles();

      if (!context.mounted) return;

      if (files.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This project has no files yet.'),
          ),
        );
        return;
      }

      final editableFiles = files
          .where((file) => ProjectFileSupport.isEditable(file.path))
          .toList(growable: false);

      if (editableFiles.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This project has no supported text files.'),
          ),
        );
        return;
      }

      final file = editableFiles.first;
      final document = await session.openFile(file.path);

      if (!context.mounted) return;

      final navigation = Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EditorPage(
            session: session!,
            workspaceController: projectController,
            initialPath: file.path,
            initialDocument: document,
          ),
        ),
      );

      await navigation;
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to open project: $error')),
        );
      }
    } finally {
      if (session != null) {
        session.close(discardChanges: true);
      }
    }
  }

}


String _suggestProjectDirectoryName(String value) {
  var name = value.trim().toLowerCase();
  name = name
      .replaceAll(RegExp(r'[\s-]+'), '_')
      .replaceAll(RegExp(r'[^a-z0-9_]'), '')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');

  if (name.isEmpty) return 'my_flutter_app';
  if (!RegExp(r'^[a-z]').hasMatch(name)) {
    name = 'app_$name';
  }

  if (name.length > 50) {
    name = name.substring(0, 50).replaceAll(RegExp(r'_+$'), '');
  }

  return name;
}
