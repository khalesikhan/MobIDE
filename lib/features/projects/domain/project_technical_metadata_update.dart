/// Contains only explicitly requested changes to technical project metadata.
///
/// A null field means "do not change this value".
/// Empty values are invalid and must be rejected by validation.
class ProjectTechnicalMetadataUpdate {
  const ProjectTechnicalMetadataUpdate({
    this.dartPackageName,
    this.androidNamespace,
    this.androidApplicationId,
    this.kotlinPackage,
    this.iosBundleIdentifier,
    this.macosBundleIdentifier,
    this.linuxApplicationId,
  });

  final String? dartPackageName;
  final String? androidNamespace;
  final String? androidApplicationId;
  final String? kotlinPackage;
  final String? iosBundleIdentifier;
  final String? macosBundleIdentifier;
  final String? linuxApplicationId;

  bool get hasChanges =>
      dartPackageName != null ||
      androidNamespace != null ||
      androidApplicationId != null ||
      kotlinPackage != null ||
      iosBundleIdentifier != null ||
      macosBundleIdentifier != null ||
      linuxApplicationId != null;
}
