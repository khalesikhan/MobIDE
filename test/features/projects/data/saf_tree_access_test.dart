import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/data/saf_tree_access.dart';

void main() {
  group('hasPersistedSafTreeAccess', () {
    const grant =
        'content://com.android.externalstorage.documents/tree/'
        'primary%3AMyFolder';

    const selected =
        'content://com.android.externalstorage.documents/tree/'
        'primary%3AMyFolder/document/primary%3AMyFolder';

    test('matches a persisted tree grant with its selected document URI', () {
      expect(
        hasPersistedSafTreeAccess(
          grantUri: grant,
          selectedUri: selected,
          canRead: true,
          canWrite: true,
        ),
        isTrue,
      );
    });

    test('rejects a different tree identifier', () {
      expect(
        hasPersistedSafTreeAccess(
          grantUri: grant,
          selectedUri:
              'content://com.android.externalstorage.documents/tree/'
              'primary%3AOtherFolder/document/primary%3AOtherFolder',
          canRead: true,
          canWrite: true,
        ),
        isFalse,
      );
    });

    test('rejects a different authority', () {
      expect(
        hasPersistedSafTreeAccess(
          grantUri: grant,
          selectedUri:
              'content://different.provider/tree/'
              'primary%3AMyFolder/document/primary%3AMyFolder',
          canRead: true,
          canWrite: true,
        ),
        isFalse,
      );
    });

    test('rejects a different URI scheme', () {
      expect(
        hasPersistedSafTreeAccess(
          grantUri: grant,
          selectedUri:
              'file://com.android.externalstorage.documents/tree/'
              'primary%3AMyFolder/document/primary%3AMyFolder',
          canRead: true,
          canWrite: true,
        ),
        isFalse,
      );
    });

    test('rejects a grant without read permission', () {
      expect(
        hasPersistedSafTreeAccess(
          grantUri: grant,
          selectedUri: selected,
          canRead: false,
          canWrite: true,
        ),
        isFalse,
      );
    });

    test('rejects a grant without write permission', () {
      expect(
        hasPersistedSafTreeAccess(
          grantUri: grant,
          selectedUri: selected,
          canRead: true,
          canWrite: false,
        ),
        isFalse,
      );
    });

    test('rejects URIs without a tree identifier', () {
      expect(
        hasPersistedSafTreeAccess(
          grantUri: 'content://provider/document/123',
          selectedUri: selected,
          canRead: true,
          canWrite: true,
        ),
        isFalse,
      );
    });
  });
}
