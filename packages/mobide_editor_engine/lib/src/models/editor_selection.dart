class EditorSelection {
  const EditorSelection({
    required this.baseOffset,
    required this.extentOffset,
  })  : assert(baseOffset >= 0),
        assert(extentOffset >= 0);

  factory EditorSelection.collapsed(int offset) {
    return EditorSelection(
      baseOffset: offset,
      extentOffset: offset,
    );
  }

  final int baseOffset;
  final int extentOffset;

  int get start => baseOffset < extentOffset
      ? baseOffset
      : extentOffset;

  int get end => baseOffset > extentOffset
      ? baseOffset
      : extentOffset;

  bool get isCollapsed => baseOffset == extentOffset;

  int get length => end - start;
}
