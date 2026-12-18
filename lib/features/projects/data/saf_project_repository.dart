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
    final projectName = name.trim();

    if (projectName.isEmpty ||
        projectName == '.' ||
        projectName == '..' ||
        projectName.length > 50 ||
        projectName.contains('/') ||
        projectName.contains(String.fromCharCode(92)) ||
        RegExp(r'[\x00-\x1F]').hasMatch(projectName)) {
      throw ArgumentError.value(name, 'name', 'Invalid project name.');
    }

    if (!location.isDirectory) {
      throw ArgumentError.value(location, 'location', 'A folder is required.');
    }

    final language = ProjectLanguageRegistry.find(languageId);
    if (language == null || !language.isEnabled) {
      throw StateError('This programming language is not available yet.');
    }

    final hasAccess = await _gateway.hasPersistedAccess(location.uri);
    if (!hasAccess) {
      throw StateError('The selected project folder is no longer accessible.');
    }

    final existing = await _gateway.child(
      location.uri,
      [language.initialFileName],
    );

    if (existing != null) {
      throw StateError(
        'The initial file already exists: ${language.initialFileName}',
      );
    }

    final created = await _gateway.createText(
      location.uri,
      language.initialFileName,
      language.initialContent,
    );

    if (created.isDirectory ||
        created.name != language.initialFileName) {
      try {
        await _gateway.delete(created.uri);
      } catch (_) {}
      throw StateError('The initial project file was not created correctly.');
    }

    try {
      final record = SafProjectRecord(
        name: projectName,
        uri: location.uri,
        lastOpenedAt: DateTime.now(),
        hasAccess: true,
      );

      final records = await _readRecords();
      records.removeWhere((item) => item.uri == record.uri);
      records.insert(0, record);

      await _writeRecords(records.take(_maximumRecentProjects).toList());
      return record;
    } catch (error, stackTrace) {
      try {
        await _gateway.delete(created.uri);
      } catch (_) {
        // Preserve the original persistence error.
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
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
