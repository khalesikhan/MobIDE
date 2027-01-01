import 'package:yaml/yaml.dart';

import '../domain/dart_package_name_validator.dart';
import '../domain/project_metadata_extraction.dart';
import '../domain/project_technical_metadata.dart';
import 'saf_workspace_gateway.dart';

/// Read-only extraction of technical identifiers from an existing project.
class FlutterProjectMetadataExtractor {
  const FlutterProjectMetadataExtractor({required SafWorkspaceGateway gateway})
      : _gateway = gateway;

  final SafWorkspaceGateway _gateway;

  Future<ProjectMetadataExtractionResult> extract(String rootUri) async {
    final entries = <String, SafWorkspaceEntry>{};
    final files = <ProjectMetadataFileResult>[];
    final issues = <ProjectMetadataExtractionIssue>[];

    try {
      await for (final entry in _gateway.walk(rootUri)) {
        final path = _normalize(entry.relativePath);
        if (path == null || path.isEmpty) continue;
        if (entries.containsKey(path)) {
          issues.add(ProjectMetadataExtractionIssue(
            code: ProjectMetadataExtractionIssueCode.conflictingValues,
            severity: ProjectMetadataIssueSeverity.error,
            filePath: path,
          ));
          continue;
        }
        entries[path] = entry;
      }
    } catch (_) {
      issues.add(const ProjectMetadataExtractionIssue(
        code: ProjectMetadataExtractionIssueCode.fileUnreadable,
        severity: ProjectMetadataIssueSeverity.error,
      ));
      return ProjectMetadataExtractionResult(
        metadata: const ProjectTechnicalMetadata(),
        fileResults: files,
        issues: issues,
        isComplete: false,
      );
    }

    Future<String?> read(String path) async {
      final entry = entries[path];
      if (entry == null || entry.isDirectory) {
        files.add(ProjectMetadataFileResult(
          path: path,
          status: ProjectMetadataFileStatus.missing,
          issueCode: ProjectMetadataExtractionIssueCode.fileMissing,
        ));
        issues.add(ProjectMetadataExtractionIssue(
          code: ProjectMetadataExtractionIssueCode.fileMissing,
          severity: ProjectMetadataIssueSeverity.warning,
          filePath: path,
        ));
        return null;
      }
      try {
        final value = await _gateway.readText(entry.uri);
        files.add(ProjectMetadataFileResult(
          path: path,
          status: ProjectMetadataFileStatus.read,
        ));
        return value;
      } catch (_) {
        files.add(ProjectMetadataFileResult(
          path: path,
          status: ProjectMetadataFileStatus.unreadable,
          issueCode: ProjectMetadataExtractionIssueCode.fileUnreadable,
        ));
        issues.add(ProjectMetadataExtractionIssue(
          code: ProjectMetadataExtractionIssueCode.fileUnreadable,
          severity: ProjectMetadataIssueSeverity.error,
          filePath: path,
        ));
        return null;
      }
    }

    String? uniqueMatch(
      String source,
      RegExp pattern,
      String path, {
      bool Function(String value)? include,
    }) {
      final values = pattern
          .allMatches(source)
          .map((match) => match.group(1)?.trim())
          .whereType<String>()
          .where((value) => value.isNotEmpty && !value.contains(r'$'))
          .where((value) => include == null || include(value))
          .toSet();
      if (values.length > 1) {
        issues.add(ProjectMetadataExtractionIssue(
          code: ProjectMetadataExtractionIssueCode.conflictingValues,
          severity: ProjectMetadataIssueSeverity.warning,
          filePath: path,
        ));
        return null;
      }
      return values.isEmpty ? null : values.single;
    }

    String? dartPackageName;
    final pubspec = await read('pubspec.yaml');
    if (pubspec != null) {
      try {
        final yaml = loadYaml(pubspec);
        if (yaml is! YamlMap || yaml['name'] is! String) {
          throw const FormatException('Missing top-level name.');
        }
        final name = (yaml['name'] as String).trim();
        if (!DartPackageNameValidator.isValid(name)) {
          throw const FormatException('Invalid Dart package name.');
        }
        dartPackageName = name;
      } catch (_) {
        issues.add(const ProjectMetadataExtractionIssue(
          code: ProjectMetadataExtractionIssueCode.invalidFileContent,
          severity: ProjectMetadataIssueSeverity.error,
          filePath: 'pubspec.yaml',
        ));
        final index = files.indexWhere((f) => f.path == 'pubspec.yaml');
        if (index >= 0) {
          files[index] = const ProjectMetadataFileResult(
            path: 'pubspec.yaml',
            status: ProjectMetadataFileStatus.invalid,
            issueCode: ProjectMetadataExtractionIssueCode.invalidFileContent,
          );
        }
      }
    }

    final android = entries.keys.any((p) => p.startsWith('android/'));
    final ios = entries.keys.any((p) => p.startsWith('ios/'));
    final macos = entries.keys.any((p) => p.startsWith('macos/'));
    final linux = entries.keys.any((p) => p.startsWith('linux/'));

    String? namespace, applicationId, kotlinPackage, kotlinSourcePath;
    String? iosBundle, macosBundle, linuxId;

    if (android) {
      const candidates = [
        'android/app/build.gradle.kts',
        'android/app/build.gradle',
      ];
      String? gradlePath;
      String? gradle;
      var foundGradleFile = false;
      for (final path in candidates) {
        final entry = entries[path];
        if (entry == null || entry.isDirectory) continue;
        foundGradleFile = true;
        final content = await read(path);
        if (content == null) continue;
        gradlePath = path;
        gradle = content;
        break;
      }
      if (!foundGradleFile) {
        await read(candidates.first);
      } else if (gradle != null && gradlePath != null) {
        namespace = uniqueMatch(
          gradle,
          RegExp(r"""\bnamespace\s*(?:=\s*)?["']([^"']+)["']"""),
          gradlePath,
        );
        applicationId = uniqueMatch(
          gradle,
          RegExp(r"""\bapplicationId\s*(?:=\s*)?["']([^"']+)["']"""),
          gradlePath,
        );
        if (namespace == null || applicationId == null) {
          issues.add(ProjectMetadataExtractionIssue(
            code: ProjectMetadataExtractionIssueCode.unsupportedFormat,
            severity: ProjectMetadataIssueSeverity.warning,
            filePath: gradlePath,
          ));
        }
      }

      final kotlinFiles = entries.entries.where((item) =>
          !item.value.isDirectory &&
          item.key.startsWith('android/app/src/main/') &&
          item.key.endsWith('.kt'));
      final declarations = <String, String>{};
      for (final item in kotlinFiles) {
        final source = await read(item.key);
        if (source == null) continue;
        final value = uniqueMatch(
          source,
          RegExp(r"""^\s*package\s+([A-Za-z_][A-Za-z0-9_.]*)\s*$""",
              multiLine: true),
          item.key,
        );
        if (value != null) declarations[item.key] = value;
      }
      final mainActivityFiles = kotlinFiles
          .where((item) => item.key.split('/').last == 'MainActivity.kt')
          .toList();
      if (mainActivityFiles.length == 1) {
        final mainActivityPath = mainActivityFiles.single.key;
        final mainActivityPackage = declarations[mainActivityPath];
        if (mainActivityPackage != null) {
          kotlinSourcePath = mainActivityPath;
          kotlinPackage = mainActivityPackage;
        } else {
          issues.add(const ProjectMetadataExtractionIssue(
            code: ProjectMetadataExtractionIssueCode.requiredMetadataMissing,
            severity: ProjectMetadataIssueSeverity.warning,
            filePath: 'android/app/src/main',
          ));
        }
      } else if (mainActivityFiles.isEmpty && declarations.length == 1) {
        kotlinSourcePath = declarations.keys.single;
        kotlinPackage = declarations.values.single;
      } else {
        issues.add(const ProjectMetadataExtractionIssue(
          code: ProjectMetadataExtractionIssueCode.requiredMetadataMissing,
          severity: ProjectMetadataIssueSeverity.warning,
          filePath: 'android/app/src/main',
        ));
      }
    }

    if (ios) {
      const path = 'ios/Runner.xcodeproj/project.pbxproj';
      final source = await read(path);
      if (source != null) {
        iosBundle = uniqueMatch(
          source,
          RegExp(r'PRODUCT_BUNDLE_IDENTIFIER\s*=\s*([^;\s]+)\s*;'),
          path,
          include: (value) =>
              !RegExp(r'(?:Runner|UI)?Tests$', caseSensitive: false)
                  .hasMatch(value.split('.').last),
        );
        if (iosBundle == null) {
          issues.add(ProjectMetadataExtractionIssue(
            code: ProjectMetadataExtractionIssueCode.requiredMetadataMissing,
            severity: ProjectMetadataIssueSeverity.warning,
            filePath: path,
          ));
        }
      }
    }
    if (macos) {
      const path = 'macos/Runner.xcodeproj/project.pbxproj';
      final source = await read(path);
      if (source != null) {
        macosBundle = uniqueMatch(
          source,
          RegExp(r'PRODUCT_BUNDLE_IDENTIFIER\s*=\s*([^;\s]+)\s*;'),
          path,
          include: (value) =>
              !RegExp(r'(?:Runner|UI)?Tests$', caseSensitive: false)
                  .hasMatch(value.split('.').last),
        );
        if (macosBundle == null) {
          issues.add(ProjectMetadataExtractionIssue(
            code: ProjectMetadataExtractionIssueCode.requiredMetadataMissing,
            severity: ProjectMetadataIssueSeverity.warning,
            filePath: path,
          ));
        }
      }
    }
    if (linux) {
      const path = 'linux/CMakeLists.txt';
      final source = await read(path);
      if (source != null) {
        linuxId = uniqueMatch(
          source,
          RegExp(r"""APPLICATION_ID\s+["']([^"']+)["']"""),
          path,
        );
        if (linuxId == null) {
          issues.add(ProjectMetadataExtractionIssue(
            code: ProjectMetadataExtractionIssueCode.requiredMetadataMissing,
            severity: ProjectMetadataIssueSeverity.warning,
            filePath: path,
          ));
        }
      }
    }

    final complete = pubspec != null &&
        dartPackageName != null &&
        (!android || (namespace != null && applicationId != null &&
            kotlinPackage != null && kotlinSourcePath != null)) &&
        (!ios || iosBundle != null) &&
        (!macos || macosBundle != null) &&
        (!linux || linuxId != null);

    return ProjectMetadataExtractionResult(
      metadata: ProjectTechnicalMetadata(
        dartPackageName: dartPackageName,
        androidNamespace: namespace,
        androidApplicationId: applicationId,
        kotlinPackage: kotlinPackage,
        kotlinSourcePath: kotlinSourcePath,
        iosBundleIdentifier: iosBundle,
        macosBundleIdentifier: macosBundle,
        linuxApplicationId: linuxId,
      ),
      fileResults: files,
      issues: issues,
      isComplete: complete,
    );
  }

  String? _normalize(String path) {
    final value = path.replaceAll('\\', '/');
    if (value.startsWith('/') ||
        value.split('/').any((part) => part == '..' || part.isEmpty)) {
      return null;
    }
    return value;
  }
}
