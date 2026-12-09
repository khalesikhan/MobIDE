import 'diagnostic_severity.dart';

class EditorDiagnostic {
  const EditorDiagnostic({
    required this.code,
    required this.message,
    required this.severity,
    required this.startOffset,
    required this.length,
    this.filePath,
  })  : assert(startOffset >= 0),
        assert(length >= 0);

  final String code;
  final String message;
  final DiagnosticSeverity severity;
  final int startOffset;
  final int length;

  /// Workspace-relative path of the file containing this diagnostic.
  ///
  /// Null when the diagnostic is not associated with a workspace file.
  final String? filePath;

  int get endOffset => startOffset + length;

  @override
  bool operator ==(Object other) =>
      other is EditorDiagnostic &&
      other.code == code &&
      other.message == message &&
      other.severity == severity &&
      other.startOffset == startOffset &&
      other.length == length &&
      other.filePath == filePath;

  @override
  int get hashCode => Object.hash(
        code,
        message,
        severity,
        startOffset,
        length,
        filePath,
      );
}
