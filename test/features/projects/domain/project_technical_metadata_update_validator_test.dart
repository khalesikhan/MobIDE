import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/domain/project_technical_metadata_update.dart';
import 'package:mobide/features/projects/domain/project_technical_metadata_update_validator.dart';

void main() {
  const validator = ProjectTechnicalMetadataUpdateValidator();

  test('accepts independent platform identifiers', () {
    const update = ProjectTechnicalMetadataUpdate(
      androidNamespace: 'com.example.android',
      androidApplicationId: 'com.example.app',
      kotlinPackage: 'org.example.activity',
      iosBundleIdentifier: 'com.example.ios',
      macosBundleIdentifier: 'org.example.desktop',
      linuxApplicationId: 'com.example.linux',
    );

    expect(validator.validate(update).isValid, isTrue);
  });

  test('validates only explicitly supplied fields', () {
    const update = ProjectTechnicalMetadataUpdate(
      androidApplicationId: 'invalid',
    );

    final result = validator.validate(update);

    expect(result.isValid, isFalse);
    expect(
      result.invalidFields,
      contains(ProjectTechnicalMetadataField.androidApplicationId),
    );
    expect(
      result.invalidFields,
      isNot(contains(ProjectTechnicalMetadataField.iosBundleIdentifier)),
    );
  });

  test('rejects empty explicitly supplied identifiers', () {
    const update = ProjectTechnicalMetadataUpdate(
      androidNamespace: '',
      iosBundleIdentifier: '',
    );

    final result = validator.validate(update);

    expect(result.isValid, isFalse);
    expect(
      result.invalidFields,
      containsAll([
        ProjectTechnicalMetadataField.androidNamespace,
        ProjectTechnicalMetadataField.iosBundleIdentifier,
      ]),
    );
  });

  test('does not infer changes for omitted identifiers', () {
    const update = ProjectTechnicalMetadataUpdate();

    expect(update.hasChanges, isFalse);
    expect(validator.validate(update).isValid, isTrue);
  });

  test('validates Dart package name independently', () {
    const valid = ProjectTechnicalMetadataUpdate(
      dartPackageName: 'my_app_2',
    );
    const invalid = ProjectTechnicalMetadataUpdate(
      dartPackageName: 'My-App',
    );

    expect(validator.validate(valid).isValid, isTrue);
    expect(validator.validate(invalid).isValid, isFalse);
  });
}
