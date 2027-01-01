/// Technical identifiers extracted from an existing project.
///
/// Each value is nullable because imported projects may not expose every
/// identifier, and unknown values must never be inferred from other fields.
class ProjectTechnicalMetadata {
  const ProjectTechnicalMetadata({
    this.dartPackageName,
    this.organization,
    this.packageName,
    this.androidNamespace,
    this.androidApplicationId,
    this.kotlinPackage,
    this.kotlinSourcePath,
    this.iosBundleIdentifier,
    this.macosBundleIdentifier,
    this.linuxApplicationId,
  });

  /// Package name declared in pubspec.yaml.
  final String? dartPackageName;

  /// Organization value, when it can be established independently.
  final String? organization;

  /// Project package name, when it can be established independently.
  final String? packageName;

  /// Android Gradle namespace.
  final String? androidNamespace;

  /// Android applicationId.
  final String? androidApplicationId;

  /// Package declaration used by the Kotlin source.
  final String? kotlinPackage;
  final String? kotlinSourcePath;

  /// iOS bundle identifier.
  final String? iosBundleIdentifier;

  /// macOS bundle identifier.
  final String? macosBundleIdentifier;

  /// Linux application identifier, when available.
  final String? linuxApplicationId;
}
