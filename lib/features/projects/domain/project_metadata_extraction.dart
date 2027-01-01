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

  Map<String, Object?> toJson() => {
        'metadata': {
          'dartPackageName': metadata.dartPackageName,
          'androidNamespace': metadata.androidNamespace,
          'androidApplicationId': metadata.androidApplicationId,
          'kotlinPackage': metadata.kotlinPackage,
          'kotlinSourcePath': metadata.kotlinSourcePath,
          'iosBundleIdentifier': metadata.iosBundleIdentifier,
          'macosBundleIdentifier': metadata.macosBundleIdentifier,
          'linuxApplicationId': metadata.linuxApplicationId,
        },
        'fileResults': [
          for (final file in fileResults)
            {
              'path': file.path,
              'status': file.status.name,
              'issueCode': file.issueCode?.name,
            },
        ],
        'issues': [
          for (final issue in issues)
            {
              'code': issue.code.name,
              'severity': issue.severity.name,
              'filePath': issue.filePath,
            },
        ],
        'isComplete': isComplete,
      };

  static ProjectMetadataExtractionResult? fromJson(Object? value) {
    if (value is! Map) return null;
    try {
      final map = Map<String, dynamic>.from(value);
      final rawMetadata = map['metadata'];
      final rawFiles = map['fileResults'];
      final rawIssues = map['issues'];
      final complete = map['isComplete'];
      if (rawMetadata is! Map ||
          rawFiles is! List ||
          rawIssues is! List ||
          complete is! bool) {
        return null;
      }

      final metadataMap = Map<String, dynamic>.from(rawMetadata);
      const metadataKeys = [
        'dartPackageName',
        'androidNamespace',
        'androidApplicationId',
        'kotlinPackage',
        'kotlinSourcePath',
        'iosBundleIdentifier',
        'macosBundleIdentifier',
        'linuxApplicationId',
      ];
      for (final key in metadataKeys) {
        if (metadataMap[key] != null && metadataMap[key] is! String) {
          return null;
        }
      }

      T? enumValue<T extends Enum>(Iterable<T> values, String name) {
        for (final item in values) {
          if (item.name == name) return item;
        }
        return null;
      }

      final files = <ProjectMetadataFileResult>[];
      for (final rawFile in rawFiles) {
        if (rawFile is! Map) return null;
        final file = Map<String, dynamic>.from(rawFile);
        final path = file['path'];
        final statusName = file['status'];
        final issueName = file['issueCode'];
        if (path is! String || statusName is! String) return null;
        final status = enumValue(ProjectMetadataFileStatus.values, statusName);
        if (status == null) return null;
        ProjectMetadataExtractionIssueCode? issueCode;
        if (issueName != null) {
          if (issueName is! String) return null;
          issueCode = enumValue(
            ProjectMetadataExtractionIssueCode.values,
            issueName,
          );
          if (issueCode == null) return null;
        }
        files.add(ProjectMetadataFileResult(
          path: path,
          status: status,
          issueCode: issueCode,
        ));
      }

      final issues = <ProjectMetadataExtractionIssue>[];
      for (final rawIssue in rawIssues) {
        if (rawIssue is! Map) return null;
        final issue = Map<String, dynamic>.from(rawIssue);
        final codeName = issue['code'];
        final severityName = issue['severity'];
        final filePath = issue['filePath'];
        if (codeName is! String ||
            severityName is! String ||
            (filePath != null && filePath is! String)) {
          return null;
        }
        final code = enumValue(
          ProjectMetadataExtractionIssueCode.values,
          codeName,
        );
        final severity = enumValue(
          ProjectMetadataIssueSeverity.values,
          severityName,
        );
        if (code == null || severity == null) return null;
        issues.add(ProjectMetadataExtractionIssue(
          code: code,
          severity: severity,
          filePath: filePath as String?,
        ));
      }

      return ProjectMetadataExtractionResult(
        metadata: ProjectTechnicalMetadata(
          dartPackageName: metadataMap['dartPackageName'] as String?,
          androidNamespace: metadataMap['androidNamespace'] as String?,
          androidApplicationId: metadataMap['androidApplicationId'] as String?,
          kotlinPackage: metadataMap['kotlinPackage'] as String?,
          kotlinSourcePath: metadataMap['kotlinSourcePath'] as String?,
          iosBundleIdentifier: metadataMap['iosBundleIdentifier'] as String?,
          macosBundleIdentifier: metadataMap['macosBundleIdentifier'] as String?,
          linuxApplicationId: metadataMap['linuxApplicationId'] as String?,
        ),
        fileResults: files,
        issues: issues,
        isComplete: complete,
      );
    } catch (_) {
      return null;
    }
  }
}
