// ignore_for_file: prefer_initializing_formals

import 'dart:typed_data';

import '../data/saf_workspace_gateway.dart';
import '../domain/flutter_project_installation.dart';
import '../domain/flutter_template_validator.dart';
import '../domain/project_metadata_validator.dart';
import '../domain/project_technical_metadata.dart';
import '../domain/template_extraction.dart';

typedef ProjectRecentRegistrar = Future<void> Function({
  required String projectName,
  required String projectUri,
  required String folderName,
  required String organization,
  required String packageName,
  ProjectTechnicalMetadata? technicalMetadata,
});

/// Coordinates validation, extraction, verification and recent registration.
class FlutterProjectInstallationCoordinator
    implements FlutterProjectInstaller {
  FlutterProjectInstallationCoordinator({
    required FlutterTemplateSource templateSource,
    required FlutterTemplateValidator templateValidator,
    required TemplateExtractor extractor,
    required SafWorkspaceGateway workspaceGateway,
    required SafFileManagerGateway fileManagerGateway,
    required ProjectRecentRegistrar registerRecentProject,
    ProjectMetadataValidator metadataValidator =
        const ProjectMetadataValidator(),
  })  : _templateSource = templateSource,
        _templateValidator = templateValidator,
        _extractor = extractor,
        _workspaceGateway = workspaceGateway,
        _fileManagerGateway = fileManagerGateway,
        _registerRecentProject = registerRecentProject,
        _metadataValidator = metadataValidator;

  final FlutterTemplateSource _templateSource;
  final FlutterTemplateValidator _templateValidator;
  final TemplateExtractor _extractor;
  final SafWorkspaceGateway _workspaceGateway;
  final SafFileManagerGateway _fileManagerGateway;
  final ProjectRecentRegistrar _registerRecentProject;
  final ProjectMetadataValidator _metadataValidator;

  static const Set<String> _requiredDirectories = {
    'android',
    'ios',
    'web',
    'windows',
    'linux',
    'macos',
  };

  static const Set<String> _requiredFiles = {
    'pubspec.yaml',
    '.metadata',
    'analysis_options.yaml',
    'lib/main.dart',
    'android/app/src/main/AndroidManifest.xml',
    'android/gradlew',
    'android/gradle/wrapper/gradle-wrapper.jar',
    'ios/Runner.xcodeproj/project.pbxproj',
    'web/index.html',
    'windows/CMakeLists.txt',
    'windows/runner/main.cpp',
    'linux/CMakeLists.txt',
    'linux/runner/main.cc',
    'macos/Runner.xcodeproj/project.pbxproj',
    'macos/Runner/Info.plist',
  };

  @override
  Future<ProjectInstallResult> install(
    ProjectMetadata metadata, {
    required String destinationDirectoryUri,
    void Function(double progress)? onProgress,
  }) async {
    void report(double value) => onProgress?.call(value);

    if (!_metadataValidator.validateForCreation(metadata).isValid) {
      return const ProjectInstallResult.failure(
        ProjectInstallError.invalidMetadata,
      );
    }
    report(0.05);

    if (!_isSafContentUri(destinationDirectoryUri)) {
      return const ProjectInstallResult.failure(
        ProjectInstallError.destinationUnavailable,
      );
    }

    try {
      if (!await _workspaceGateway.hasPersistedAccess(
        destinationDirectoryUri,
      )) {
        return const ProjectInstallResult.failure(
          ProjectInstallError.destinationUnavailable,
        );
      }

      final destination = await _fileManagerGateway.stat(
        destinationDirectoryUri,
      );
      if (destination == null ||
          destination.uri != destinationDirectoryUri ||
          !destination.isDirectory) {
        return const ProjectInstallResult.failure(
          ProjectInstallError.destinationUnavailable,
        );
      }

      final existing = await _workspaceGateway.child(
        destinationDirectoryUri,
        [metadata.directoryName],
      );
      if (existing != null) {
        return const ProjectInstallResult.failure(
          ProjectInstallError.destinationConflict,
        );
      }
    } catch (_) {
      return const ProjectInstallResult.failure(
        ProjectInstallError.destinationUnavailable,
      );
    }
    report(0.15);

    late final List<int> archiveBytes;
    try {
      archiveBytes = await _templateSource.loadTemplate();
    } catch (_) {
      return const ProjectInstallResult.failure(
        ProjectInstallError.templateUnavailable,
      );
    }
    report(0.25);

    late final FlutterTemplateValidationResult validation;
    try {
      validation = _templateValidator.validate(archiveBytes);
    } catch (_) {
      return const ProjectInstallResult.failure(
        ProjectInstallError.invalidTemplate,
      );
    }

    final template = validation.template;
    if (!validation.isValid || template == null) {
      return const ProjectInstallResult.failure(
        ProjectInstallError.invalidTemplate,
      );
    }
    report(0.35);

    SafWorkspaceEntry? createdDirectory;

    try {
      createdDirectory = await _fileManagerGateway.createDirectory(
        destinationDirectoryUri,
        metadata.directoryName,
      );

      if (!_isSafContentUri(createdDirectory.uri) ||
          !createdDirectory.isDirectory ||
          createdDirectory.name != metadata.directoryName) {
        throw const _InstallationFailure(
          ProjectInstallError.storageFailure,
        );
      }
      report(0.45);
        final mediaScanProtectionApplied =
            await _ensureMediaScanProtection(createdDirectory.uri);


      await _extractor.extract(
        template,
        destinationDirectoryUri: createdDirectory.uri,
        metadata: metadata,
        onProgress: (extractionProgress) {
          final normalizedProgress =
              extractionProgress.clamp(0.0, 1.0).toDouble();
          report(0.45 + normalizedProgress * 0.40);
        },
      );
      report(0.85);

      final verified = await _verifyInstalledProject(
        createdDirectory.uri,
      );
      if (!verified) {
        throw const _InstallationFailure(
          ProjectInstallError.verificationFailed,
        );
      }
      report(0.95);

      try {
        await _registerRecentProject(
          projectName: metadata.displayName.trim(),
          projectUri: createdDirectory.uri,
          folderName: metadata.directoryName,
          organization: metadata.organization,
          packageName: metadata.packageName,
          technicalMetadata: null,
        );
      } catch (_) {
        throw const _InstallationFailure(
          ProjectInstallError.recentRegistrationFailed,
        );
      }

      report(1);
      return ProjectInstallResult.success(
        projectName: metadata.displayName.trim(),
        projectUri: createdDirectory.uri,
        folderName: metadata.directoryName,
        organization: metadata.organization,
        packageName: metadata.packageName,
        mediaScanProtectionWarning: !mediaScanProtectionApplied,
      );
    } catch (error) {
      final failure = error is _InstallationFailure
          ? error.error
          : ProjectInstallError.storageFailure;

      final cleanupUri = createdDirectory?.uri ??
          (error is SafGatewayRecoveryException &&
                  error.operation == 'createDirectory'
              ? error.recoveryUri
              : null);
      final cleanupError = cleanupUri == null
          ? null
          : await _cleanupProject(cleanupUri);
      final recoveryError = cleanupError == null
          ? null
          : _ProjectInstallRecoveryException(
              operationError: error,
              recoveryError: cleanupError,
            );

      return ProjectInstallResult.failure(
        failure,
        recoveryError: recoveryError,
      );
    }
  }

  Future<bool> _ensureMediaScanProtection(String projectUri) async {
    try {
      final children = await _fileManagerGateway.listChildren(projectUri);

      for (final child in children) {
        if (child.name == '.nomedia') {
          return !child.isDirectory;
        }
      }

      final marker = await _fileManagerGateway.createFileBytes(
        projectUri,
        '.nomedia',
        Uint8List(0),
        mimeType: 'application/octet-stream',
      );

      return marker.name == '.nomedia' && !marker.isDirectory;
    } catch (_) {
      // Gallery protection is best-effort; project creation must continue.
      return false;
    }
  }

  Future<bool> _verifyInstalledProject(String projectUri) async {
    final directories = <String>{};
    final files = <String>{};

    Future<void> collect(String parentUri, String parentPath) async {
      final children = await _fileManagerGateway.listChildren(parentUri);

      for (final child in children) {
        if (child.name.isEmpty ||
            child.name.contains('/') ||
            child.name.contains('\\')) {
          throw const FormatException('Invalid storage entry name.');
        }

        final path = parentPath.isEmpty
            ? child.name
            : '$parentPath/${child.name}';

        if (child.isDirectory) {
          directories.add(path);
          await collect(child.uri, path);
        } else {
          files.add(path);
        }
      }
    }

    try {
      await collect(projectUri, '');
    } catch (_) {
      return false;
    }

    return _requiredDirectories.every(directories.contains) &&
        _requiredFiles.every(files.contains);
  }

  Future<Object?> _cleanupProject(String projectUri) async {
    if (!_isSafContentUri(projectUri)) {
      return StateError('The created project URI is invalid.');
    }

    try {
      final root = await _fileManagerGateway.stat(projectUri);
      if (root == null) return null;
      if (root.uri != projectUri) {
        throw StateError('The storage provider returned a mismatched URI.');
      }

      Future<void> deleteRecursively(SafWorkspaceEntry entry) async {
        if (!_isSafContentUri(entry.uri)) {
          throw StateError('An invalid URI was returned during cleanup.');
        }

        if (entry.isDirectory) {
          final children = await _fileManagerGateway.listChildren(entry.uri);
          for (final child in children) {
            await deleteRecursively(child);
          }
        }

        await _fileManagerGateway.delete(entry.uri);
      }

      await deleteRecursively(root);

      final remaining = await _fileManagerGateway.stat(projectUri);
      if (remaining != null) {
        return StateError('The incomplete project folder still exists.');
      }

      return null;
    } catch (error) {
      return error;
    }
  }

  bool _isSafContentUri(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.scheme == 'content' &&
        uri.authority.isNotEmpty;
  }
}

class _InstallationFailure implements Exception {
  const _InstallationFailure(this.error);

  final ProjectInstallError error;
}

class _ProjectInstallRecoveryException implements Exception {
  const _ProjectInstallRecoveryException({
    required this.operationError,
    required this.recoveryError,
  });

  final Object operationError;
  final Object recoveryError;

  @override
  String toString() =>
      'Installation failed: $operationError; project cleanup also failed: '
      '$recoveryError';
}
