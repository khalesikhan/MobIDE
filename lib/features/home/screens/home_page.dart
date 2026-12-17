import 'package:material_ui/material_ui.dart';

import '../../../app/locale_controller.dart';
import '../../../core/constants/app_colors.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../shared/widgets/language_card.dart';
import '../../editor/screens/editor_page.dart';
import '../../editor/utils/project_file_support.dart';
import '../../projects/application/saf_project_controller.dart';
import '../../projects/application/project_language.dart';
import '../../projects/data/saf_workspace_gateway.dart';
import '../../projects/presentation/new_project_language_page.dart';
import '../../projects/application/saf_project_session.dart';
import '../../projects/data/saf_project_repository.dart';
import '../../settings/screens/settings_page.dart';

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
                                      project.name,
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
                                    trailing: IconButton(
                                      tooltip: 'Remove from recent projects',
                                      onPressed: () =>
                                          projectController.removeRecentProject(
                                        project.uri,
                                      ),
                                      icon: const Icon(Icons.close_rounded),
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
      onPressed: () => _startNewProject(context),
      icon: const Icon(Icons.add, color: AppColors.orange),
      label: Text(
        l10n.newProject,
        style: const TextStyle(color: AppColors.orange),
      ),
    );
  }


  Future<void> _startNewProject(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final nameController = TextEditingController();
    SafWorkspaceEntry? selectedLocation;

    _NewProjectDetails? details;

    try {
      details = await showDialog<_NewProjectDetails>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              final canContinue =
                  nameController.text.trim().isNotEmpty &&
                  selectedLocation != null;

              return AlertDialog(
                title: Text(l10n.newProject),
                content: SizedBox(
                  width: 420,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: nameController,
                        autofocus: true,
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: l10n.projectName,
                          hintText: l10n.enterProjectName,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        l10n.projectLocation,
                        style: TextStyle(fontWeight: FontWeight.w600),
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
                            onPressed: () async {
                              final location =
                                  await projectController.pickProjectLocation();

                              if (!dialogContext.mounted) return;

                              if (location != null) {
                                setDialogState(() {
                                  selectedLocation = location;
                                });
                              } else if (projectController.errorMessage != null) {
                                ScaffoldMessenger.of(dialogContext).showSnackBar(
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
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text(l10n.cancel),
                  ),
                  FilledButton(
                    onPressed: canContinue
                        ? () {
                            Navigator.pop(
                              dialogContext,
                              _NewProjectDetails(
                                name: nameController.text.trim(),
                                location: selectedLocation!,
                              ),
                            );
                          }
                        : null,
                    child: Text(l10n.continueLabel),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      nameController.dispose();
    }

    if (!context.mounted || details == null) return;

    final languageId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const NewProjectLanguagePage(),
      ),
    );

    if (!context.mounted || languageId == null) return;

    final language = ProjectLanguageRegistry.find(languageId);
    if (language == null || !language.isEnabled) return;

    final project = await projectController.createProject(
      name: details.name,
      location: details.location,
      languageId: language.id,
    );

    if (!context.mounted) return;

    if (project == null) {
      final message = projectController.errorMessage ??
          'Unable to create the project.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      return;
    }

    await _openCreatedProject(context, project, language);
  }

  Future<void> _openCreatedProject(
    BuildContext context,
    SafProjectRecord project,
    ProjectLanguage language,
  ) async {
    SafProjectSession? session;
    var ownershipTransferred = false;

    try {
      session = await projectController.openProject(project);
      final document = await session.openFile(language.initialFileName);

      if (!context.mounted) return;

      final navigation = Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => EditorPage(
            session: session!,
            initialPath: language.initialFileName,
            initialDocument: document,
          ),
        ),
      );

      ownershipTransferred = true;
      await navigation;
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Project created, but could not open it: $error'),
          ),
        );
      }
    } finally {
      if (!ownershipTransferred && session != null) {
        session.close(discardChanges: true);
      }
    }
  }

  void _enterIde(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const EditorPage(),
      ),
    );
  }

  Future<void> _openProject(
    BuildContext context,
    SafProjectRecord project,
  ) async {
    SafProjectSession? session;
    var ownershipTransferred = false;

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
            initialPath: file.path,
            initialDocument: document,
          ),
        ),
      );

      ownershipTransferred = true;
      await navigation;
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to open project: $error')),
        );
      }
    } finally {
      if (!ownershipTransferred && session != null) {
        session.close(discardChanges: true);
      }
    }
  }

}


class _NewProjectDetails {
  const _NewProjectDetails({
    required this.name,
    required this.location,
  });

  final String name;
  final SafWorkspaceEntry location;
}
