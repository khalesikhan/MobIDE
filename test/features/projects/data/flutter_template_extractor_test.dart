import 'package:flutter_test/flutter_test.dart';

import 'package:mobide/features/projects/data/flutter_template_extractor.dart';
import 'package:mobide/features/projects/domain/flutter_project_installation.dart';
import 'package:mobide/features/projects/domain/flutter_template_validator.dart';
import 'package:mobide/features/projects/domain/template_extraction.dart';

void main() {
  const metadata = ProjectMetadata(
    displayName: 'Demo App',
    directoryName: 'demo_app',
    packageName: 'demo_app',
    organization: 'com.example',
  );

  const destinationUri = 'content://destination';

  group('FlutterTemplateExtractor', () {
    test('creates parent directories before writing files', () async {
      final writer = _FakeSafTemplateWriter();
      final extractor = FlutterTemplateExtractor(writer: writer);

      final template = _archive([
        _file('lib/nested/z.txt', [1]),
        _directory('lib/nested'),
        _directory('lib'),
        _file('lib/a.txt', [2]),
      ]);

      await extractor.extract(
        template,
        destinationDirectoryUri: destinationUri,
        metadata: metadata,
      );

      expect(writer.events, [
        'directory:$destinationUri:lib',
        'directory:$destinationUri/lib:nested',
        'file:$destinationUri/lib:a.txt',
        'file:$destinationUri/lib/nested:z.txt',
      ]);

      expect(
        writer.writes.map((file) => '${file.directoryUri}/${file.fileName}'),
        [
          '$destinationUri/lib/a.txt',
          '$destinationUri/lib/nested/z.txt',
        ],
      );
    });

    test('reports progress after each directory and file operation', () async {
      final writer = _FakeSafTemplateWriter();
      final extractor = FlutterTemplateExtractor(writer: writer);
      final progress = <double>[];

      await extractor.extract(
        _archive([
          _file('lib/main.dart', [1]),
          _file('assets/logo.bin', [2]),
        ]),
        destinationDirectoryUri: destinationUri,
        metadata: metadata,
        onProgress: progress.add,
      );

      expect(progress, [0, 0.25, 0.5, 0.75, 1]);
    });

    test('creates implicit parent directories', () async {
      final writer = _FakeSafTemplateWriter();
      final extractor = FlutterTemplateExtractor(writer: writer);

      final template = _archive([
        _file('assets/images/logo.bin', [0, 255, 17]),
      ]);

      await extractor.extract(
        template,
        destinationDirectoryUri: destinationUri,
        metadata: metadata,
      );

      expect(writer.events, [
        'directory:$destinationUri:assets',
        'directory:$destinationUri/assets:images',
        'file:$destinationUri/assets/images:logo.bin',
      ]);
    });

    test('preserves binary file bytes exactly', () async {
      final writer = _FakeSafTemplateWriter();
      final extractor = FlutterTemplateExtractor(writer: writer);
      const bytes = [0, 255, 1, 128, 10, 0, 42];

      await extractor.extract(
        _archive([_file('assets/data.bin', bytes)]),
        destinationDirectoryUri: destinationUri,
        metadata: metadata,
      );

      expect(writer.writes, hasLength(1));
      expect(writer.writes.single.content, bytes);
    });

    test('rejects directory paths that differ only by case', () async {
      final writer = _FakeSafTemplateWriter();
      final extractor = FlutterTemplateExtractor(writer: writer);

      final template = _archive([
        _file('Assets/first.txt', [1]),
        _file('assets/second.txt', [2]),
      ]);

      await expectLater(
        extractor.extract(
          template,
          destinationDirectoryUri: destinationUri,
          metadata: metadata,
        ),
        throwsA(isA<FormatException>()),
      );

      expect(writer.events, isEmpty);
      expect(writer.writes, isEmpty);
    });

    test('rejects file paths that differ only by case', () async {
      final writer = _FakeSafTemplateWriter();
      final extractor = FlutterTemplateExtractor(writer: writer);

      final template = _archive([
        _file('assets/Logo.png', [1]),
        _file('assets/logo.png', [2]),
      ]);

      await expectLater(
        extractor.extract(
          template,
          destinationDirectoryUri: destinationUri,
          metadata: metadata,
        ),
        throwsA(isA<FormatException>()),
      );

      expect(writer.events, isEmpty);
      expect(writer.writes, isEmpty);
    });

    test('rejects a file used as a parent directory', () async {
      final writer = _FakeSafTemplateWriter();
      final extractor = FlutterTemplateExtractor(writer: writer);

      final template = _archive([
        _file('alpha', [1]),
        _file('alpha/child.txt', [2]),
      ]);

      await expectLater(
        extractor.extract(
          template,
          destinationDirectoryUri: destinationUri,
          metadata: metadata,
        ),
        throwsA(isA<FormatException>()),
      );

      expect(writer.events, isEmpty);
      expect(writer.writes, isEmpty);
    });

    test('rejects invalid destination URI before writing', () async {
      final writer = _FakeSafTemplateWriter();
      final extractor = FlutterTemplateExtractor(writer: writer);

      await expectLater(
        extractor.extract(
          _archive([_file('lib/main.dart', [1])]),
          destinationDirectoryUri: '/not-a-content-uri',
          metadata: metadata,
        ),
        throwsA(isA<ArgumentError>()),
      );

      expect(writer.events, isEmpty);
      expect(writer.writes, isEmpty);
    });

    test('does not modify the input archive', () async {
      final writer = _FakeSafTemplateWriter();
      final extractor = FlutterTemplateExtractor(writer: writer);
      final originalContent = [0, 255, 12];
      final template = _archive([
        _file('assets/data.bin', originalContent),
      ]);

      await extractor.extract(
        template,
        destinationDirectoryUri: destinationUri,
        metadata: metadata,
      );

      expect(template.entries, hasLength(1));
      expect(template.entries.single.content, originalContent);
    });
  });
}

ValidatedTemplateArchive _archive(List<ValidatedTemplateEntry> entries) {
  return ValidatedTemplateArchive(entries: entries);
}

ValidatedTemplateEntry _file(String path, List<int> content) {
  return ValidatedTemplateEntry.file(path: path, content: content);
}

ValidatedTemplateEntry _directory(String path) {
  return ValidatedTemplateEntry.directory(path: path);
}

class _WrittenFile {
  _WrittenFile({
    required this.directoryUri,
    required this.fileName,
    required List<int> content,
  }) : content = List<int>.unmodifiable(content);

  final String directoryUri;
  final String fileName;
  final List<int> content;
}

class _FakeSafTemplateWriter implements SafTemplateWriter {
  final events = <String>[];
  final writes = <_WrittenFile>[];

  @override
  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  ) async {
    final path = pathSegments.join('/');
    events.add('directory:$rootUri:$path');
    return '$rootUri/$path';
  }

  @override
  Future<void> writeFile(
    String directoryUri,
    String fileName,
    List<int> content,
  ) async {
    events.add('file:$directoryUri:$fileName');
    writes.add(
      _WrittenFile(
        directoryUri: directoryUri,
        fileName: fileName,
        content: content,
      ),
    );
  }
}
