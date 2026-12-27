import 'flutter_project_installation.dart';
import 'flutter_template_validator.dart';

/// Writes validated template entries to a SAF-backed destination.
///
/// Implementations must create files without overwriting existing entries
/// and must preserve the supplied bytes exactly.
abstract interface class SafTemplateWriter {
  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  );

  Future<void> writeFile(
    String directoryUri,
    String fileName,
    List<int> content,
  );
}

/// Extracts an immutable, validated Flutter template into a destination.
///
/// Implementations must not decode or reinterpret arbitrary binary files.
abstract interface class TemplateExtractor {
  Future<void> extract(
    ValidatedTemplateArchive template, {
    required String destinationDirectoryUri,
    required ProjectMetadata metadata,
    void Function(double progress)? onProgress,
  });
}
