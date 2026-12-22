/// Stable reasons why a bundled Flutter template may be rejected.
enum FlutterTemplateError {
  emptyArchive,
  invalidArchive,
  encryptedArchive,
  tooManyEntries,
  archiveTooLarge,
  fileTooLarge,
  unsafePath,
  duplicatePath,
  unsupportedEntry,
  missingRequiredFile,
  missingRequiredDirectory,
}

/// One validated entry from a Flutter template archive.
///
/// File content is copied and exposed as an unmodifiable list.
class ValidatedTemplateEntry {
  ValidatedTemplateEntry.file({
    required this.path,
    required List<int> content,
  })  : isDirectory = false,
        content = List<int>.unmodifiable(content);

  const ValidatedTemplateEntry.directory({
    required this.path,
  })  : isDirectory = true,
        content = const [];

  final String path;
  final bool isDirectory;
  final List<int> content;
}

/// Immutable, validated contents of a Flutter project template.
class ValidatedTemplateArchive {
  ValidatedTemplateArchive({
    required List<ValidatedTemplateEntry> entries,
  }) : entries = List<ValidatedTemplateEntry>.unmodifiable(entries);

  final List<ValidatedTemplateEntry> entries;

  int get entryCount => entries.length;
  int get fileCount => entries.where((entry) => !entry.isDirectory).length;
  int get directoryCount =>
      entries.where((entry) => entry.isDirectory).length;
}

/// Result of validating a bundled Flutter project template.
class FlutterTemplateValidationResult {
  FlutterTemplateValidationResult.valid({
    required ValidatedTemplateArchive template,
  })  : template = template,
        error = null,
        entryCount = template.entryCount;

  const FlutterTemplateValidationResult.invalid({
    required this.error,
    this.entryCount = 0,
  }) : template = null;

  final FlutterTemplateError? error;
  final int entryCount;
  final ValidatedTemplateArchive? template;

  bool get isValid => error == null && template != null;
}

/// Validates and decodes the archive before any files are extracted or written.
abstract interface class FlutterTemplateValidator {
  FlutterTemplateValidationResult validate(List<int> archiveBytes);
}
