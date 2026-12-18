import 'package:flutter/foundation.dart';

import '../data/saf_project_repository.dart';
import '../data/saf_workspace_gateway.dart';
import 'saf_project_session.dart';

class SafProjectController extends ChangeNotifier {
  SafProjectController({SafProjectRepository? repository})
      : _repository = repository ?? SafProjectRepository();

  final SafProjectRepository _repository;

  List<SafProjectRecord> _recentProjects = const [];
  bool _isLoading = false;
  bool _isPickingProject = false;
  bool _isCreatingProject = false;
  bool _isDisposed = false;
  String? _errorMessage;

  List<SafProjectRecord> get recentProjects => _recentProjects;
  bool get isLoading => _isLoading;
  bool get isPickingProject => _isPickingProject;
  bool get isCreatingProject => _isCreatingProject;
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

  Future<SafProjectSession> openProject(SafProjectRecord project) async {
    final workspace = await _repository.openWorkspace(project);
    return SafProjectSession(
      project: project,
      workspace: workspace,
      fileManager: _repository.createFileManagerService(project),
    );
  }


  Future<void> updateProjectInfo(String uri, String newName) async {
    try {
      await _repository.updateProjectInfo(uri, newName);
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

  Future<ProjectDeletionResult> deleteProject(String uri) async {
    try {
      final result = await _repository.deleteProject(uri);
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
      _recentProjects = await _repository.loadRecentProjects();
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
