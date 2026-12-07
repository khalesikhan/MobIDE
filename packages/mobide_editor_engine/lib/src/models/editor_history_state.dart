class EditorHistoryState {
  const EditorHistoryState({
    required this.canUndo,
    required this.canRedo,
    required this.isUndoGroupOpen,
    required this.isTypingGroupOpen,
  });

  final bool canUndo;
  final bool canRedo;
  final bool isUndoGroupOpen;
  final bool isTypingGroupOpen;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is EditorHistoryState &&
            other.canUndo == canUndo &&
            other.canRedo == canRedo &&
            other.isUndoGroupOpen == isUndoGroupOpen &&
            other.isTypingGroupOpen == isTypingGroupOpen;
  }

  @override
  int get hashCode => Object.hash(
        canUndo,
        canRedo,
        isUndoGroupOpen,
        isTypingGroupOpen,
      );
}
