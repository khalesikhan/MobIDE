import 'dart:convert';

import '../domain/flutter_project_installation.dart';
import '../domain/project_metadata_validator.dart';
import 'saf_workspace_gateway.dart';

Future<void> _removeEmptyCreatedDirectories(
  SafWorkspaceGateway gateway,
  List<String> directoryUris,
) async {
  if (directoryUris.isEmpty) return;

  if (gateway is! SafFileManagerGateway) {
    throw StateError('The workspace gateway cannot inspect directories.');
  }

  for (final uri in directoryUris.reversed.toList()) {
    final children = await gateway.listChildren(uri);
    if (children.isEmpty) {
      await gateway.delete(uri);
    }
    directoryUris.remove(uri);
  }
}

/// Updates the technical and visible metadata of an existing Flutter project.
///
/// All target files are read and validated before the first write.
/// A returned update can be rolled back if saving recent-project metadata fails.
class FlutterProjectMetadataUpdater {
  const FlutterProjectMetadataUpdater({
    required SafWorkspaceGateway gateway,
    ProjectMetadataValidator validator =
        const ProjectMetadataValidator(),
  })  : _gateway = gateway,
        _validator = validator;

  final SafWorkspaceGateway _gateway;
  final ProjectMetadataValidator _validator;

  Future<FlutterProjectMetadataUpdate> update({
    required String rootUri,
    required ProjectMetadata current,
    required ProjectMetadata next,
  }) async {
    final validation = _validator.validate(next);
    if (!validation.isValid) {
      throw ArgumentError.value(
        next,
        'next',
        'Invalid project metadata.',
      );
    }

    if (current.directoryName != next.directoryName) {
      throw ArgumentError.value(
        next.directoryName,
        'directoryName',
        'Folder renaming must use the project folder rename operation.',
      );
    }

    final oldApplicationId =
        '${current.organization}.${current.packageName}';
    final newApplicationId =
        '${next.organization}.${next.packageName}';

    final oldKotlinPath = _kotlinPath(
      current.organization,
      current.packageName,
    );
    final newKotlinPath = _kotlinPath(
      next.organization,
      next.packageName,
    );
    final moveKotlin = oldKotlinPath != newKotlinPath;

    final paths = <String>[
      'pubspec.yaml',
      'android/app/build.gradle.kts',
      'android/app/src/main/AndroidManifest.xml',
      oldKotlinPath,
      'ios/Runner/Info.plist',
      'ios/Runner.xcodeproj/project.pbxproj',
      'macos/Runner.xcodeproj/project.pbxproj',
      'macos/Runner/Info.plist',
      '.idea/modules.xml',
      'linux/CMakeLists.txt',
      'linux/runner/my_application.cc',
      'macos/Runner/Configs/AppInfo.xcconfig',
      'macos/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme',
      'README.md',
      'web/index.html',
      'web/manifest.json',
      'windows/CMakeLists.txt',
      'windows/runner/main.cpp',
      'windows/runner/Runner.rc',
    ];

    if (moveKotlin) {
      final destination = await _gateway.child(
        rootUri,
        newKotlinPath.split('/'),
      );
      if (destination != null) {
        throw StateError(
          'Kotlin destination already exists: $newKotlinPath',
        );
      }
    }

    final snapshots = <_FileSnapshot>[];

    // Preflight: resolve and read every expected file before writing anything.
    for (final path in paths) {
      final segments = path.split('/');
      final entry = await _gateway.child(rootUri, segments);

      if (entry == null || entry.isDirectory) {
        throw StateError('Required project file is unavailable: $path');
      }

      final parentSegments = segments.take(segments.length - 1).toList();
      final parent = parentSegments.isEmpty
          ? null
          : await _gateway.child(rootUri, parentSegments);

      if (parentSegments.isNotEmpty &&
          (parent == null || !parent.isDirectory)) {
        throw StateError('Required project directory is unavailable: $path');
      }

      final content = await _gateway.readText(entry.uri);
      final updated = _transform(
        path,
        content,
        current: current,
        next: next,
        oldApplicationId: oldApplicationId,
        newApplicationId: newApplicationId,
      );

      snapshots.add(
        _FileSnapshot(
          path: path,
          uri: entry.uri,
          directoryUri: parent?.uri ?? rootUri,
          fileName: segments.last,
          original: content,
          updated: updated,
        ),
      );
    }

    String? newKotlinUri;
    final createdKotlinDirectoryUris = <String>[];
    String? newKotlinDirectoryUri;
    var oldKotlinDeleted = false;
    final written = <_FileSnapshot>[];

    try {
      // Write all changed files except the Kotlin source path.
      for (final snapshot in snapshots) {
        if (snapshot.path == oldKotlinPath) continue;
        if (snapshot.updated == snapshot.original) continue;

        written.add(snapshot);
        await _gateway.writeText(
          snapshot.directoryUri,
          snapshot.fileName,
          snapshot.updated,
        );
      }

      if (moveKotlin) {
        final newSegments = newKotlinPath.split('/');
        final newDirectorySegments =
            newSegments.take(newSegments.length - 1).toList();

        if (_gateway is! SafFileManagerGateway) {
          throw StateError(
            'The workspace gateway cannot safely create Kotlin directories.',
          );
        }
        final fileManager = _gateway as SafFileManagerGateway;
        var destinationDirectoryUri = rootUri;
        final traversedSegments = <String>[];

        for (final segment in newDirectorySegments) {
          traversedSegments.add(segment);
          final existing = await _gateway.child(rootUri, traversedSegments);

          if (existing != null) {
            if (!existing.isDirectory) {
              throw StateError(
                'Kotlin destination parent is not a directory: ${existing.uri}',
              );
            }
            destinationDirectoryUri = existing.uri;
            continue;
          }

          try {
            final createdDirectory = await fileManager.createDirectory(
              destinationDirectoryUri,
              segment,
            );
            destinationDirectoryUri = createdDirectory.uri;
            createdKotlinDirectoryUris.add(createdDirectory.uri);
          } on SafGatewayRecoveryException catch (error) {
            createdKotlinDirectoryUris.add(error.recoveryUri);
            rethrow;
          }
        }
        newKotlinDirectoryUri = destinationDirectoryUri;

        final kotlinSnapshot = snapshots.firstWhere(
          (snapshot) => snapshot.path == oldKotlinPath,
        );

        try {
          final created = await _gateway.createText(
            destinationDirectoryUri,
            newSegments.last,
            kotlinSnapshot.updated,
          );
          newKotlinUri = created.uri;
        } on SafGatewayRecoveryException catch (error) {
          newKotlinUri = error.recoveryUri;
          rethrow;
        }

        oldKotlinDeleted = true;
        await _gateway.delete(kotlinSnapshot.uri);
      } else {
        final kotlinSnapshot = snapshots.firstWhere(
          (snapshot) => snapshot.path == oldKotlinPath,
        );

        if (kotlinSnapshot.updated != kotlinSnapshot.original) {
          written.add(kotlinSnapshot);
          await _gateway.writeText(
            kotlinSnapshot.directoryUri,
            kotlinSnapshot.fileName,
            kotlinSnapshot.updated,
          );
        }
      }

      return FlutterProjectMetadataUpdate._(
        gateway: _gateway,
        rootUri: rootUri,
        snapshots: snapshots,
        written: written,
        oldKotlinPath: oldKotlinPath,
        oldKotlinDeleted: oldKotlinDeleted,
        newKotlinUri: newKotlinUri,
        newKotlinPath: newKotlinPath,
        createdKotlinDirectoryUris: createdKotlinDirectoryUris,
        oldKotlinDirectoryUri: snapshots
            .firstWhere((snapshot) => snapshot.path == oldKotlinPath)
            .directoryUri,
        oldKotlinFileName: 'MainActivity.kt',
      );
    } catch (error, stackTrace) {
      Object? recoveryError;

      Future<void> attemptRecovery(
        Future<void> Function() action,
      ) async {
        try {
          await action();
        } catch (failure) {
          recoveryError ??= failure;
        }
      }

      await attemptRecovery(() async {
        if (newKotlinUri != null) {
          await _gateway.delete(newKotlinUri);
        } else if (moveKotlin && newKotlinDirectoryUri != null) {
          final partiallyCreated = await _gateway.child(
            rootUri,
            newKotlinPath.split('/'),
          );
          if (partiallyCreated != null && !partiallyCreated.isDirectory) {
            await _gateway.delete(partiallyCreated.uri);
          }
        }
      });

      if (oldKotlinDeleted) {
        await attemptRecovery(() async {
          final oldSnapshot = snapshots.firstWhere(
            (snapshot) => snapshot.path == oldKotlinPath,
          );
          final existingOldFile = await _gateway.child(
            rootUri,
            oldKotlinPath.split('/'),
          );
          if (existingOldFile == null) {
            await _gateway.createText(
              oldSnapshot.directoryUri,
              'MainActivity.kt',
              oldSnapshot.original,
            );
          } else {
            final existingContent = await _gateway.readText(
              existingOldFile.uri,
            );
            if (existingContent != oldSnapshot.original) {
              await _gateway.writeText(
                oldSnapshot.directoryUri,
                'MainActivity.kt',
                oldSnapshot.original,
              );
            }
          }
        });
      }

      for (final snapshot in written.reversed) {
        await attemptRecovery(() async {
          await _gateway.writeText(
            snapshot.directoryUri,
            snapshot.fileName,
            snapshot.original,
          );
        });
      }

        await attemptRecovery(() async {
          await _removeEmptyCreatedDirectories(
            _gateway,
            createdKotlinDirectoryUris,
          );
        });
      if (recoveryError != null) {
        throw StateError(
          'Project metadata update failed ($error); '
          'recovery also failed ($recoveryError).',
        );
      }

      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  String _transform(
    String path,
    String source, {
    required ProjectMetadata current,
    required ProjectMetadata next,
    required String oldApplicationId,
    required String newApplicationId,
  }) {
    final oldDisplay = current.displayName.trim();
    final newDisplay = next.displayName.trim();
    final oldPackage = current.packageName;
    final newPackage = next.packageName;
    final oldDartPackageName = current.dartPackageName;
    final newDartPackageName = next.dartPackageName;
    final oldOrganization = current.organization;
    final newOrganization = next.organization;

    switch (path) {
      case 'pubspec.yaml':
        if (oldDartPackageName == null ||
            newDartPackageName == null ||
            oldDartPackageName == newDartPackageName) {
          return source;
        }
        return _replace(
          source,
          'name: $oldDartPackageName',
          'name: $newDartPackageName',
        );

      case 'android/app/build.gradle.kts':
        var text = _replace(
          source,
          'namespace = "$oldApplicationId"',
          'namespace = "$newApplicationId"',
        );
        return _replace(
          text,
          'applicationId = "$oldApplicationId"',
          'applicationId = "$newApplicationId"',
        );

      case 'android/app/src/main/AndroidManifest.xml':
        return _replace(
          source,
          'android:label="${_xml(oldDisplay)}"',
          'android:label="${_xml(newDisplay)}"',
        );

      case _ when path.endsWith('/MainActivity.kt'):
        return _replace(
          source,
          'package $oldApplicationId',
          'package $newApplicationId',
        );

      case 'ios/Runner/Info.plist':
        final pattern = RegExp(
          r'(<key>CFBundleName</key>\s*<string>)([^<]*)(</string>)',
        );
        final matches = pattern.allMatches(source).toList();
        if (matches.length != 1 ||
            matches.single.group(2) != oldDisplay) {
          throw const FormatException(
            'Unexpected iOS CFBundleName field.',
          );
        }
        return source.replaceFirstMapped(
          pattern,
          (match) =>
              '${match.group(1)}${_xml(newDisplay)}${match.group(3)}',
        );

      case 'macos/Runner/Info.plist':
        final pattern = RegExp(
          r'(<key>CFBundleDisplayName</key>\s*<string>)([^<]*)(</string>)',
        );
        final matches = pattern.allMatches(source).toList();
        if (matches.length != 1 || matches.single.group(2) != oldDisplay) {
          throw const FormatException(
            'Unexpected macOS CFBundleDisplayName field.',
          );
        }
        return source.replaceFirstMapped(
          pattern,
          (match) =>
              '${match.group(1)}${_xml(newDisplay)}${match.group(3)}',
        );

      case 'ios/Runner.xcodeproj/project.pbxproj':
        return _replaceBundleIds(
          source,
          oldApplicationId,
          newApplicationId,
          6,
        );

      case 'macos/Runner.xcodeproj/project.pbxproj':
        return _replaceBundleIds(
          source,
          oldApplicationId,
          newApplicationId,
          3,
        );

      case '.idea/modules.xml':
        return _replace(
          source,
          oldPackage,
          newPackage,
          expectedCount: 4,
        );

      case 'linux/CMakeLists.txt':
        var text = _replace(
          source,
          'set(BINARY_NAME "$oldPackage")',
          'set(BINARY_NAME "$newPackage")',
        );
        return _replace(
          text,
          'set(APPLICATION_ID "$oldApplicationId")',
          'set(APPLICATION_ID "$newApplicationId")',
        );

      case 'linux/runner/my_application.cc':
        return _replace(
          source,
          'gtk_window_set_title(window, "${_cpp(oldDisplay)}");',
          'gtk_window_set_title(window, "${_cpp(newDisplay)}");',
        );

      case 'macos/Runner/Configs/AppInfo.xcconfig':
        var text = _replace(
          source,
          'PRODUCT_NAME = $oldPackage',
          'PRODUCT_NAME = $newPackage',
        );
        text = _replace(
          text,
          'PRODUCT_BUNDLE_IDENTIFIER = $oldApplicationId',
          'PRODUCT_BUNDLE_IDENTIFIER = $newApplicationId',
        );
        return _replace(
          text,
          'Copyright © 2026 $oldOrganization.',
          'Copyright © 2026 $newOrganization.',
        );

      case 'macos/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme':
        return _replace(
          source,
          '$oldPackage.app',
          '$newPackage.app',
          expectedCount: 5,
        );

      case 'README.md':
        return _replace(
          source,
          '# $oldDisplay',
          '# $newDisplay',
        );

      case 'web/index.html':
        var text = _replace(
          source,
          'name="apple-mobile-web-app-title" content="${_html(oldDisplay)}"',
          'name="apple-mobile-web-app-title" content="${_html(newDisplay)}"',
        );
        return _replace(
          text,
          '<title>${_html(oldDisplay)}</title>',
          '<title>${_html(newDisplay)}</title>',
        );

      case 'web/manifest.json':
        final decoded = jsonDecode(source);
        if (decoded is! Map<String, dynamic> ||
            decoded['name'] != oldDisplay ||
            decoded['short_name'] != oldDisplay) {
          throw const FormatException(
            'Unexpected Flutter web manifest structure.',
          );
        }
        decoded['name'] = newDisplay;
        decoded['short_name'] = newDisplay;
        return '${const JsonEncoder.withIndent('  ').convert(decoded)}\n';

      case 'windows/CMakeLists.txt':
        var text = _replace(
          source,
          'project($oldPackage LANGUAGES CXX)',
          'project($newPackage LANGUAGES CXX)',
        );
        return _replace(
          text,
          'set(BINARY_NAME "$oldPackage")',
          'set(BINARY_NAME "$newPackage")',
        );

      case 'windows/runner/main.cpp':
        return _replace(
          source,
          'window.Create(L"${_cpp(oldDisplay)}"',
          'window.Create(L"${_cpp(newDisplay)}"',
        );

      case 'windows/runner/Runner.rc':
        var text = _replaceResource(source, 'CompanyName', newOrganization);
        text = _replaceResource(text, 'FileDescription', newDisplay);
        text = _replaceResource(text, 'InternalName', newPackage);
        text = _replaceCopyright(text, oldOrganization, newOrganization);
        text = _replaceResource(text, 'OriginalFilename', '$newPackage.exe');
        return _replaceResource(text, 'ProductName', newDisplay);

      default:
        throw StateError('Unrecognized metadata target: $path');
    }
  }

  String _replaceBundleIds(
    String source,
    String oldId,
    String newId,
    int expectedCount,
  ) {
    final pattern = RegExp(
      '(PRODUCT_BUNDLE_IDENTIFIER\\s*=\\s*)'
      '${RegExp.escape(oldId)}(\\.RunnerTests)?;',
    );
    final matches = pattern.allMatches(source).toList();

    if (matches.length != expectedCount) {
      throw FormatException(
        'Unexpected Xcode bundle identifier count: ${matches.length}.',
      );
    }

    return source.replaceAllMapped(
      pattern,
      (match) =>
          '${match.group(1)}$newId${match.group(2) ?? ''};',
    );
  }

  String _replaceResource(
    String source,
    String key,
    String value,
  ) {
    final pattern = RegExp(
      '(VALUE\\s+"${RegExp.escape(key)}"\\s*,\\s*")([^"]*)(")',
    );
    final matches = pattern.allMatches(source).toList();

    if (matches.length != 1) {
      throw FormatException('Unexpected Windows resource field: $key');
    }

    return source.replaceFirstMapped(
      pattern,
      (match) =>
          '${match.group(1)}${_rc(value)}${match.group(3)}',
    );
  }

  String _replaceCopyright(
    String source,
    String oldOrganization,
    String newOrganization,
  ) {
    const key = 'LegalCopyright';
    final pattern = RegExp(
      r'(VALUE\s+"LegalCopyright"\s*,\s*")([^"]*)(")',
    );
    final matches = pattern.allMatches(source).toList();

    if (matches.length != 1) {
      throw const FormatException(
        'Unexpected Windows LegalCopyright field.',
      );
    }

    final oldValue = matches.single.group(2)!;
    final prefix = 'Copyright (C) 2026 $oldOrganization.';
    if (!oldValue.startsWith(prefix)) {
      throw const FormatException(
        'Unexpected Windows LegalCopyright value.',
      );
    }

    final newValue = oldValue.replaceFirst(
      oldOrganization,
      newOrganization,
    );

    return source.replaceFirstMapped(
      pattern,
      (match) =>
          '${match.group(1)}${_rc(newValue)}${match.group(3)}',
    );
  }

  String _replace(
    String source,
    String expected,
    String replacement, {
    int expectedCount = 1,
  }) {
    final count = expected.isEmpty
        ? 0
        : source.split(expected).length - 1;

    if (count != expectedCount) {
      throw FormatException(
        'Unexpected occurrence count for marker: $expected',
      );
    }

    return source.replaceAll(expected, replacement);
  }

  String _kotlinPath(String organization, String packageName) {
    final organizationPath = organization.split('.').join('/');
    return 'android/app/src/main/kotlin/'
        '$organizationPath/$packageName/MainActivity.kt';
  }

    String _xml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  String _html(String value) => _xml(value);

  String _cpp(String value) => value
      .replaceAll('\\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r');

  String _rc(String value) => value
      .replaceAll('\\', r'\\')
      .replaceAll('"', r'\"');
}

class FlutterProjectMetadataUpdate {
  FlutterProjectMetadataUpdate._({
    required SafWorkspaceGateway gateway,
    required String rootUri,
    required List<_FileSnapshot> snapshots,
    required List<_FileSnapshot> written,
    required String oldKotlinPath,
    required bool oldKotlinDeleted,
    required String? newKotlinUri,
    required String newKotlinPath,
    required List<String> createdKotlinDirectoryUris,
    required String oldKotlinDirectoryUri,
    required String oldKotlinFileName,
  })  : _gateway = gateway,
        _rootUri = rootUri,
        _snapshots = snapshots,
        _written = written,
        _oldKotlinPath = oldKotlinPath,
        _oldKotlinDeleted = oldKotlinDeleted,
        _newKotlinUri = newKotlinUri,
        _newKotlinPath = newKotlinPath,
        _createdKotlinDirectoryUris = createdKotlinDirectoryUris,
        _oldKotlinDirectoryUri = oldKotlinDirectoryUri,
        _oldKotlinFileName = oldKotlinFileName;

  final SafWorkspaceGateway _gateway;
  final String _rootUri;
  final List<_FileSnapshot> _snapshots;
  final List<_FileSnapshot> _written;
  final String _oldKotlinPath;
  final bool _oldKotlinDeleted;
  final String? _newKotlinUri;
  final String _newKotlinPath;
  final List<String> _createdKotlinDirectoryUris;
  final String _oldKotlinDirectoryUri;
  final String _oldKotlinFileName;

  bool _rolledBack = false;

  Future<void> rollback() async {
    if (_rolledBack) return;

    Object? firstError;

    try {
      if (_newKotlinUri != null) {
        final existingNewFile = await _gateway.child(
          _rootUri,
          _newKotlinPath.split('/'),
        );
        if (existingNewFile != null) {
          await _gateway.delete(existingNewFile.uri);
        }
      }
    } catch (error) {
      firstError ??= error;
    }

    if (_oldKotlinDeleted) {
      try {
        final original = _snapshots.firstWhere(
          (snapshot) => snapshot.path == _oldKotlinPath,
        );
        final existingOldFile = await _gateway.child(
          _rootUri,
          _oldKotlinPath.split('/'),
        );
        if (existingOldFile == null) {
          await _gateway.createText(
            _oldKotlinDirectoryUri,
            _oldKotlinFileName,
            original.original,
          );
        } else {
          final existingContent = await _gateway.readText(
            existingOldFile.uri,
          );
          if (existingContent != original.original) {
            await _gateway.writeText(
              _oldKotlinDirectoryUri,
              _oldKotlinFileName,
              original.original,
            );
          }
        }
      } catch (error) {
        firstError ??= error;
      }
    }

    for (final snapshot in _written.reversed) {
      try {
        await _gateway.writeText(
          snapshot.directoryUri,
          snapshot.fileName,
          snapshot.original,
        );
      } catch (error) {
        firstError ??= error;
      }
    }

      if (firstError == null &&
          _createdKotlinDirectoryUris.isNotEmpty) {
        try {
          await _removeEmptyCreatedDirectories(
            _gateway,
            _createdKotlinDirectoryUris,
          );
        } catch (error) {
          firstError ??= error;
        }
      }

      if (firstError != null) {
        throw StateError('Project metadata rollback failed: $firstError');
      }

    _rolledBack = true;
  }
}

class _FileSnapshot {
  const _FileSnapshot({
    required this.path,
    required this.uri,
    required this.directoryUri,
    required this.fileName,
    required this.original,
    required this.updated,
  });

  final String path;
  final String uri;
  final String directoryUri;
  final String fileName;
  final String original;
  final String updated;
}
