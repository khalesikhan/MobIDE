import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/editor/utils/project_file_support.dart';

void main() {
  group('ProjectFileSupport.isEditable', () {
    test('accepts supported source and text files', () {
      for (final path in [
        'lib/main.dart',
        'index.html',
        'styles.css',
        'app.js',
        'README.md',
        'config.json',
        'script.py',
        'android/build.gradle.kts',
        'ios/Runner/Info.plist',
        'ios/Runner.xcodeproj/project.pbxproj',
      ]) {
        expect(ProjectFileSupport.isEditable(path), isTrue, reason: path);
      }
    });

    test('handles uppercase extensions', () {
      expect(ProjectFileSupport.isEditable('README.MD'), isTrue);
      expect(ProjectFileSupport.isEditable('INDEX.HTML'), isTrue);
    });

    test('accepts known extensionless text files', () {
      for (final path in [
        'Dockerfile',
        'Makefile',
        'README',
        'android/gradlew',
      ]) {
        expect(ProjectFileSupport.isEditable(path), isTrue, reason: path);
      }
    });

    test('accepts known project dotfiles', () {
      for (final path in [
        '.gitignore',
        '.gitattributes',
        '.metadata',
        '.editorconfig',
      ]) {
        expect(ProjectFileSupport.isEditable(path), isTrue, reason: path);
      }
    });

    test('rejects unknown hidden files and trailing dots', () {
      expect(ProjectFileSupport.isEditable('.env'), isFalse);
      expect(ProjectFileSupport.isEditable('config.'), isFalse);
    });

    test('rejects unsupported and binary files', () {
      for (final path in [
        'image.png',
        'archive.zip',
        'program.exe',
        'document.pdf',
        'database.db',
      ]) {
        expect(ProjectFileSupport.isEditable(path), isFalse, reason: path);
      }
    });

    test('checks only the final path segment', () {
      expect(ProjectFileSupport.isEditable('assets/image.png'), isFalse);
      expect(ProjectFileSupport.isEditable('folder/main.dart'), isTrue);
    });
  });
}
