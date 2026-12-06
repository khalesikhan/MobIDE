class EditorDocument {
  const EditorDocument({
    required this.id,
    required this.text,
    this.revision = 0,
    this.updatedAt,
  });

  final String id;
  final String text;
  final int revision;
  final DateTime? updatedAt;

  EditorDocument copyWith({
    String? text,
    int? revision,
    DateTime? updatedAt,
  }) {
    return EditorDocument(
      id: id,
      text: text ?? this.text,
      revision: revision ?? this.revision,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
