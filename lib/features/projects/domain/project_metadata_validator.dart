import 'flutter_project_installation.dart';
import 'dart_package_name_validator.dart';

/// Identifies the metadata field that failed validation.
enum ProjectMetadataField {
  displayName,
  directoryName,
  packageName,
  organization,
  dartPackageName,
}

/// Contains field-level validation results without UI-specific messages.
class ProjectMetadataValidationResult {
  ProjectMetadataValidationResult._(Set<ProjectMetadataField> invalidFields)
      : invalidFields = Set<ProjectMetadataField>.unmodifiable(invalidFields);

  final Set<ProjectMetadataField> invalidFields;

  bool get isValid => invalidFields.isEmpty;

  bool hasError(ProjectMetadataField field) => invalidFields.contains(field);
}

/// Validates metadata required to create a Flutter application.
class ProjectMetadataValidator {
  const ProjectMetadataValidator();

  static final RegExp _controlCharacters = RegExp(r'[\x00-\x1F\x7F]');
  static final RegExp _directoryNamePattern =
      RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,49}$');
  static final RegExp _organizationSegmentPattern =
      RegExp(r'^[a-z][a-z0-9_]*$');
  static final RegExp _packageNamePattern =
      RegExp(r'^[a-z][a-z0-9_]*$');

  ProjectMetadataValidationResult validate(ProjectMetadata metadata) {
    return _validate(metadata, requireDartPackageName: false);
  }

  /// Validates all fields required to create a new Flutter project.
  ProjectMetadataValidationResult validateForCreation(
    ProjectMetadata metadata,
  ) {
    return _validate(metadata, requireDartPackageName: true);
  }

  ProjectMetadataValidationResult _validate(
    ProjectMetadata metadata, {
    required bool requireDartPackageName,
  }) {
    final invalidFields = <ProjectMetadataField>{};

    if (!_isValidDisplayName(metadata.displayName)) {
      invalidFields.add(ProjectMetadataField.displayName);
    }

    if (!_isValidDirectoryName(metadata.directoryName)) {
      invalidFields.add(ProjectMetadataField.directoryName);
    }

    if (!_isValidPackageName(metadata.packageName)) {
      invalidFields.add(ProjectMetadataField.packageName);
    }

    if (!_isValidOrganization(metadata.organization)) {
      invalidFields.add(ProjectMetadataField.organization);
    }
    final dartPackageName = metadata.dartPackageName;
    if ((requireDartPackageName && dartPackageName == null) ||
        (dartPackageName != null &&
            !_isValidDartPackageName(dartPackageName))) {
      invalidFields.add(ProjectMetadataField.dartPackageName);
    }

    return ProjectMetadataValidationResult._(invalidFields);
  }

  bool _isValidDisplayName(String value) {
    final normalized = value.trim();

    return normalized.isNotEmpty &&
        normalized.length <= 50 &&
        !_controlCharacters.hasMatch(normalized) &&
        !normalized.contains('/') &&
        !normalized.contains(String.fromCharCode(92));
  }

  bool _isValidDirectoryName(String value) {
    return value != '.' &&
        value != '..' &&
        _directoryNamePattern.hasMatch(value);
  }

  bool _isValidPackageName(String value) {
    return value.length <= 50 &&
        _packageNamePattern.hasMatch(value);
  }

  bool _isValidDartPackageName(String value) {
    return value.length <= 50 &&
        DartPackageNameValidator.isValid(value);
  }

  bool _isValidOrganization(String value) {
    if (value.isEmpty || value.length > 255) return false;

    final segments = value.split('.');
    if (segments.length < 2) return false;

    return segments.every(
      (segment) => _organizationSegmentPattern.hasMatch(segment),
    );
  }
}
