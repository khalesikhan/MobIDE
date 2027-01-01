import 'project_technical_metadata_update.dart';

enum ProjectTechnicalMetadataField {
  dartPackageName,
  androidNamespace,
  androidApplicationId,
  kotlinPackage,
  iosBundleIdentifier,
  macosBundleIdentifier,
  linuxApplicationId,
}

class ProjectTechnicalMetadataUpdateValidationResult {
  const ProjectTechnicalMetadataUpdateValidationResult({
    required this.invalidFields,
  });

  final Set<ProjectTechnicalMetadataField> invalidFields;

  bool get isValid => invalidFields.isEmpty;
}

class ProjectTechnicalMetadataUpdateValidator {
  const ProjectTechnicalMetadataUpdateValidator();

  ProjectTechnicalMetadataUpdateValidationResult validate(
    ProjectTechnicalMetadataUpdate update,
  ) {
    final invalid = <ProjectTechnicalMetadataField>{};

    void validateValue(
      String? value,
      ProjectTechnicalMetadataField field,
      bool Function(String) isValid,
    ) {
      if (value != null && !isValid(value)) {
        invalid.add(field);
      }
    }

    validateValue(
      update.dartPackageName,
      ProjectTechnicalMetadataField.dartPackageName,
      _isDartPackageName,
    );

    validateValue(
      update.androidNamespace,
      ProjectTechnicalMetadataField.androidNamespace,
      _isJavaPackageName,
    );

    validateValue(
      update.androidApplicationId,
      ProjectTechnicalMetadataField.androidApplicationId,
      _isAndroidApplicationId,
    );

    validateValue(
      update.kotlinPackage,
      ProjectTechnicalMetadataField.kotlinPackage,
      _isJavaPackageName,
    );

    validateValue(
      update.iosBundleIdentifier,
      ProjectTechnicalMetadataField.iosBundleIdentifier,
      _isAppleBundleIdentifier,
    );

    validateValue(
      update.macosBundleIdentifier,
      ProjectTechnicalMetadataField.macosBundleIdentifier,
      _isAppleBundleIdentifier,
    );

    validateValue(
      update.linuxApplicationId,
      ProjectTechnicalMetadataField.linuxApplicationId,
      _isLinuxApplicationId,
    );

    return ProjectTechnicalMetadataUpdateValidationResult(
      invalidFields: Set.unmodifiable(invalid),
    );
  }

  bool _isDartPackageName(String value) {
    return RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(value);
  }

  bool _isJavaPackageName(String value) {
    return _isDottedIdentifier(value);
  }

  bool _isAndroidApplicationId(String value) {
    return _isDottedIdentifier(value);
  }

  bool _isDottedIdentifier(String value) {
    if (value.isEmpty) return false;

    final segments = value.split('.');
    if (segments.length < 2) return false;

    final pattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
    return segments.every(pattern.hasMatch);
  }

  bool _isAppleBundleIdentifier(String value) {
    if (value.isEmpty) return false;

    final segments = value.split('.');
    if (segments.length < 2) return false;

    final pattern = RegExp(r'^[A-Za-z][A-Za-z0-9-]*$');
    return segments.every(pattern.hasMatch);
  }

  bool _isLinuxApplicationId(String value) {
    if (value.isEmpty) return false;

    final segments = value.split('.');
    if (segments.length < 2) return false;

    final pattern = RegExp(r'^[A-Za-z][A-Za-z0-9-]*$');
    return segments.every(pattern.hasMatch);
  }
}
