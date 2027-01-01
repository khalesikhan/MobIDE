/// Shared validation for Dart and pub package names.
class DartPackageNameValidator {
  const DartPackageNameValidator._();

  static final RegExp _pattern = RegExp(r'^[a-z][a-z0-9_]*$');

  static bool isValid(String value) => _pattern.hasMatch(value);
}
