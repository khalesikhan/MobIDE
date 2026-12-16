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
      ]) {
        expect(ProjectFileSupport.isEditable(path), isTrue, reason: path);
      }
    });

    test('handles uppercase extensions', () {
      expect(ProjectFileSupport.isEditable('README.MD'), isTrue);
      expect(ProjectFileSupport.isEditable('INDEX.HTML'), isTrue);
    });

    test('rejects files without extensions', () {
      expect(ProjectFileSupport.isEditable('Dockerfile'), isFalse);
      expect(ProjectFileSupport.isEditable('README'), isFalse);
    });

    test('rejects hidden files and trailing dots', () {
      expect(ProjectFileSupport.isEditable('.env'), isFalse);
      expect(ProjectFileSupport.isEditable('config.'), isFalse);
    });

    test('rejects unsupported extensions', () {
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
