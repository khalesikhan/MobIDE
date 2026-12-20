import 'dart:typed_data';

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

/// Result of validating a bundled Flutter project template.
class FlutterTemplateValidationResult {
  const FlutterTemplateValidationResult.valid({
    required this.entryCount,
  }) : error = null;

  const FlutterTemplateValidationResult.invalid({
    required this.error,
    this.entryCount = 0,
  });

  final FlutterTemplateError? error;
  final int entryCount;

  bool get isValid => error == null;
}

/// Validates the archive before any files are extracted or written.
abstract interface class FlutterTemplateValidator {
  FlutterTemplateValidationResult validate(Uint8List archiveBytes);
}
