import 'package:archive/archive.dart';

import '../domain/flutter_template_validator.dart';

/// Validates the bundled Flutter ZIP before extraction or SAF writes.
class FlutterTemplateArchiveValidator implements FlutterTemplateValidator {
  const FlutterTemplateArchiveValidator();

  static const int maxArchiveBytes = 5 * 1024 * 1024;
  static const int maxEntries = 512;
  static const int maxFileBytes = 10 * 1024 * 1024;
  static const int maxTotalFileBytes = 25 * 1024 * 1024;

  static const Set<String> _requiredFiles = {
    'pubspec.yaml',
    '.metadata',
    'analysis_options.yaml',
    'lib/main.dart',
    'android/app/src/main/AndroidManifest.xml',
    'android/gradlew',
    'android/gradle/wrapper/gradle-wrapper.jar',
    'ios/Runner.xcodeproj/project.pbxproj',
    'web/index.html',
    'windows/CMakeLists.txt',
    'windows/runner/main.cpp',
    'linux/CMakeLists.txt',
    'linux/runner/main.cc',
    'macos/Runner.xcodeproj/project.pbxproj',
    'macos/Runner/Info.plist',
  };

  static const Set<String> _requiredDirectories = {
    'android',
    'ios',
    'web',
    'windows',
    'linux',
    'macos',
  };

  @override
  FlutterTemplateValidationResult validate(List<int> archiveBytes) {
    if (archiveBytes.isEmpty) {
      return _invalid(FlutterTemplateError.emptyArchive);
    }

    if (archiveBytes.length > maxArchiveBytes) {
      return _invalid(FlutterTemplateError.archiveTooLarge);
    }

    try {
      final archive = ZipDecoder().decodeBytes(
        archiveBytes,
        verify: true,
        throwOnError: true,
      );

      if (archive.files.isEmpty) {
        return _invalid(FlutterTemplateError.emptyArchive);
      }

      if (archive.files.length > maxEntries) {
        return _invalid(FlutterTemplateError.tooManyEntries);
      }

      final seenPaths = <String>{};
      final filePaths = <String>{};
      final directoryPaths = <String>{};
      var totalFileBytes = 0;
      final validatedEntries = <ValidatedTemplateEntry>[];

      for (final entry in archive.files) {
        if (entry.rawContent is ZipFile &&
            (((entry.rawContent)! as ZipFile).flags & 0x0001) != 0) {
          return _invalid(
            FlutterTemplateError.encryptedArchive,
            archive.files.length,
          );
        }

        if (entry.isSymbolicLink) {
          return _invalid(
            FlutterTemplateError.unsupportedEntry,
            archive.files.length,
          );
        }

        if (!entry.isFile && !entry.isDirectory) {
          return _invalid(
            FlutterTemplateError.unsupportedEntry,
            archive.files.length,
          );
        }

        final path = _normalizePath(entry.name, isDirectory: entry.isDirectory);
        if (path == null) {
          return _invalid(
            FlutterTemplateError.unsafePath,
            archive.files.length,
          );
        }

        // The root directory entry (for example "./") is harmless.
        if (path.isEmpty) {
          if (!entry.isDirectory) {
            return _invalid(
              FlutterTemplateError.unsafePath,
              archive.files.length,
            );
          }
          continue;
        }

        final key = path.toLowerCase();
        if (!seenPaths.add(key)) {
          return _invalid(
            FlutterTemplateError.duplicatePath,
            archive.files.length,
          );
        }

        if (entry.isDirectory) {
          directoryPaths.add(path);
          validatedEntries.add(
            ValidatedTemplateEntry.directory(path: path),
          );
          continue;
        }

        if (entry.size < 0 || entry.size > maxFileBytes) {
          return _invalid(
            FlutterTemplateError.fileTooLarge,
            archive.files.length,
          );
        }

        totalFileBytes += entry.size;
        if (totalFileBytes > maxTotalFileBytes) {
          return _invalid(
            FlutterTemplateError.archiveTooLarge,
            archive.files.length,
          );
        }

        final content = entry.content;
        if (content.length != entry.size) {
          return _invalid(
            FlutterTemplateError.invalidArchive,
            archive.files.length,
          );
        }

        filePaths.add(path);
        validatedEntries.add(
          ValidatedTemplateEntry.file(
            path: path,
            content: content,
          ),
        );
      }

      // A regular file cannot also be used as a parent directory.
      // Compare normalized paths case-insensitively.
      final normalizedFilePaths = filePaths
          .map((path) => path.toLowerCase())
          .toSet();

      for (final filePath in normalizedFilePaths) {
        final segments = filePath.split('/');
        for (var i = 1; i < segments.length; i++) {
          final parent = segments.take(i).join('/');
          if (normalizedFilePaths.contains(parent)) {
            return _invalid(
              FlutterTemplateError.duplicatePath,
              archive.files.length,
            );
          }
        }
      }

      for (final requiredDirectory in _requiredDirectories) {
        final exists = directoryPaths.contains(requiredDirectory) ||
            filePaths.any((path) => path.startsWith('$requiredDirectory/'));

        if (!exists) {
          return _invalid(
            FlutterTemplateError.missingRequiredDirectory,
            archive.files.length,
          );
        }
      }

      for (final requiredFile in _requiredFiles) {
        if (!filePaths.contains(requiredFile)) {
          return _invalid(
            FlutterTemplateError.missingRequiredFile,
            archive.files.length,
          );
        }
      }

      return FlutterTemplateValidationResult.valid(
        template: ValidatedTemplateArchive(
          entries: validatedEntries,
        ),
      );
    } on ArchivePasswordException {
      return _invalid(FlutterTemplateError.encryptedArchive);
    } catch (_) {
      return _invalid(FlutterTemplateError.invalidArchive);
    }
  }

  String? _normalizePath(String rawPath, {required bool isDirectory}) {
    if (rawPath.isEmpty ||
        rawPath.contains(r'\') ||
        rawPath.contains(':') ||
        rawPath.contains(RegExp(r'[\x00-\x1F\x7F]'))) {
      return null;
    }

    var path = rawPath;

    // The CI ZIP command stores entries with one leading "./".
    if (path.startsWith('./')) {
      path = path.substring(2);
      if (path.startsWith('./')) return null;
    }

    if (path.startsWith('/') || path.startsWith('//')) {
      return null;
    }

    if (isDirectory && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    } else if (!isDirectory && path.endsWith('/')) {
      return null;
    }

    if (path.isEmpty) return isDirectory ? '' : null;

    final segments = path.split('/');
    for (final segment in segments) {
      if (segment.isEmpty ||
          segment == '.' ||
          segment == '..' ||
          segment.endsWith('.') ||
          segment.endsWith(' ')) {
        return null;
      }
    }

    return segments.join('/');
  }

  FlutterTemplateValidationResult _invalid(
    FlutterTemplateError error, [
    int entryCount = 0,
  ]) {
    return FlutterTemplateValidationResult.invalid(
      error: error,
      entryCount: entryCount,
    );
  }
}
