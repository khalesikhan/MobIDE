import 'dart:typed_data';

/// User-provided and normalized metadata for a new Flutter project.
class ProjectMetadata {
  const ProjectMetadata({
    required this.displayName,
    required this.directoryName,
    required this.packageName,
    required this.organization,
    this.dartPackageName,
  });

  final String displayName;
  final String directoryName;
  final String packageName;
  final String organization;
  /// Dart package name stored in pubspec.yaml; null when unknown.
  final String? dartPackageName;
}

/// Stable installation error codes.
/// UI layers must map these values to localized messages.
enum ProjectInstallError {
  invalidMetadata,
  templateUnavailable,
  invalidTemplate,
  destinationUnavailable,
  destinationConflict,
  storageFailure,
  verificationFailed,
  recentRegistrationFailed,
  cancelled,
  unknown,
}

/// Result of a Flutter project installation.
class ProjectInstallResult {
  const ProjectInstallResult.success({
    required this.projectName,
    required this.projectUri,
    this.folderName,
    this.organization,
    this.packageName,
    this.mediaScanProtectionWarning = false,
  }) : error = null,
       recoveryError = null;

  const ProjectInstallResult.failure(
    this.error, {
    this.recoveryError,
  })  : projectName = null,
        projectUri = null,
        folderName = null,
        organization = null,
        packageName = null,
        mediaScanProtectionWarning = false;

  final String? projectName;
  final String? projectUri;
  final String? folderName;
  final String? organization;
  final String? packageName;
  final ProjectInstallError? error;

  /// Non-null when cleanup also failed after an installation error.
  final Object? recoveryError;

  /// True when .nomedia could not be applied to the new project.
  final bool mediaScanProtectionWarning;

  bool get isSuccess => error == null;
}

/// Provides the bundled Flutter project template as ZIP bytes.
abstract interface class FlutterTemplateSource {
  Future<Uint8List> loadTemplate();
}

/// Coordinates the complete Flutter project installation process.
abstract interface class FlutterProjectInstaller {
  Future<ProjectInstallResult> install(
    ProjectMetadata metadata, {
    required String destinationDirectoryUri,
    void Function(double progress)? onProgress,
  });
}
