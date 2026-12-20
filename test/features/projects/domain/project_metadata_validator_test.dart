import 'package:flutter_test/flutter_test.dart';

import 'package:mobide/features/projects/domain/flutter_project_installation.dart';
import 'package:mobide/features/projects/domain/project_metadata_validator.dart';

void main() {
  const validator = ProjectMetadataValidator();

  ProjectMetadata metadata({
    String displayName = 'My Flutter App',
    String directoryName = 'my_flutter_app',
    String packageName = 'my_flutter_app',
    String organization = 'com.example',
  }) {
    return ProjectMetadata(
      displayName: displayName,
      directoryName: directoryName,
      packageName: packageName,
      organization: organization,
    );
  }

  group('ProjectMetadataValidator', () {
    test('accepts valid project metadata', () {
      final result = validator.validate(metadata());

      expect(result.isValid, isTrue);
      expect(result.invalidFields, isEmpty);
    });

    test('accepts surrounding whitespace in display name', () {
      final result = validator.validate(
        metadata(displayName: '  My Flutter App  '),
      );

      expect(result.hasError(ProjectMetadataField.displayName), isFalse);
    });

    test('rejects empty display name', () {
      final result = validator.validate(metadata(displayName: '   '));

      expect(result.hasError(ProjectMetadataField.displayName), isTrue);
    });

    test('rejects path separators in display name', () {
      final result = validator.validate(
        metadata(displayName: 'My/App'),
      );

      expect(result.hasError(ProjectMetadataField.displayName), isTrue);
    });

    test('rejects invalid directory names', () {
      for (final value in ['', '.', '..', 'my/app', '-project']) {
        final result = validator.validate(metadata(directoryName: value));

        expect(
          result.hasError(ProjectMetadataField.directoryName),
          isTrue,
          reason: 'Expected "$value" to be rejected.',
        );
      }
    });

    test('rejects invalid Dart package names', () {
      for (final value in ['', 'MyApp', 'my-app', '1app']) {
        final result = validator.validate(metadata(packageName: value));

        expect(
          result.hasError(ProjectMetadataField.packageName),
          isTrue,
          reason: 'Expected "$value" to be rejected.',
        );
      }
    });

    test('rejects invalid organization identifiers', () {
      for (final value in ['', 'example', 'Com.example', 'com.my-company']) {
        final result = validator.validate(metadata(organization: value));

        expect(
          result.hasError(ProjectMetadataField.organization),
          isTrue,
          reason: 'Expected "$value" to be rejected.',
        );
      }
    });

    test('reports multiple invalid fields together', () {
      final result = validator.validate(
        metadata(
          displayName: '',
          directoryName: '../app',
          packageName: 'My-App',
          organization: 'example',
        ),
      );

      expect(result.isValid, isFalse);
      expect(
        result.invalidFields,
        containsAll(ProjectMetadataField.values),
      );
    });
  });
}
