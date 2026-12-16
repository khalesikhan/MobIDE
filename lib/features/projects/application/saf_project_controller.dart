import 'package:flutter/foundation.dart';

import '../data/saf_project_repository.dart';
import 'saf_project_session.dart';

class SafProjectController extends ChangeNotifier {
  SafProjectController({SafProjectRepository? repository})
      : _repository = repository ?? SafProjectRepository();

  final SafProjectRepository _repository;

  List<SafProjectRecord> _recentProjects = const [];
  bool _isLoading = false;
  bool _isPickingProject = false;
  bool _isDisposed = false;
  String? _errorMessage;

  List<SafProjectRecord> get recentProjects => _recentProjects;
  bool get isLoading => _isLoading;
  bool get isPickingProject => _isPickingProject;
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


  Future<SafProjectSession> openProject(SafProjectRecord project) async {
    final workspace = await _repository.openWorkspace(project);
    return SafProjectSession(
      project: project,
      workspace: workspace,
    );
  }

  Future<void> removeRecentProject(String uri) async {
    try {
      await _repository.removeRecentProject(uri);
      _recentProjects = await _repository.loadRecentProjects();
      _errorMessage = null;
    } catch (error) {
      _errorMessage = error.toString();
    }

    _notifyIfAlive();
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
