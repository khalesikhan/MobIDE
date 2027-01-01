import 'project_technical_metadata.dart';

/// Describes the outcome of inspecting one project metadata file.
enum ProjectMetadataFileStatus {
  read,
  missing,
  unreadable,
  invalid,
}

/// Stable codes describing metadata extraction problems.
enum ProjectMetadataExtractionIssueCode {
  fileMissing,
  fileUnreadable,
  invalidFileContent,
  unsupportedFormat,
  conflictingValues,
  requiredMetadataMissing,
}

/// Severity of a metadata extraction issue.
enum ProjectMetadataIssueSeverity {
  warning,
  error,
}

/// Immutable inspection result for one metadata file.
class ProjectMetadataFileResult {
  const ProjectMetadataFileResult({
    required this.path,
    required this.status,
    this.issueCode,
  });

  final String path;
  final ProjectMetadataFileStatus status;
  final ProjectMetadataExtractionIssueCode? issueCode;

  bool get wasRead => status == ProjectMetadataFileStatus.read;
}

/// One structured issue encountered during metadata extraction.
class ProjectMetadataExtractionIssue {
  const ProjectMetadataExtractionIssue({
    required this.code,
    required this.severity,
    this.filePath,
  });

  final ProjectMetadataExtractionIssueCode code;
  final ProjectMetadataIssueSeverity severity;
  final String? filePath;
}

/// Immutable result of extracting technical metadata from a project.
///
/// Completeness is determined by the extractor using the platforms detected
/// in the project. It is not inferred from the number of files inspected.
class ProjectMetadataExtractionResult {
  ProjectMetadataExtractionResult({
    required this.metadata,
    required List<ProjectMetadataFileResult> fileResults,
    required List<ProjectMetadataExtractionIssue> issues,
    required this.isComplete,
  })  : fileResults =
            List<ProjectMetadataFileResult>.unmodifiable(fileResults),
        issues = List<ProjectMetadataExtractionIssue>.unmodifiable(issues);

  final ProjectTechnicalMetadata metadata;
  final List<ProjectMetadataFileResult> fileResults;
  final List<ProjectMetadataExtractionIssue> issues;
  final bool isComplete;

  bool get hasErrors => issues.any(
        (issue) => issue.severity == ProjectMetadataIssueSeverity.error,
      );

  bool get hasWarnings => issues.any(
        (issue) => issue.severity == ProjectMetadataIssueSeverity.warning,
      );

  bool get isSuccessful => !hasErrors;
}
