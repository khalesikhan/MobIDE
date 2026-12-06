abstract interface class EditorEngine {
  String get engineName;

  Future<void> initialize();

  bool supportsLanguage(String languageId);

  Future<void> dispose();
}
