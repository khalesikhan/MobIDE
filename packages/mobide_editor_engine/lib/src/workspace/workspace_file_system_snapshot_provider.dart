/// Optional capability for file systems that can provide a consistent
/// snapshot of all persisted workspace files.
abstract interface class WorkspaceFileSystemSnapshotProvider {
  /// Returns an independent, consistent snapshot of persisted file contents.
  ///
  /// All entries must represent one logically consistent point in time.
  /// The returned map must not change when the underlying file system changes.
  ///
  /// Implementations that cannot guarantee this consistency must not implement
  /// this capability.
  Future<Map<String, String>> readSnapshot();
}
