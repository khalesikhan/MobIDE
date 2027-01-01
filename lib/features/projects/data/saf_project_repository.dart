import 'dart:convert';

import 'package:mobide_editor_engine/mobide_editor_engine.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'saf_workspace_gateway.dart';
import 'flutter_project_metadata_updater.dart';
import 'flutter_project_metadata_extractor.dart';
import '../domain/flutter_project_installation.dart';
import '../domain/project_technical_metadata.dart';
import '../domain/project_technical_metadata_update.dart';
import '../domain/project_metadata_extraction.dart';
import '../application/saf_file_manager_service.dart';
import 'saf_workspace_file_system.dart';
import '../application/project_language.dart';

class SafProjectRecord {
  const SafProjectRecord({
    required this.displayName,
    required this.folderName,
    this.organization,
    this.packageName,
    this.technicalMetadata,
    this.metadataExtractionResult,
    required this.uri,
    required this.lastOpenedAt,
    required this.hasAccess,
  });

  final String displayName;
  final String folderName;
  final String? organization;
  final String? packageName;
  final ProjectTechnicalMetadata? technicalMetadata;
  final ProjectMetadataExtractionResult? metadataExtractionResult;
  final String uri;
  final DateTime lastOpenedAt;
  final bool hasAccess;

  Map<String, Object?> toJson() => {
        'displayName': displayName,
        'folderName': folderName,
        'organization': organization,
        'packageName': packageName,
        'technicalMetadata': technicalMetadata == null
            ? null
            : {
                'dartPackageName': technicalMetadata.dartPackageName,
                'androidNamespace': technicalMetadata.androidNamespace,
                'androidApplicationId':
                    technicalMetadata.androidApplicationId,
                'kotlinPackage': technicalMetadata.kotlinPackage,
                'kotlinSourcePath': technicalMetadata.kotlinSourcePath,
                'iosBundleIdentifier':
                    technicalMetadata.iosBundleIdentifier,
                'macosBundleIdentifier':
                    technicalMetadata.macosBundleIdentifier,
                'linuxApplicationId': technicalMetadata.linuxApplicationId,
              },
        'metadataExtractionResult': metadataExtractionResult?.toJson(),
        'uri': uri,
        'lastOpenedAt': lastOpenedAt.millisecondsSinceEpoch,
      };

  static SafProjectRecord? fromJson(Object? value) {
    try {
      if (value is! Map) return null;

      final map = Map<String, dynamic>.from(value);
      final displayName = map['displayName'];
      final folderName = map['folderName'];
      final organization = map['organization'];
      final packageName = map['packageName'];
      final rawTechnicalMetadata = map['technicalMetadata'];
      final uri = map['uri'];

      ProjectTechnicalMetadata? technicalMetadata;
      if (rawTechnicalMetadata != null) {
        if (rawTechnicalMetadata is! Map) return null;
        final technical = Map<String, dynamic>.from(rawTechnicalMetadata);
        const technicalKeys = [
          'dartPackageName',
          'androidNamespace',
          'androidApplicationId',
          'kotlinPackage',
          'kotlinSourcePath',
          'iosBundleIdentifier',
          'macosBundleIdentifier',
          'linuxApplicationId',
        ];
        for (final key in technicalKeys) {
          if (technical[key] != null && technical[key] is! String) {
            return null;
          }
        }
        technicalMetadata = ProjectTechnicalMetadata(
          dartPackageName: technical['dartPackageName'] as String?,
          androidNamespace: technical['androidNamespace'] as String?,
          androidApplicationId:
              technical['androidApplicationId'] as String?,
          kotlinPackage: technical['kotlinPackage'] as String?,
          kotlinSourcePath: technical['kotlinSourcePath'] as String?,
          iosBundleIdentifier:
              technical['iosBundleIdentifier'] as String?,
          macosBundleIdentifier:
              technical['macosBundleIdentifier'] as String?,
          linuxApplicationId: technical['linuxApplicationId'] as String?,
        );
      }
      final metadataExtractionResult =
          ProjectMetadataExtractionResult.fromJson(
        map['metadataExtractionResult'],
      );
      final timestamp = map['lastOpenedAt'];

      if (displayName is! String ||
          displayName.trim().isEmpty ||
          folderName is! String ||
          folderName.trim().isEmpty ||
          (organization != null && organization is! String) ||
          (packageName != null && packageName is! String) ||
          uri is! String ||
          uri.trim().isEmpty ||
          timestamp is! int) {
        return null;
      }

      return SafProjectRecord(
        displayName: displayName,
        folderName: folderName,
        organization: organization as String?,
        packageName: packageName as String?,
        technicalMetadata: technicalMetadata,
        metadataExtractionResult: metadataExtractionResult,
        uri: uri,
        lastOpenedAt: DateTime.fromMillisecondsSinceEpoch(timestamp),
        hasAccess: false,
      );
    } catch (_) {
      return null;
    }
  }
}

abstract interface class SafProjectPreferences {
  Future<String?> getString(String key);

  Future<void> setString(String key, String value);

  Future<void> removeString(String key);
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

  @override
  Future<void> removeString(String key) {
    return _preferences.remove(key);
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
    FlutterProjectMetadataUpdater? metadataUpdater,
    FlutterProjectMetadataExtractor? metadataExtractor,
  })  : _gateway = gateway ?? PluginSafWorkspaceGateway(),
        _preferences =
            preferences ?? SharedPreferencesSafProjectPreferences() {
    _metadataUpdater = metadataUpdater ??
        FlutterProjectMetadataUpdater(gateway: _gateway);
    _metadataExtractor = metadataExtractor ??
        FlutterProjectMetadataExtractor(gateway: _gateway);
  }

  static const _storageKey = 'mobide.recent_projects';
  static const _maximumRecentProjects = 12;

  final SafWorkspaceGateway _gateway;
  final SafProjectPreferences _preferences;
  late final FlutterProjectMetadataUpdater _metadataUpdater;
  late final FlutterProjectMetadataExtractor _metadataExtractor;

  Future<ProjectMetadataExtractionResult> _extractMetadata(
    String rootUri,
  ) async {
    try {
      return await _metadataExtractor.extract(rootUri);
    } catch (_) {
      return ProjectMetadataExtractionResult(
        metadata: const ProjectTechnicalMetadata(),
        fileResults: const [],
        issues: const [
          ProjectMetadataExtractionIssue(
            code: ProjectMetadataExtractionIssueCode.fileUnreadable,
            severity: ProjectMetadataIssueSeverity.error,
          ),
        ],
        isComplete: false,
      );
    }
  }

  bool _hasAnyTechnicalMetadata(ProjectTechnicalMetadata metadata) {
    return metadata.dartPackageName != null ||
        metadata.androidNamespace != null ||
        metadata.androidApplicationId != null ||
        metadata.kotlinPackage != null ||
        metadata.kotlinSourcePath != null ||
        metadata.iosBundleIdentifier != null ||
        metadata.macosBundleIdentifier != null ||
        metadata.linuxApplicationId != null;
  }

  Future<List<SafProjectRecord>> loadRecentProjects() async {
    final records = await _readRecords();
    final result = <SafProjectRecord>[];

    for (final record in records) {
      final hasAccess = await _gateway.hasPersistedAccess(record.uri);
      result.add(
        SafProjectRecord(
          displayName: record.displayName,
          folderName: record.folderName,
          organization: record.organization,
          packageName: record.packageName,
          technicalMetadata: record.technicalMetadata,
          metadataExtractionResult: record.metadataExtractionResult,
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
        displayName: projectName,
        folderName: createdDirectory.name,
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
    String? folderName,
    String? organization,
    String? packageName,
    ProjectTechnicalMetadata? technicalMetadata,
  }) async {
    final displayName = _validateProjectName(projectName);
    if (projectUri.trim().isEmpty) {
      throw ArgumentError.value(projectUri, 'projectUri');
    }

    final resolvedFolderName =
        folderName ?? projectUri.split('/').where((part) => part.isNotEmpty).last;
    final extractionResult = await _extractMetadata(projectUri);
    final extractedMetadata = extractionResult.metadata;
    final resolvedTechnicalMetadata = technicalMetadata ??
        (_hasAnyTechnicalMetadata(extractedMetadata) ? extractedMetadata : null);

    final record = SafProjectRecord(
      displayName: displayName,
      folderName: _validateProjectName(resolvedFolderName),
      organization: organization,
      packageName: packageName,
      technicalMetadata: resolvedTechnicalMetadata,
      metadataExtractionResult: extractionResult,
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

    final extractionResult = await _extractMetadata(directory.uri);
    final extractedMetadata = extractionResult.metadata;
    final record = SafProjectRecord(
      displayName: directory.name,
      folderName: directory.name,
      technicalMetadata: _hasAnyTechnicalMetadata(extractedMetadata)
          ? extractedMetadata
          : null,
      metadataExtractionResult: extractionResult,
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

  String _workspaceEditorStateKey(String workspaceId) {
    final encodedId = base64Url.encode(utf8.encode(workspaceId));
    return 'mobide.workspace_editor_state.$encodedId';
  }

  Future<Map<String, Object?>> loadWorkspaceEditorState(
    String workspaceId,
  ) async {
    final encoded = await _preferences.getString(
      _workspaceEditorStateKey(workspaceId),
    );
    if (encoded == null || encoded.isEmpty) return {};

    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map) return {};

      final state = Map<String, Object?>.from(decoded);
      final lastOpenedPath = state['lastOpenedPath'];
      final expandedFolders = state['expandedFolders'];
      final rootExpanded = state['rootExpanded'];

      return {
        if (lastOpenedPath is String) 'lastOpenedPath': lastOpenedPath,
        if (expandedFolders is List)
          'expandedFolders': expandedFolders.whereType<String>().toList(),
        if (rootExpanded is bool) 'rootExpanded': rootExpanded,
      };
    } on FormatException {
      return {};
    } catch (_) {
      return {};
    }
  }

  Future<void> saveWorkspaceEditorState(
    String workspaceId, {
    required String? lastOpenedPath,
    required List<String> expandedFolders,
    required bool rootExpanded,
  }) {
    return _preferences.setString(
      _workspaceEditorStateKey(workspaceId),
      jsonEncode({
        'lastOpenedPath': lastOpenedPath,
        'expandedFolders': expandedFolders,
        'rootExpanded': rootExpanded,
      }),
    );
  }

  Future<String?> getWorkspaceDisplayName(String rootUri) async {
    try {
      final entry = await _gateway.stat(rootUri);
      return entry?.name;
    } catch (_) {
      return null;
    }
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

  Future<void> updateProjectInfo(
    String uri, {
    required String displayName,
    String? organization,
    String? packageName,
    ProjectTechnicalMetadataUpdate? technicalChanges,
  }) async {
    final name = _validateProjectName(displayName);
    final nextOrganization = organization?.trim();
    final nextPackageName = packageName?.trim();

    final records = await _readRecords();
    final index = records.indexWhere((record) => record.uri == uri);
    if (index < 0) {
      throw StateError('The project is no longer in recent projects.');
    }

    final current = records[index];
    final resolvedOrganization = nextOrganization ?? current.organization;
    final resolvedPackageName = nextPackageName ?? current.packageName;

    FlutterProjectMetadataUpdate? fileUpdate;
    final hasTechnicalChanges = technicalChanges?.hasChanges ?? false;

    if (hasTechnicalChanges) {
      final currentMetadata = current.technicalMetadata;
      if (currentMetadata == null) {
        throw StateError(
          'Technical project metadata is unknown and cannot be safely changed.',
        );
      }

      fileUpdate = await _metadataUpdater.update(
        rootUri: current.uri,
        current: currentMetadata,
        changes: technicalChanges!,
      );
    }

    try {
      final extractionResult = fileUpdate == null
          ? current.metadataExtractionResult
          : await _extractMetadata(current.uri);
      final extractedMetadata = extractionResult?.metadata;
      final previousMetadata = current.technicalMetadata;
      final changes = technicalChanges;
      final kotlinPackageChanged =
          changes?.kotlinPackage != null &&
          changes!.kotlinPackage != previousMetadata?.kotlinPackage;

      if (kotlinPackageChanged && fileUpdate?.kotlinSourcePath == null) {
        throw StateError(
          'The updated Kotlin source path could not be confirmed.',
        );
      }

      final updatedTechnicalMetadata =
          extractedMetadata == null && previousMetadata == null
              ? null
              : ProjectTechnicalMetadata(
                  dartPackageName: changes?.dartPackageName ??
                      extractedMetadata?.dartPackageName ??
                      previousMetadata?.dartPackageName,
                  androidNamespace: changes?.androidNamespace ??
                      extractedMetadata?.androidNamespace ??
                      previousMetadata?.androidNamespace,
                  androidApplicationId:
                      changes?.androidApplicationId ??
                          extractedMetadata?.androidApplicationId ??
                          previousMetadata?.androidApplicationId,
                  kotlinPackage: changes?.kotlinPackage ??
                      extractedMetadata?.kotlinPackage ??
                      previousMetadata?.kotlinPackage,
                  kotlinSourcePath: kotlinPackageChanged
                      ? fileUpdate!.kotlinSourcePath
                      : extractedMetadata?.kotlinSourcePath ??
                          previousMetadata?.kotlinSourcePath,
                  iosBundleIdentifier:
                      changes?.iosBundleIdentifier ??
                          extractedMetadata?.iosBundleIdentifier ??
                          previousMetadata?.iosBundleIdentifier,
                  macosBundleIdentifier:
                      changes?.macosBundleIdentifier ??
                          extractedMetadata?.macosBundleIdentifier ??
                          previousMetadata?.macosBundleIdentifier,
                  linuxApplicationId: changes?.linuxApplicationId ??
                      extractedMetadata?.linuxApplicationId ??
                      previousMetadata?.linuxApplicationId,
                );

      records[index] = SafProjectRecord(
        displayName: name,
        folderName: current.folderName,
        organization: resolvedOrganization,
        packageName: resolvedPackageName,
        technicalMetadata: updatedTechnicalMetadata,
        metadataExtractionResult: extractionResult,
        uri: current.uri,
        lastOpenedAt: current.lastOpenedAt,
        hasAccess: current.hasAccess,
      );

      await _writeRecords(records);
    } catch (error, stackTrace) {
      try {
        await fileUpdate?.rollback();
      } catch (recoveryError) {
        throw StateError(
          'Saving project information failed ($error); '
          'project files rollback also failed ($recoveryError).',
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<void> renameProject(String uri, String newName) async {
    final name = newName.trim();
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,49}$').hasMatch(name)) {
      throw FormatException('Invalid project folder name.');
    }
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
      displayName: current.displayName,
      folderName: renamed.name,
      organization: current.organization,
      packageName: current.packageName,
      technicalMetadata: current.technicalMetadata,
      metadataExtractionResult: current.metadataExtractionResult,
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
