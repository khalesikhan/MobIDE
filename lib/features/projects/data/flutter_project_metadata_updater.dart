import '../domain/project_technical_metadata.dart';
import '../domain/project_technical_metadata_update.dart';
import '../domain/project_technical_metadata_update_validator.dart';
import 'saf_workspace_gateway.dart';

const _kotlinRoot = 'android/app/src/main/kotlin';

Future<void> _removeEmptyCreatedDirectories(
  SafWorkspaceGateway gateway,
  List<String> directoryUris,
) async {
  if (directoryUris.isEmpty) return;

  if (gateway is! SafFileManagerGateway) {
    throw StateError(
      'The workspace gateway cannot inspect directories.',
    );
  }

  for (final uri in directoryUris.reversed.toList()) {
    final children = await gateway.listChildren(uri);
    if (children.isNotEmpty) {
      throw StateError('Created Kotlin directory is not empty: $uri');
    }

    await gateway.delete(uri);
    directoryUris.remove(uri);
  }
}

class FlutterProjectMetadataUpdater {
  const FlutterProjectMetadataUpdater({
    required SafWorkspaceGateway gateway,
    ProjectTechnicalMetadataUpdateValidator validator =
        const ProjectTechnicalMetadataUpdateValidator(),
  })  : _gateway = gateway,
        _validator = validator;

  final SafWorkspaceGateway _gateway;
  final ProjectTechnicalMetadataUpdateValidator _validator;

  Future<FlutterProjectMetadataUpdate> update({
    required String rootUri,
    required ProjectTechnicalMetadata current,
    required ProjectTechnicalMetadataUpdate changes,
  }) async {
    final validation = _validator.validate(changes);
    if (!validation.isValid) {
      throw ArgumentError.value(
        validation.invalidFields,
        'changes',
        'Invalid technical metadata values.',
      );
    }

    if (!changes.hasChanges) {
      return FlutterProjectMetadataUpdate._(
        gateway: _gateway,
        rootUri: rootUri,
        snapshots: const [],
        oldKotlinPath: null,
        oldKotlinDirectoryUri: null,
        oldKotlinFileName: null,
        newKotlinPath: current.kotlinSourcePath,
      );
    }

    final snapshots = <_FileSnapshot>[];
    String? oldKotlinPath;
    String? oldKotlinDirectoryUri;
    String? oldKotlinFileName;
    String? newKotlinPath;
    var oldKotlinDeleteAttempted = false;
    var newKotlinCreationAttempted = false;
    String? newKotlinFileUri;
    var ensureKotlinDirectoryAttempted = false;
    final missingKotlinDirectoryPrefixes = <List<String>>[];
    final createdDirectoryUris = <String>[];
    Object? kotlinDirectoryDiscoveryError;

    Future<void> addSnapshot(
      String path,
      String Function(String source) transform,
    ) async {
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

      final original = await _gateway.readText(entry.uri);
      final updated = transform(original);

      snapshots.add(
        _FileSnapshot(
          path: path,
          uri: entry.uri,
          directoryUri: parent?.uri ?? rootUri,
          fileName: segments.last,
          original: original,
          updated: updated,
        ),
      );
    }

    String replaceIdentifier(
      String source, {
      required String key,
      required String oldValue,
      required String newValue,
      required String path,
    }) {
      final pattern = RegExp(
        '(\\b${RegExp.escape(key)}\\s*=\\s*)'
        '(["\\x27])${RegExp.escape(oldValue)}\\2',
      );
      final matches = pattern.allMatches(source).toList();

      if (matches.length != 1) {
        throw FormatException(
          'Expected exactly one $key value in $path; '
          'found ${matches.length}.',
        );
      }

      return source.replaceFirstMapped(
        pattern,
        (match) => '${match.group(1)}'
            '${match.group(2)}$newValue${match.group(2)}',
      );
    }

    String replaceBundleIdentifier(
      String source, {
      required String oldValue,
      required String newValue,
      required String path,
    }) {
      final pattern = RegExp(
        '(PRODUCT_BUNDLE_IDENTIFIER\\s*=\\s*)'
        '${RegExp.escape(oldValue)}(\\.RunnerTests)?(\\s*;)',
      );
      final matches = pattern.allMatches(source).toList();

      if (matches.isEmpty) {
        throw FormatException(
          'Bundle identifier was not found in $path.',
        );
      }

      return source.replaceAllMapped(
        pattern,
        (match) =>
            '${match.group(1)}$newValue${match.group(2) ?? ''}'
            '${match.group(3)}',
      );
    }

    String replaceSimpleAssignment(
      String source, {
      required String key,
      required String oldValue,
      required String newValue,
      required String path,
    }) {
      final pattern = RegExp(
        '(\\b${RegExp.escape(key)}\\s*\\(\\s*")'
        '${RegExp.escape(oldValue)}(")',
      );
      final matches = pattern.allMatches(source).toList();

      if (matches.length != 1) {
        throw FormatException(
          'Expected exactly one $key value in $path; '
          'found ${matches.length}.',
        );
      }

      return source.replaceFirstMapped(
        pattern,
        (match) => '${match.group(1)}$newValue${match.group(2)}',
      );
    }

    String validateKotlinPath(String path, String packageName) {
      if (path.startsWith('/') ||
          path.contains('\\') ||
          path.split('/').any(
                (part) => part.isEmpty || part == '.' || part == '..',
              ) ||
          !path.startsWith('$_kotlinRoot/')) {
        throw StateError('The extracted Kotlin source path is invalid.');
      }

      final relative = path.substring(_kotlinRoot.length + 1);
      final parts = relative.split('/');
      if (parts.length < 2 || !parts.last.endsWith('.kt')) {
        throw StateError('The extracted Kotlin source path is invalid.');
      }

      final packagePath = parts.take(parts.length - 1).join('/');
      final expectedPackagePath = packageName.split('.').join('/');

      if (packagePath != expectedPackagePath) {
        throw StateError(
          'The extracted Kotlin path does not match its package declaration.',
        );
      }

      return parts.last;
    }

    try {
      // Dart package name: pubspec.yaml only.
      if (changes.dartPackageName != null &&
          changes.dartPackageName != current.dartPackageName) {
        final oldValue = current.dartPackageName;
        if (oldValue == null) {
          throw StateError('The current Dart package name is unknown.');
        }

        await addSnapshot('pubspec.yaml', (source) {
          final pattern = RegExp(
            r'(^\s*name:\s*)' + RegExp.escape(oldValue) + r'(\s*(?:#.*)?$)',
            multiLine: true,
          );
          if (pattern.allMatches(source).length != 1) {
            throw FormatException(
              'Expected exactly one pubspec package name.',
            );
          }
          return source.replaceFirstMapped(
            pattern,
            (match) =>
                '${match.group(1)}${changes.dartPackageName}${match.group(2)}',
          );
        });
      }

      final androidNamespaceChanged =
          changes.androidNamespace != null &&
              changes.androidNamespace != current.androidNamespace;
      final androidApplicationIdChanged =
          changes.androidApplicationId != null &&
              changes.androidApplicationId != current.androidApplicationId;

      if (androidNamespaceChanged || androidApplicationIdChanged) {
        final oldNamespace = current.androidNamespace;
        final oldApplicationId = current.androidApplicationId;

        if (androidNamespaceChanged && oldNamespace == null) {
          throw StateError('The current Android namespace is unknown.');
        }
        if (androidApplicationIdChanged && oldApplicationId == null) {
          throw StateError('The current Android applicationId is unknown.');
        }

        const gradleKts = 'android/app/build.gradle.kts';
        const gradleGroovy = 'android/app/build.gradle';

        var gradlePath = gradleKts;
        var gradleEntry = await _gateway.child(
          rootUri,
          gradleKts.split('/'),
        );

        if (gradleEntry == null || gradleEntry.isDirectory) {
          gradlePath = gradleGroovy;
          gradleEntry = await _gateway.child(
            rootUri,
            gradleGroovy.split('/'),
          );
        }

        if (gradleEntry == null || gradleEntry.isDirectory) {
          throw StateError('Android Gradle file is unavailable.');
        }

        var gradleSource = await _gateway.readText(gradleEntry.uri);

        if (androidNamespaceChanged) {
          gradleSource = replaceIdentifier(
            gradleSource,
            key: 'namespace',
            oldValue: oldNamespace!,
            newValue: changes.androidNamespace!,
            path: gradlePath,
          );
        }

        if (androidApplicationIdChanged) {
          gradleSource = replaceIdentifier(
            gradleSource,
            key: 'applicationId',
            oldValue: oldApplicationId!,
            newValue: changes.androidApplicationId!,
            path: gradlePath,
          );
        }

        final parent = await _gateway.child(
          rootUri,
          const ['android', 'app'],
        );
        if (parent == null || !parent.isDirectory) {
          throw StateError('Android app directory is unavailable.');
        }

        snapshots.add(
          _FileSnapshot(
            path: gradlePath,
            uri: gradleEntry.uri,
            directoryUri: parent.uri,
            fileName: gradlePath.split('/').last,
            original: await _gateway.readText(gradleEntry.uri),
            updated: gradleSource,
          ),
        );
      }

      // Kotlin package: use the extracted path and preserve the filename.
      if (changes.kotlinPackage != null &&
          changes.kotlinPackage != current.kotlinPackage) {
        final oldPackage = current.kotlinPackage;
        final sourcePath = current.kotlinSourcePath;

        if (oldPackage == null || sourcePath == null) {
          throw StateError(
            'Kotlin package cannot be changed because its source path '
            'or current package is unknown.',
          );
        }

        final fileName = validateKotlinPath(sourcePath, oldPackage);
        final oldSegments = sourcePath.split('/');
        final oldEntry = await _gateway.child(rootUri, oldSegments);

        if (oldEntry == null || oldEntry.isDirectory) {
          throw StateError('The extracted Kotlin source file is unavailable.');
        }

        final oldSource = await _gateway.readText(oldEntry.uri);
        final declaration = RegExp(
          r'^\s*package\s+([A-Za-z_][A-Za-z0-9_.]*)\s*$',
          multiLine: true,
        );
        final declarations = declaration.allMatches(oldSource).toList();

        if (declarations.length != 1 ||
            declarations.single.group(1) != oldPackage) {
          throw FormatException(
            'The Kotlin package declaration does not match extracted metadata.',
          );
        }

        final newPath =
            '$_kotlinRoot/${changes.kotlinPackage!.split('.').join('/')}/$fileName';
        final newSegments = newPath.split('/');
        final existingDestination = await _gateway.child(rootUri, newSegments);

        if (existingDestination != null) {
          throw StateError('The destination Kotlin file already exists.');
        }

        final newSource = oldSource.replaceFirstMapped(
          declaration,
          (match) => 'package ${changes.kotlinPackage}',
        );

        final oldParentSegments =
            oldSegments.take(oldSegments.length - 1).toList();
        final oldParent = await _gateway.child(rootUri, oldParentSegments);

        if (oldParent == null || !oldParent.isDirectory) {
          throw StateError('The original Kotlin directory is unavailable.');
        }

        oldKotlinPath = sourcePath;
        oldKotlinDirectoryUri = oldParent.uri;
        oldKotlinFileName = fileName;
        newKotlinPath = newPath;

        snapshots.add(
          _FileSnapshot(
            path: sourcePath,
            uri: oldEntry.uri,
            directoryUri: oldParent.uri,
            fileName: fileName,
            original: oldSource,
            updated: newSource,
          ),
        );
      }

      if (changes.iosBundleIdentifier != null &&
          changes.iosBundleIdentifier != current.iosBundleIdentifier) {
        final oldValue = current.iosBundleIdentifier;
        if (oldValue == null) {
          throw StateError('The current iOS bundle identifier is unknown.');
        }

        await addSnapshot(
          'ios/Runner.xcodeproj/project.pbxproj',
          (source) => replaceBundleIdentifier(
            source,
            oldValue: oldValue,
            newValue: changes.iosBundleIdentifier!,
            path: 'ios/Runner.xcodeproj/project.pbxproj',
          ),
        );
      }

      if (changes.macosBundleIdentifier != null &&
          changes.macosBundleIdentifier != current.macosBundleIdentifier) {
        final oldValue = current.macosBundleIdentifier;
        if (oldValue == null) {
          throw StateError('The current macOS bundle identifier is unknown.');
        }

        const pbxPath = 'macos/Runner.xcodeproj/project.pbxproj';
        const configPath = 'macos/Runner/Configs/AppInfo.xcconfig';

        await addSnapshot(
          pbxPath,
          (source) => replaceBundleIdentifier(
            source,
            oldValue: oldValue,
            newValue: changes.macosBundleIdentifier!,
            path: pbxPath,
          ),
        );

        await addSnapshot(configPath, (source) {
          final pattern = RegExp(
            r'(^\s*PRODUCT_BUNDLE_IDENTIFIER\s*=\s*)'
            + RegExp.escape(oldValue)
            + r'(\s*$)',
            multiLine: true,
          );
          if (pattern.allMatches(source).length != 1) {
            throw FormatException(
              'Expected exactly one macOS bundle identifier in $configPath.',
            );
          }
          return source.replaceFirstMapped(
            pattern,
            (match) =>
                '${match.group(1)}${changes.macosBundleIdentifier}${match.group(2)}',
          );
        });
      }

      if (changes.linuxApplicationId != null &&
          changes.linuxApplicationId != current.linuxApplicationId) {
        final oldValue = current.linuxApplicationId;
        if (oldValue == null) {
          throw StateError('The current Linux application ID is unknown.');
        }

        const path = 'linux/CMakeLists.txt';
        await addSnapshot(
          path,
          (source) => replaceSimpleAssignment(
            source,
            key: 'APPLICATION_ID',
            oldValue: oldValue,
            newValue: changes.linuxApplicationId!,
            path: path,
          ),
        );
      }

      // All requested files have been read and validated before the first write.
      final written = <_FileSnapshot>[];
      var rollbackUpdate = FlutterProjectMetadataUpdate._(
        gateway: _gateway,
        rootUri: rootUri,
        snapshots: snapshots,
        oldKotlinPath: oldKotlinPath,
        oldKotlinDirectoryUri: oldKotlinDirectoryUri,
        oldKotlinFileName: oldKotlinFileName,
        newKotlinPath: newKotlinPath,
      );

      try {
        for (final snapshot in snapshots) {
          if (snapshot.path == oldKotlinPath) continue;
          if (snapshot.updated == snapshot.original) continue;

          // Register before writing: a provider may partially write and then fail.
          written.add(snapshot);
          await _gateway.writeText(
            snapshot.directoryUri,
            snapshot.fileName,
            snapshot.updated,
          );
        }

        if (oldKotlinPath != null && newKotlinPath != null) {
          final oldSnapshot = snapshots.firstWhere(
            (snapshot) => snapshot.path == oldKotlinPath,
          );

          final newSegments = newKotlinPath.split('/');
          final newDirectorySegments =
              newSegments.take(newSegments.length - 1).toList();

          // Record directories that do not exist before creating the destination.
          for (var i = 1; i <= newDirectorySegments.length; i++) {
            final prefix = newDirectorySegments.take(i).toList();
            final existing = await _gateway.child(rootUri, prefix);
            if (existing == null) {
              missingKotlinDirectoryPrefixes.add(prefix);
            } else if (!existing.isDirectory) {
              throw StateError(
                'A Kotlin destination path component is not a directory.',
              );
            }
          }

          ensureKotlinDirectoryAttempted = true;
          final destinationDirectoryUri = await _gateway.ensureDirectory(
            rootUri,
            newDirectorySegments,
          );

          for (final prefix in missingKotlinDirectoryPrefixes) {
            final entry = await _gateway.child(rootUri, prefix);
            if (entry != null && entry.isDirectory) {
              createdDirectoryUris.add(entry.uri);
            }
          }

          newKotlinCreationAttempted = true;
          try {
            final created = await _gateway.createText(
              destinationDirectoryUri,
              oldKotlinFileName!,
              oldSnapshot.updated,
            );
            newKotlinFileUri = created.uri;
          } on SafGatewayRecoveryException catch (error) {
            newKotlinFileUri = error.recoveryUri;
            rethrow;
          }

          oldKotlinDeleteAttempted = true;
          await _gateway.delete(oldSnapshot.uri);
        }
      } catch (error, stackTrace) {
        // mkdirp/createText can fail after creating part of their destination.
        // Resolve the known-new paths again instead of trusting success flags.
        if (ensureKotlinDirectoryAttempted) {
          for (final prefix in missingKotlinDirectoryPrefixes) {
            try {
              final entry = await _gateway.child(rootUri, prefix);
              if (entry != null && entry.isDirectory &&
                  !createdDirectoryUris.contains(entry.uri)) {
                createdDirectoryUris.add(entry.uri);
              }
            } catch (error) {
              // Preserve discovery failures for rollback reporting.
              kotlinDirectoryDiscoveryError ??= error;
            }
          }
        }

        rollbackUpdate = FlutterProjectMetadataUpdate._(
          gateway: _gateway,
          rootUri: rootUri,
          snapshots: snapshots,
          written: written,
          oldKotlinPath: oldKotlinPath,
          oldKotlinDirectoryUri: oldKotlinDirectoryUri,
          oldKotlinFileName: oldKotlinFileName,
          newKotlinPath: newKotlinPath,
          newKotlinCreationAttempted: newKotlinCreationAttempted,
          newKotlinFileUri: newKotlinFileUri,
          oldKotlinDeleteAttempted: oldKotlinDeleteAttempted,
          createdKotlinDirectoryUris: createdDirectoryUris,
          recoveryPreparationError: kotlinDirectoryDiscoveryError,
        );

        try {
          await rollbackUpdate.rollback();
        } catch (recoveryError) {
          throw StateError(
            'Project metadata update failed ($error); '
            'recovery also failed ($recoveryError).',
          );
        }
        Error.throwWithStackTrace(error, stackTrace);
      }

      return FlutterProjectMetadataUpdate._(
        gateway: _gateway,
        rootUri: rootUri,
        snapshots: snapshots,
        written: written,
        oldKotlinPath: oldKotlinPath,
        oldKotlinDirectoryUri: oldKotlinDirectoryUri,
        oldKotlinFileName: oldKotlinFileName,
        newKotlinPath: newKotlinPath ?? current.kotlinSourcePath,
        newKotlinCreationAttempted: newKotlinCreationAttempted,
        newKotlinFileUri: newKotlinFileUri,
        oldKotlinDeleteAttempted: oldKotlinDeleteAttempted,
        createdKotlinDirectoryUris: createdDirectoryUris,
        recoveryPreparationError: kotlinDirectoryDiscoveryError,
      );
    } catch (_) {
      rethrow;
    }
  }
}

class FlutterProjectMetadataUpdate {
  FlutterProjectMetadataUpdate._({
    required SafWorkspaceGateway gateway,
    required String rootUri,
    required List<_FileSnapshot> snapshots,
    List<_FileSnapshot> written = const [],
    required String? oldKotlinPath,
    required String? oldKotlinDirectoryUri,
    required String? oldKotlinFileName,
    required String? newKotlinPath,
    bool newKotlinCreationAttempted = false,
    String? newKotlinFileUri,
    bool oldKotlinDeleteAttempted = false,
    List<String> createdKotlinDirectoryUris = const [],
    Object? recoveryPreparationError,
  })  : _gateway = gateway,
        _rootUri = rootUri,
        _snapshots = snapshots,
        _written = written,
        _oldKotlinPath = oldKotlinPath,
        _oldKotlinDirectoryUri = oldKotlinDirectoryUri,
        _oldKotlinFileName = oldKotlinFileName,
        _newKotlinPath = newKotlinPath,
        _newKotlinCreationAttempted = newKotlinCreationAttempted,
        _newKotlinFileUri = newKotlinFileUri,
        _oldKotlinDeleteAttempted = oldKotlinDeleteAttempted,
        _createdKotlinDirectoryUris = createdKotlinDirectoryUris,
        _recoveryPreparationError = recoveryPreparationError;

  final SafWorkspaceGateway _gateway;
  final String _rootUri;
  final List<_FileSnapshot> _snapshots;
  final List<_FileSnapshot> _written;
  final String? _oldKotlinPath;
  final String? _oldKotlinDirectoryUri;
  final String? _oldKotlinFileName;
  final String? _newKotlinPath;
  final bool _newKotlinCreationAttempted;
  final String? _newKotlinFileUri;
  final bool _oldKotlinDeleteAttempted;
  final List<String> _createdKotlinDirectoryUris;
  final Object? _recoveryPreparationError;

  String? get kotlinSourcePath => _newKotlinPath;

  bool _rolledBack = false;

  Future<void> rollback() async {
    if (_rolledBack) return;

    Object? firstError = _recoveryPreparationError;

    Future<void> attempt(Future<void> Function() action) async {
      try {
        await action();
      } catch (error) {
        firstError ??= error;
      }
    }

    if (_newKotlinCreationAttempted) {
      if (_newKotlinFileUri != null) {
        await attempt(() async {
          await _gateway.delete(_newKotlinFileUri!);
        });
      } else {
        firstError ??= StateError(
          'The new Kotlin file may have been created, '
          'but its recovery URI is unknown.',
        );
      }
    }

    if (_oldKotlinDeleteAttempted &&
        _oldKotlinPath != null &&
        _oldKotlinDirectoryUri != null &&
        _oldKotlinFileName != null) {
      await attempt(() async {
        final original = _snapshots.firstWhere(
          (snapshot) => snapshot.path == _oldKotlinPath,
        );
        final existing = await _gateway.child(
          _rootUri,
          _oldKotlinPath!.split('/'),
        );

        if (existing == null) {
          await _gateway.createText(
            _oldKotlinDirectoryUri!,
            _oldKotlinFileName!,
            original.original,
          );
        } else if (!existing.isDirectory) {
          final content = await _gateway.readText(existing.uri);
          if (content != original.original) {
            await _gateway.writeText(
              _oldKotlinDirectoryUri!,
              _oldKotlinFileName!,
              original.original,
            );
          }
        } else {
          throw StateError('The original Kotlin path is now a directory.');
        }
      });
    }

    for (final snapshot in _written.reversed) {
      await attempt(() async {
        await _gateway.writeText(
          snapshot.directoryUri,
          snapshot.fileName,
          snapshot.original,
        );
      });
    }

    await attempt(() async {
      await _removeEmptyCreatedDirectories(
        _gateway,
        _createdKotlinDirectoryUris,
      );
    });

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
