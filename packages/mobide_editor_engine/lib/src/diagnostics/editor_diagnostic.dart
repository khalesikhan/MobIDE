import 'diagnostic_severity.dart';

class EditorDiagnostic {
  const EditorDiagnostic({
    required this.code,
    required this.message,
    required this.severity,
    required this.startOffset,
    required this.length,
  })  : assert(startOffset >= 0),
        assert(length >= 0);

  final String code;
  final String message;
  final DiagnosticSeverity severity;
  final int startOffset;
  final int length;

  int get endOffset => startOffset + length;

  @override
  bool operator ==(Object other) =>
      other is EditorDiagnostic &&
      other.code == code &&
      other.message == message &&
      other.severity == severity &&
      other.startOffset == startOffset &&
      other.length == length;

  @override
  int get hashCode => Object.hash(
        code,
        message,
        severity,
        startOffset,
        length,
      );
}
