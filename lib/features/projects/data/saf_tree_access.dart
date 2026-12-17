/// Checks whether a persisted SAF tree grant permits read/write access
/// to the selected document URI.
bool hasPersistedSafTreeAccess({
  required String grantUri,
  required String selectedUri,
  required bool canRead,
  required bool canWrite,
}) {
  if (!canRead || !canWrite) return false;

  final grant = Uri.tryParse(grantUri);
  final selected = Uri.tryParse(selectedUri);

  if (grant == null || selected == null) return false;

  if (grant.scheme != selected.scheme ||
      grant.authority != selected.authority) {
    return false;
  }

  String? treeId(Uri uri) {
    final segments = uri.pathSegments;
    final index = segments.indexOf('tree');

    if (index < 0 || index + 1 >= segments.length) {
      return null;
    }

    return segments[index + 1];
  }

  final grantTree = treeId(grant);
  final selectedTree = treeId(selected);

  return grantTree != null &&
      selectedTree != null &&
      grantTree == selectedTree;
}
