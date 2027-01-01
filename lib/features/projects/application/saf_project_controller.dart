// ignore_for_file: prefer_initializing_formals

import 'package:flutter/foundation.dart';

import '../data/saf_project_repository.dart';
import '../domain/project_technical_metadata_update.dart';
import '../data/saf_workspace_gateway.dart';
import '../domain/flutter_project_installation.dart';
import 'saf_project_session.dart';
import '../../editor/application/workspace_editor_session.dart';
import '../../editor/data/saf_editor_file_operations.dart';

class SafProjectController extends ChangeNotifier {
  SafProjectController({
    SafProjectRepository? repository,
    FlutterProjectInstaller? installer,
  })  : _repository = repository ?? SafProjectRepository(),
        _installer = installer;

  final SafProjectRepository _repository;
  final FlutterProjectInstaller? _installer;

  List<SafProjectRecord> _recentProjects = const [];
  bool _isLoading = false;
  bool _isPickingProject = false;
  bool _isCreatingProject = false;
  double _installationProgress = 0;
  bool _isDisposed = false;
  String? _errorMessage;

  List<SafProjectRecord> get recentProjects => _recentProjects;
  bool get isLoading => _isLoading;
  bool get isPickingProject => _isPickingProject;
  bool get isCreatingProject => _isCreatingProject;
  double get installationProgress => _installationProgress;
  String? get errorMessage => _errorMessage;

  Future<void> initialize() async {
    _isLoading = true;
    _errorMessage = null;
    _notifyIfAlive();

    try {
      _recentProjects = await _repository.loadRecentProjects();
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _isLoading = false;
      _notifyIfAlive();
    }
  }

  Future<SafProjectRecord?> pickProject() async {
    if (_isPickingProject) return null;

    _isPickingProject = true;
    _errorMessage = null;
    _notifyIfAlive();

    try {
      final project = await _repository.pickAndRememberProject();

      if (project != null) {
        _recentProjects = await _repository.loadRecentProjects();
      }

      return project;
    } catch (error) {
      _errorMessage = error.toString();
      return null;
    } finally {
      _isPickingProject = false;
      _notifyIfAlive();
    }
  }


  Future<SafWorkspaceEntry?> pickProjectLocation() async {
    if (_isPickingProject || _isCreatingProject) return null;

    _isPickingProject = true;
    _errorMessage = null;
    _notifyIfAlive();

    try {
      return await _repository.pickProjectLocation();
    } catch (error) {
      _errorMessage = error.toString();
      return null;
    } finally {
      _isPickingProject = false;
      _notifyIfAlive();
    }
  }

  Future<SafProjectRecord?> createProject({
    required String name,
    required SafWorkspaceEntry location,
    required String languageId,
  }) async {
    if (_isCreatingProject || _isPickingProject) return null;

    _isCreatingProject = true;
    _errorMessage = null;
    _notifyIfAlive();

    try {
      final project = await _repository.createProject(
        name: name,
        location: location,
        languageId: languageId,
      );
      _recentProjects = await _repository.loadRecentProjects();
      return project;
    } catch (error) {
      _errorMessage = error.toString();
      return null;
    } finally {
      _isCreatingProject = false;
      _notifyIfAlive();
    }
  }

  Future<ProjectInstallResult?> installFlutterProject({
    required ProjectMetadata metadata,
    required String destinationDirectoryUri,
    void Function(double progress)? onProgress,
  }) async {
    if (_isCreatingProject || _isPickingProject) return null;

    final installer = _installer;
    if (installer == null) {
      _errorMessage = ProjectInstallError.unknown.name;
      _notifyIfAlive();
      return const ProjectInstallResult.failure(
        ProjectInstallError.unknown,
      );
    }

    _isCreatingProject = true;
    _installationProgress = 0;
    _errorMessage = null;
    _notifyIfAlive();

    try {
      final result = await installer.install(
        metadata,
        destinationDirectoryUri: destinationDirectoryUri,
        onProgress: (progress) {
          _installationProgress = progress;
          _notifyIfAlive();
          onProgress?.call(progress);
        },
      );

      if (result.isSuccess) {
        // Installation and recent registration have already succeeded.
        // A refresh failure must not turn a successful installation into
        // a reported installation failure.
        try {
          _recentProjects = await _repository.loadRecentProjects();
        } catch (_) {
          // Keep the existing recent-project snapshot.
        }
      } else {
        _errorMessage = result.error?.name;
      }

      return result;
    } catch (_) {
      _errorMessage = ProjectInstallError.unknown.name;
      return const ProjectInstallResult.failure(
        ProjectInstallError.unknown,
      );
    } finally {
      _isCreatingProject = false;
      _installationProgress = 0;
      _notifyIfAlive();
    }
  }

  Future<SafProjectSession> openProject(SafProjectRecord project) async {
    final workspace = await _repository.openWorkspace(project);
    return SafProjectSession(
      project: project,
      workspace: workspace,
      fileManager: _repository.createFileManagerService(project),
    );
  }

  Future<WorkspaceEditorSession?> pickGeneralWorkspace() async {
    if (_isPickingProject || _isCreatingProject) return null;

    _isPickingProject = true;
    _errorMessage = null;
    _notifyIfAlive();

    try {
      final workspace = await _repository.pickGeneralWorkspace();
      if (workspace == null) return null;

      final fileManager =
          _repository.createWorkspaceFileManager(workspace.rootPath);
      final displayName =
          await _repository.getWorkspaceDisplayName(workspace.rootPath);
      return WorkspaceEditorSession(
        workspace: workspace,
        workspaceDisplayName: displayName ?? '',
        fileOperations: fileManager == null
            ? null
            : SafEditorFileOperations(fileManager),
      );
    } catch (error) {
      _errorMessage = error.toString();
      return null;
    } finally {
      _isPickingProject = false;
      _notifyIfAlive();
    }
  }


  Future<Map<String, Object?>> loadWorkspaceEditorState(
    String workspaceId,
  ) {
    return _repository.loadWorkspaceEditorState(workspaceId);
  }

  Future<void> saveWorkspaceEditorState(
    String workspaceId, {
    required String? lastOpenedPath,
    required List<String> expandedFolders,
    required bool rootExpanded,
  }) {
    return _repository.saveWorkspaceEditorState(
      workspaceId,
      lastOpenedPath: lastOpenedPath,
      expandedFolders: expandedFolders,
      rootExpanded: rootExpanded,
    );
  }

  Future<void> updateProjectInfo(
    String uri, {
    required String displayName,
    String? organization,
    String? packageName,
    String? dartPackageName,
    ProjectTechnicalMetadataUpdate? technicalChanges,
  }) async {
    try {
      await _repository.updateProjectInfo(
        uri,
        displayName: displayName,
        organization: organization,
        packageName: packageName,
        dartPackageName: dartPackageName,
        technicalChanges: technicalChanges,
      );
      _recentProjects = await _repository.loadRecentProjects();
      _errorMessage = null;
    } catch (error) {
      _errorMessage = error.toString();
      rethrow;
    } finally {
      _notifyIfAlive();
    }
  }

  Future<void> renameProject(String uri, String newName) async {
    try {
      await _repository.renameProject(uri, newName);
      _recentProjects = await _repository.loadRecentProjects();
      _errorMessage = null;
    } catch (error) {
      _errorMessage = error.toString();
      rethrow;
    } finally {
      _notifyIfAlive();
    }
  }

  Future<ProjectDeletionResult> deleteProject(
    String uri, {
    void Function(double progress)? onProgress,
  }) async {
    try {
      final result = await _repository.deleteProject(
        uri,
        onProgress: onProgress,
      );
      _recentProjects = _recentProjects
          .where((record) => record.uri != uri)
          .toList(growable: true);
      _errorMessage = null;
      return result;
    } catch (error) {
      _errorMessage = error.toString();
      rethrow;
    } finally {
      _notifyIfAlive();
    }
  }

  Future<void> removeRecentProject(String uri) async {
    try {
      await _repository.removeRecentProject(uri);
      _recentProjects = _recentProjects
          .where((record) => record.uri != uri)
          .toList(growable: true);
      _errorMessage = null;
    } catch (error) {
      _errorMessage = error.toString();
      rethrow;
    } finally {
      _notifyIfAlive();
    }
  }

  void _notifyIfAlive() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
