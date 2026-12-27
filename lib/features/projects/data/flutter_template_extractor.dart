import '../domain/flutter_project_installation.dart';
import '../domain/flutter_template_validator.dart';
import '../domain/template_extraction.dart';
import 'flutter_template_metadata_transformer.dart';

/// Extracts a validated Flutter template through the SAF template writer.
class FlutterTemplateExtractor implements TemplateExtractor {
  FlutterTemplateExtractor({
    required SafTemplateWriter writer,
    FlutterTemplateMetadataTransformer transformer =
        const FlutterTemplateMetadataTransformer(),
  }) : this._(writer, transformer);

  FlutterTemplateExtractor._(this._writer, this._transformer);

  final SafTemplateWriter _writer;
  final FlutterTemplateMetadataTransformer _transformer;

  @override
  Future<void> extract(
    ValidatedTemplateArchive template, {
    required String destinationDirectoryUri,
    required ProjectMetadata metadata,
    void Function(double progress)? onProgress,
  }) async {
    if (!destinationDirectoryUri.startsWith('content://')) {
      throw ArgumentError.value(
        destinationDirectoryUri,
        'destinationDirectoryUri',
        'A SAF content URI is required.',
      );
    }

    final transformed = _transformer.transform(template, metadata);
    final directories = <String>{};
    final files = <String, ValidatedTemplateEntry>{};

    for (final entry in transformed.entries) {
      final path = entry.path;
      _validatePath(path);

      if (entry.isDirectory) {
        directories.add(path);
      } else {
        files[path] = entry;
      }

      final segments = path.split('/');
      for (var index = 1; index < segments.length; index++) {
        directories.add(segments.take(index).join('/'));
      }
    }

    _validateConflicts(directories, files.keys.toSet());

    final orderedDirectories = directories.toList()
      ..sort((a, b) {
        final depth = a.split('/').length.compareTo(b.split('/').length);
        return depth != 0 ? depth : a.compareTo(b);
      });

    final directoryUris = <String, String>{
      '': destinationDirectoryUri,
    };
    final orderedFiles = files.keys.toList()..sort();
    final totalOperations = orderedDirectories.length + orderedFiles.length;
    var completedOperations = 0;

    void reportProgress() {
      if (totalOperations == 0) {
        onProgress?.call(1);
        return;
      }
      onProgress?.call(completedOperations / totalOperations);
    }

    onProgress?.call(0);
    if (totalOperations == 0) reportProgress();

    for (final path in orderedDirectories) {
      final segments = path.split('/');
      final parentPath = segments.take(segments.length - 1).join('/');
      final parentUri = directoryUris[parentPath];

      if (parentUri == null) {
        throw StateError('Missing parent directory for template path: $path');
      }

      directoryUris[path] = await _writer.ensureDirectory(
        parentUri,
        [segments.last],
      );
      completedOperations++;
      reportProgress();
    }


    for (final path in orderedFiles) {
      final segments = path.split('/');
      final fileName = segments.last;
      final parentPath = segments.take(segments.length - 1).join('/');
      final parentUri = directoryUris[parentPath];

      if (parentUri == null) {
        throw StateError('Missing parent directory for template file: $path');
      }

      await _writer.writeFile(
        parentUri,
        fileName,
        files[path]!.content,
      );
      completedOperations++;
      reportProgress();
    }
  }

  void _validatePath(String path) {
    if (path.isEmpty ||
        path.startsWith('/') ||
        path.contains(r'\') ||
        path.contains(':') ||
        path.trim() != path ||
        RegExp(r'[\x00-\x1F]').hasMatch(path)) {
      throw FormatException('Unsafe template path: $path');
    }

    for (final segment in path.split('/')) {
      if (segment.isEmpty ||
          segment == '.' ||
          segment == '..' ||
          segment.trim() != segment ||
          segment.endsWith('.')) {
        throw FormatException('Unsafe template path: $path');
      }
    }
  }

  void _validateConflicts(
    Set<String> directories,
    Set<String> filePaths,
  ) {
    final normalizedFiles = <String, String>{};
    for (final file in filePaths) {
      final key = file.toLowerCase();
      final previous = normalizedFiles[key];
      if (previous != null && previous != file) {
        throw FormatException(
          'Conflicting file paths differ only by case: '
          '$previous and $file',
        );
      }
      normalizedFiles[key] = file;
    }
    final normalizedDirectories = <String, String>{};

    void registerDirectory(String directory) {
      final segments = directory.split('/');
      var current = '';

      for (final segment in segments) {
        current = current.isEmpty ? segment : '$current/$segment';
        final key = current.toLowerCase();
        final previous = normalizedDirectories[key];

        if (previous != null && previous != current) {
          throw FormatException(
            'Conflicting directory paths differ only by case: '
            '$previous and $current',
          );
        }

        normalizedDirectories[key] = current;
      }
    }

    for (final directory in directories) {
      registerDirectory(directory);
    }

    for (final file in filePaths) {
      final segments = file.split('/');
      var parent = '';

      for (var index = 0; index < segments.length - 1; index++) {
        parent = parent.isEmpty
            ? segments[index]
            : '$parent/${segments[index]}';
        registerDirectory(parent);
      }
    }

    for (final entry in normalizedFiles.entries) {
      final normalizedPath = entry.key;
      final originalPath = entry.value;

      if (normalizedDirectories.containsKey(normalizedPath)) {
        throw FormatException(
          'A template path is both a file and a directory: $originalPath',
        );
      }

      final segments = normalizedPath.split('/');
      for (var index = 1; index < segments.length; index++) {
        final parent = segments.take(index).join('/');
        if (normalizedFiles.containsKey(parent.toLowerCase())) {
          throw FormatException(
            'A template file is used as a parent directory: $parent',
          );
        }
      }
    }
  }
}
