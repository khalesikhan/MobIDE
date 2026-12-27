import 'dart:convert';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'saf_workspace_gateway.dart';
import '../application/saf_file_manager_service.dart';
import 'saf_workspace_file_system.dart';
import '../application/project_language.dart';

class SafProjectRecord {
  const SafProjectRecord({
    required this.name,
    required this.uri,
    required this.lastOpenedAt,
    required this.hasAccess,
  });

  final String name;
  final String uri;
  final DateTime lastOpenedAt;
  final bool hasAccess;

  Map<String, Object> toJson() => {
        'name': name,
        'uri': uri,
        'lastOpenedAt': lastOpenedAt.millisecondsSinceEpoch,
      };

  static SafProjectRecord? fromJson(Object? value) {
    try {
      if (value is! Map) return null;

      final map = Map<String, dynamic>.from(value);
      final name = map['name'];
      final uri = map['uri'];
      final timestamp = map['lastOpenedAt'];

      if (name is! String ||
          name.trim().isEmpty ||
          uri is! String ||
          uri.trim().isEmpty ||
          timestamp is! int) {
        return null;
      }

      return SafProjectRecord(
        name: name,
        uri: uri,
        lastOpenedAt: DateTime.fromMillisecondsSinceEpoch(timestamp),
        hasAccess: false,
      );
    } catch (_) {
      return null;
    }
  }}

abstract interface class SafProjectPreferences {
  Future<String?> getString(String key);

  Future<void> setString(String key, String value);
}

class SharedPreferencesSafProjectPreferences
    implements SafProjectPreferences {
  SharedPreferencesSafProjectPreferences({
    SharedPreferencesAsync? preferences,
  }) : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<String?> getString(String key) => _preferences.getString(key);

  @override
  Future<void> setString(String key, String value) {
    return _preferences.setString(key, value);
  }
}

enum ProjectDeletionResult {
  deleted,
  deletedButRecentCleanupFailed,
}

class SafProjectCreationRecoveryException implements Exception {
  const SafProjectCreationRecoveryException({
    required this.operationError,
    required this.recoveryError,
  });

  final Object operationError;
  final Object recoveryError;

  @override
  String toString() =>
      'Project creation failed: $operationError; cleanup failed: $recoveryError';
}

class SafProjectRepository {
  SafProjectRepository({
    SafWorkspaceGateway? gateway,
    SafProjectPreferences? preferences,
  })  : _gateway = gateway ?? PluginSafWorkspaceGateway(),
        _preferences =
            preferences ?? SharedPreferencesSafProjectPreferences();

  static const _storageKey = 'mobide.recent_projects';
  static const _maximumRecentProjects = 12;

  final SafWorkspaceGateway _gateway;
  final SafProjectPreferences _preferences;

  Future<List<SafProjectRecord>> loadRecentProjects() async {
    final records = await _readRecords();
    final result = <SafProjectRecord>[];

    for (final record in records) {
      final hasAccess = await _gateway.hasPersistedAccess(record.uri);
      result.add(
        SafProjectRecord(
          name: record.name,
          uri: record.uri,
          lastOpenedAt: record.lastOpenedAt,
          hasAccess: hasAccess,
        ),
      );
    }

    return List<SafProjectRecord>.unmodifiable(result);
  }

  Future<SafWorkspaceEntry?> pickProjectLocation() async {
    final directory = await _gateway.pickDirectory();
    if (directory == null) return null;

    if (!directory.isDirectory) {
      throw StateError('The selected location is not a folder.');
    }

    final hasAccess = await _gateway.hasPersistedAccess(directory.uri);
    if (!hasAccess) {
      throw StateError(
        'The selected project folder has no persisted read/write access.',
      );
    }

    return directory;
  }

  Future<SafProjectRecord> createProject({
    required String name,
    required SafWorkspaceEntry location,
    required String languageId,
  }) async {
    final projectName = _validateProjectName(name);

    if (!location.isDirectory) {
      throw ArgumentError.value(location, 'location', 'A folder is required.');
    }

    final language = ProjectLanguageRegistry.find(languageId);
    if (language == null || !language.isEnabled) {
      throw StateError('This programming language is not available yet.');
    }

    if (!await _gateway.hasPersistedAccess(location.uri)) {
      throw StateError('The selected project folder is no longer accessible.');
    }

    final gateway = _gateway;
    if (gateway is! SafFileManagerGateway) {
      throw UnsupportedError('Project folder creation is not supported.');
    }
    final fileManager = gateway as SafFileManagerGateway;

    final folderName = projectName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '_');

    final existing = await _gateway.child(location.uri, [folderName]);
    if (existing != null) {
      throw StateError('A project folder with this name already exists.');
    }

    SafWorkspaceEntry? createdDirectory;
    SafWorkspaceEntry? createdFile;

    Future<Object?> cleanupCreatedProject() async {
      final directory = createdDirectory;
      if (directory == null) return null;

      Object? cleanupError;

      try {
        final file = createdFile ??
            await _gateway.child(
              directory.uri,
              [language.initialFileName],
            );
        if (file != null) {
          await _gateway.delete(file.uri);
        }
      } catch (error) {
        cleanupError = error;
      }

      try {
        await _gateway.delete(directory.uri);
      } catch (error) {
        cleanupError ??= error;
      }

      try {
        final remaining = await fileManager.stat(directory.uri);
        if (remaining == null) return null;
        return cleanupError ??
            StateError('The incomplete project folder still exists.');
      } catch (verificationError) {
        return StateError(
          'Could not verify project cleanup ($verificationError); '
          'cleanup error: $cleanupError',
        );
      }
    }

    try {
      final directory = await fileManager.createDirectory(
        location.uri,
        folderName,
      );
      createdDirectory = directory;

      if (!directory.isDirectory || directory.name != folderName) {
        throw StateError(
          'The storage provider did not create the requested project folder.',
        );
      }

      final file = await _gateway.createText(
        directory.uri,
        language.initialFileName,
        language.initialContent,
      );
      createdFile = file;

      if (file.isDirectory || file.name != language.initialFileName) {
        throw StateError(
          'The initial project file was not created correctly.',
        );
      }

      final record = SafProjectRecord(
        name: projectName,
        uri: createdDirectory.uri,
        lastOpenedAt: DateTime.now(),
        hasAccess: true,
      );

      final records = await _readRecords();
      records.removeWhere((item) => item.uri == record.uri);
      records.insert(0, record);

      await _writeRecords(records.take(_maximumRecentProjects).toList());
      return record;
    } catch (error, stackTrace) {
      final cleanupError = await cleanupCreatedProject();

      if (cleanupError != null) {
        throw SafProjectCreationRecoveryException(
          operationError: error,
          recoveryError: cleanupError,
        );
      }

      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<void> registerRecentProject({
    required String projectName,
    required String projectUri,
  }) async {
    final name = _validateProjectName(projectName);
    if (projectUri.trim().isEmpty) {
      throw ArgumentError.value(projectUri, 'projectUri');
    }

    final record = SafProjectRecord(
      name: name,
      uri: projectUri,
      lastOpenedAt: DateTime.now(),
      hasAccess: true,
    );

    final records = await _readRecords();
    records.removeWhere((item) => item.uri == projectUri);
    records.insert(0, record);
    await _writeRecords(records.take(_maximumRecentProjects).toList());
  }

  Future<SafProjectRecord?> pickAndRememberProject() async {
    final directory = await _gateway.pickDirectory();
    if (directory == null) return null;

    final hasAccess = await _gateway.hasPersistedAccess(directory.uri);
    if (!hasAccess) {
      throw StateError(
        'The selected project folder has no persisted read/write access.',
      );
    }

    final record = SafProjectRecord(
      name: directory.name,
      uri: directory.uri,
      lastOpenedAt: DateTime.now(),
      hasAccess: true,
    );

    final records = await _readRecords();
    records.removeWhere((item) => item.uri == record.uri);
    records.insert(0, record);

    final limited = records.take(_maximumRecentProjects).toList();
    await _writeRecords(limited);

    return record;
  }


  SafFileManagerService? createFileManagerService(
    SafProjectRecord record,
  ) {
    final gateway = _gateway;
    if (gateway is! SafFileManagerGateway) return null;

    return SafFileManagerService(
      rootUri: record.uri,
      gateway: gateway as SafFileManagerGateway,
    );
  }

  Future<EditorWorkspace> openWorkspace(SafProjectRecord record) async {
    final hasAccess = await _gateway.hasPersistedAccess(record.uri);
    if (!hasAccess) {
      throw StateError('The selected project folder is no longer accessible.');
    }

    return EditorWorkspace(
      id: 'saf:${record.uri}',
      rootPath: record.uri,
      fileSystem: SafWorkspaceFileSystem(
        rootUri: record.uri,
        gateway: _gateway,
      ),
    );
  }

  SafFileManagerService? createWorkspaceFileManager(String rootUri) {
    final gateway = _gateway;
    if (gateway is! SafFileManagerGateway) return null;
    return SafFileManagerService(
      rootUri: rootUri,
      gateway: gateway as SafFileManagerGateway,
    );
  }

  Future<EditorWorkspace?> pickGeneralWorkspace() async {
    final directory = await pickProjectLocation();
    if (directory == null) return null;

    return EditorWorkspace(
      id: 'saf:${directory.uri}',
      rootPath: directory.uri,
      fileSystem: SafWorkspaceFileSystem(
        rootUri: directory.uri,
        gateway: _gateway,
      ),
    );
  }


  String _validateProjectName(String value) {
    final name = value.trim();
    if (name.isEmpty ||
        name == '.' ||
        name == '..' ||
        name.length > 50 ||
        name.contains('/') ||
        name.contains(String.fromCharCode(92)) ||
        RegExp(r'[\x00-\x1F]').hasMatch(name)) {
      throw ArgumentError.value(value, 'name', 'Invalid project name.');
    }
    return name;
  }

  Future<void> updateProjectInfo(String uri, String newName) async {
    final name = _validateProjectName(newName);
    final records = await _readRecords();
    final index = records.indexWhere((record) => record.uri == uri);
    if (index < 0) {
      throw StateError('The project is no longer in recent projects.');
    }

    final current = records[index];
    records[index] = SafProjectRecord(
      name: name,
      uri: current.uri,
      lastOpenedAt: current.lastOpenedAt,
      hasAccess: current.hasAccess,
    );
    await _writeRecords(records);
  }

  Future<void> renameProject(String uri, String newName) async {
    final name = _validateProjectName(newName);
    final gateway = _gateway;
    if (gateway is! SafFileManagerGateway) {
      throw UnsupportedError('Project folder rename is not supported.');
    }
    final fileManager = gateway as SafFileManagerGateway;

    final records = await _readRecords();
    final index = records.indexWhere((record) => record.uri == uri);
    if (index < 0) {
      throw StateError('The project is no longer in recent projects.');
    }
    if (!await gateway.hasPersistedAccess(uri)) {
      throw StateError('Access to the project folder is unavailable.');
    }

    final current = records[index];
    final original = await fileManager.stat(uri);
    if (original == null || !original.isDirectory) {
      throw StateError('The project folder is unavailable.');
    }
    if (original.name == name) return;

    final renamed = await fileManager.rename(uri, name);
    if (!renamed.isDirectory || renamed.name != name) {
      try {
        await fileManager.rename(renamed.uri, original.name);
      } catch (recoveryError) {
        throw StateError(
          'The folder could not be restored after an unexpected rename: $recoveryError',
        );
      }
      throw StateError('The storage provider did not apply the requested name.');
    }

    records[index] = SafProjectRecord(
      name: name,
      uri: renamed.uri,
      lastOpenedAt: current.lastOpenedAt,
      hasAccess: true,
    );

    try {
      await _writeRecords(records);
    } catch (error, stackTrace) {
      try {
        final restored = await fileManager.rename(renamed.uri, original.name);
        if (!restored.isDirectory || restored.name != original.name) {
          throw StateError('The original folder name was not restored.');
        }
      } catch (recoveryError) {
        throw StateError(
          'Saving the renamed project failed ($error); restoring the folder also failed ($recoveryError).',
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<ProjectDeletionResult> deleteProject(
    String uri, {
    void Function(double progress)? onProgress,
  }) async {
    final gateway = _gateway;
    if (gateway is! SafFileManagerGateway) {
      throw UnsupportedError('Project folder deletion is not supported.');
    }
    final fileManager = gateway as SafFileManagerGateway;

    final records = await _readRecords();
    if (!records.any((record) => record.uri == uri)) {
      throw StateError('The project is no longer in recent projects.');
    }
    if (!await gateway.hasPersistedAccess(uri)) {
      throw StateError('Access to the project folder is unavailable.');
    }

    final root = await fileManager.stat(uri);
    if (root == null || !root.isDirectory) {
      throw StateError('The project folder is unavailable.');
    }

    var totalOperations = 0;
    var completedOperations = 0;

    Future<void> countRecursively(SafWorkspaceEntry entry) async {
      totalOperations++;
      if (entry.isDirectory) {
        final children = await fileManager.listChildren(entry.uri);
        for (final child in children) {
          await countRecursively(child);
        }
      }
    }

    await countRecursively(root);
    onProgress?.call(0);

    Future<void> deleteRecursively(SafWorkspaceEntry entry) async {
      if (entry.isDirectory) {
        final children = await fileManager.listChildren(entry.uri);
        for (final child in children) {
          await deleteRecursively(child);
        }
      }
      await fileManager.delete(entry.uri);
      completedOperations++;
      onProgress?.call(
        completedOperations / totalOperations,
      );
    }

    // Keep the recent record unless the complete folder deletion succeeds.
    await deleteRecursively(root);

    try {
      await removeRecentProject(uri);
      return ProjectDeletionResult.deleted;
    } catch (_) {
      // The folder is already gone; report the storage cleanup separately.
      return ProjectDeletionResult.deletedButRecentCleanupFailed;
    }
  }

  Future<void> removeRecentProject(String uri) async {
    final records = await _readRecords();
    records.removeWhere((record) => record.uri == uri);
    await _writeRecords(records);
  }

  Future<List<SafProjectRecord>> _readRecords() async {
    final encoded = await _preferences.getString(_storageKey);
    if (encoded == null || encoded.isEmpty) return [];

    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return [];

      return decoded
          .map(SafProjectRecord.fromJson)
          .whereType<SafProjectRecord>()
          .toList();
    } on FormatException {
      return [];
    }
  }
  Future<void> _writeRecords(List<SafProjectRecord> records) {
    return _preferences.setString(
      _storageKey,
      jsonEncode(records.map((record) => record.toJson()).toList()),
    );
  }
}
