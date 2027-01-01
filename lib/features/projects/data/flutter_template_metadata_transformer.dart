import 'dart:convert';

import '../domain/flutter_project_installation.dart';
import '../domain/flutter_template_validator.dart';
import '../domain/project_metadata_validator.dart';

/// Applies project metadata to the known text files of the bundled template.
///
/// Binary files and files outside the explicit transformation list are
/// preserved byte-for-byte.
class FlutterTemplateMetadataTransformer {
  const FlutterTemplateMetadataTransformer({
    ProjectMetadataValidator validator = const ProjectMetadataValidator(),
  }) : this._(validator);

  const FlutterTemplateMetadataTransformer._(this._validator);

  final ProjectMetadataValidator _validator;

  static const String _templatePackage = 'mobide_template';
  static const String _templateOrganization = 'com.example';
  static const String _templateAppleBundle = 'com.example.mobideTemplate';

  /// Returns a new archive with transformed paths and contents.
  ///
  /// The input archive is never modified.
  ValidatedTemplateArchive transform(
    ValidatedTemplateArchive template,
    ProjectMetadata metadata,
  ) {
    final validation = _validator.validateForCreation(metadata);
    if (!validation.isValid) {
      throw ArgumentError.value(metadata, 'metadata', 'Invalid project metadata.');
    }

    final displayName = metadata.displayName.trim();
    final packageName = metadata.packageName;
    final dartPackageName = metadata.dartPackageName!;
    final organization = metadata.organization;
    final applicationId = '$organization.$packageName';

    final transformedEntries = <ValidatedTemplateEntry>[];
    final seenPaths = <String>{};

    for (final entry in template.entries) {
      final transformedPath = _transformPath(
        entry.path,
        organization: organization,
        packageName: packageName,
      );

      _validatePath(transformedPath);

      final pathKey = transformedPath.toLowerCase();
      if (!seenPaths.add(pathKey)) {
        throw FormatException(
          'Metadata transformation produced a duplicate path: '
          '$transformedPath',
        );
      }

      if (entry.isDirectory) {
        transformedEntries.add(
          ValidatedTemplateEntry.directory(path: transformedPath),
        );
        continue;
      }

      final transformedContent = _transformContent(
        entry.path,
        entry.content,
        displayName: displayName,
        packageName: packageName,
        dartPackageName: dartPackageName,
        organization: organization,
        applicationId: applicationId,
      );

      transformedEntries.add(
        ValidatedTemplateEntry.file(
          path: transformedPath,
          content: transformedContent,
        ),
      );
    }

    _validateFileDirectoryConflicts(transformedEntries);

    return ValidatedTemplateArchive(entries: transformedEntries);
  }

  String _transformPath(
    String path, {
    required String organization,
    required String packageName,
  }) {
    const kotlinTemplatePath =
        'android/app/src/main/kotlin/com/example/mobide_template/MainActivity.kt';

    if (path == kotlinTemplatePath) {
      final organizationPath = organization.split('.').join('/');
      return 'android/app/src/main/kotlin/$organizationPath/'
          '$packageName/MainActivity.kt';
    }

    return path;
  }

  List<int> _transformContent(
    String path,
    List<int> content, {
    required String displayName,
    required String packageName,
    required String dartPackageName,
    required String organization,
    required String applicationId,
  }) {
    // Decode only explicitly recognized text files.
    switch (path) {
      case 'pubspec.yaml':
        return _encode(_replaceRequired(
          _decode(content),
          'name: $_templatePackage',
          'name: $dartPackageName',
        ));

      case 'android/app/build.gradle.kts':
        var text = _decode(content);
        text = _replaceRequired(
          text,
          'namespace = "$_templateOrganization.$_templatePackage"',
          'namespace = "$applicationId"',
        );
        text = _replaceRequired(
          text,
          'applicationId = "$_templateOrganization.$_templatePackage"',
          'applicationId = "$applicationId"',
        );
        return _encode(text);

      case 'android/app/src/main/AndroidManifest.xml':
        return _encode(_replaceRequired(
          _decode(content),
          'android:label="$_templatePackage"',
          'android:label="${_escapeXml(displayName)}"',
        ));

      case 'android/app/src/main/kotlin/com/example/mobide_template/MainActivity.kt':
        return _encode(_replaceRequired(
          _decode(content),
          'package $_templateOrganization.$_templatePackage',
          'package $applicationId',
        ));

      case 'ios/Runner/Info.plist':
        return _encode(_replacePlistBundleName(_decode(content), displayName));
      case 'macos/Runner/Info.plist':
        return _encode(
          _replaceMacOsPlistDisplayName(_decode(content), displayName),
        );

      case 'ios/Runner.xcodeproj/project.pbxproj':
      case 'macos/Runner.xcodeproj/project.pbxproj':
        return _encode(_replaceXcodeBundleIdentifiers(
          _decode(content),
          '$organization.$packageName',
          expectedCount: path.startsWith('ios/') ? 6 : 3,
        ));

      case '.idea/modules.xml':
        return _encode(_replaceRequired(
          _decode(content),
          _templatePackage,
          packageName,
          expectedCount: 4,
        ));

      case 'linux/CMakeLists.txt':
        var text = _decode(content);
        text = _replaceRequired(
          text,
          'set(BINARY_NAME "$_templatePackage")',
          'set(BINARY_NAME "$packageName")',
        );
        text = _replaceRequired(
          text,
          'set(APPLICATION_ID "$_templateOrganization.$_templatePackage")',
          'set(APPLICATION_ID "$applicationId")',
        );
        return _encode(text);

      case 'linux/runner/my_application.cc':
        return _encode(_replaceRequired(
          _decode(content),
          'gtk_window_set_title(window, "$_templatePackage");',
          'gtk_window_set_title(window, "${_escapeCpp(displayName)}");',
        ));

      case 'macos/Runner/Configs/AppInfo.xcconfig':
        var text = _decode(content);
        text = _replaceRequired(
          text,
          'PRODUCT_NAME = $_templatePackage',
          'PRODUCT_NAME = $packageName',
        );
        text = _replaceRequired(
          text,
          'PRODUCT_BUNDLE_IDENTIFIER = $_templateAppleBundle',
          'PRODUCT_BUNDLE_IDENTIFIER = $organization.$packageName',
        );
        text = _replaceRequired(
          text,
          'Copyright © 2026 $_templateOrganization.',
          'Copyright © 2026 $organization.',
        );
        return _encode(text);

      case 'macos/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme':
        return _encode(_replaceRequired(
          _decode(content),
          '$_templatePackage.app',
          '$packageName.app',
          expectedCount: 5,
        ));

      case 'README.md':
        return _encode(_replaceRequired(
          _decode(content),
          '# $_templatePackage',
          '# $displayName',
        ));

      case 'web/index.html':
        var text = _decode(content);
        text = _replaceRequired(
          text,
          'name="apple-mobile-web-app-title" content="$_templatePackage"',
          'name="apple-mobile-web-app-title" content="${_escapeHtml(displayName)}"',
        );
        text = _replaceRequired(
          text,
          '<title>$_templatePackage</title>',
          '<title>${_escapeHtml(displayName)}</title>',
        );
        return _encode(text);

      case 'web/manifest.json':
        final decoded = jsonDecode(_decode(content));
        if (decoded is! Map<String, dynamic> ||
            decoded['name'] != _templatePackage ||
            decoded['short_name'] != _templatePackage) {
          throw FormatException('Unexpected Flutter web manifest structure.');
        }
        decoded['name'] = displayName;
        decoded['short_name'] = displayName;
        return _encode('${const JsonEncoder.withIndent('  ').convert(decoded)}\n');

      case 'windows/CMakeLists.txt':
        var text = _decode(content);
        text = _replaceRequired(
          text,
          'project($_templatePackage LANGUAGES CXX)',
          'project($packageName LANGUAGES CXX)',
        );
        text = _replaceRequired(
          text,
          'set(BINARY_NAME "$_templatePackage")',
          'set(BINARY_NAME "$packageName")',
        );
        return _encode(text);

      case 'windows/runner/main.cpp':
        return _encode(_replaceRequired(
          _decode(content),
          'window.Create(L"$_templatePackage"',
          'window.Create(L"${_escapeCpp(displayName)}"',
        ));

      case 'windows/runner/Runner.rc':
        return _encode(_transformWindowsResources(
          _decode(content),
          displayName: displayName,
          packageName: packageName,
          organization: organization,
        ));

      default:
        // Unlisted files, including all binary assets, remain unchanged.
        return content;
    }
  }

  String _transformWindowsResources(
    String text, {
    required String displayName,
    required String packageName,
    required String organization,
  }) {
    var result = text;

    result = _replaceResourceValue(
      result,
      'CompanyName',
      organization,
    );
    result = _replaceResourceValue(
      result,
      'FileDescription',
      displayName,
    );
    result = _replaceResourceValue(
      result,
      'InternalName',
      packageName,
    );
    result = _replaceResourceValue(
      result,
      'LegalCopyright',
      organization,
      replaceTemplateOrganization: true,
    );
    result = _replaceResourceValue(
      result,
      'OriginalFilename',
      '$packageName.exe',
    );
    result = _replaceResourceValue(
      result,
      'ProductName',
      displayName,
    );

    return result;
  }

  String _replaceResourceValue(
    String text,
    String key,
    String value, {
    bool replaceTemplateOrganization = false,
  }) {
    final pattern = RegExp(
      '(VALUE\\s+"${RegExp.escape(key)}"\\s*,\\s*")([^"]*)(")',
    );

    final matches = pattern.allMatches(text).toList();
    if (matches.length != 1) {
      throw FormatException('Unexpected Windows resource field: $key');
    }

    return text.replaceFirstMapped(
      pattern,
      (match) {
        final oldValue = match.group(2)!;
        if (replaceTemplateOrganization &&
            !oldValue.startsWith('Copyright (C) 2026 $_templateOrganization.')) {
          throw const FormatException(
            'Unexpected Windows LegalCopyright template value.',
          );
        }
        final newValue = replaceTemplateOrganization
            ? oldValue.replaceFirst(_templateOrganization, value)
            : value;
        return '${match.group(1)}${_escapeRc(newValue)}${match.group(3)}';
      },
    );
  }

  String _replacePlistBundleName(String text, String displayName) {
    final pattern = RegExp(
      r'(<key>CFBundleName</key>\s*<string>)([^<]*)(</string>)',
    );
    final matches = pattern.allMatches(text).toList();
    if (matches.length != 1 || matches.single.group(2) != _templatePackage) {
      throw const FormatException('Unexpected iOS CFBundleName field.');
    }
    return text.replaceFirstMapped(
      pattern,
      (match) =>
          '${match.group(1)}${_escapeXml(displayName)}${match.group(3)}',
    );
  }

  String _replaceMacOsPlistDisplayName(
    String text,
    String displayName,
  ) {
    final displayPattern = RegExp(
      r'(<key>CFBundleDisplayName</key>\s*<string>)([^<]*)(</string>)',
    );
    final displayMatches = displayPattern.allMatches(text).toList();

    if (displayMatches.length > 1) {
      throw const FormatException(
        'Unexpected macOS CFBundleDisplayName field count.',
      );
    }

    if (displayMatches.length == 1) {
      return text.replaceFirstMapped(
        displayPattern,
        (match) =>
            '${match.group(1)}${_escapeXml(displayName)}${match.group(3)}',
      );
    }

    const marker = r'$(PRODUCT_NAME)';
    final bundlePattern = RegExp(
      r'(<key>CFBundleName</key>\s*<string>)' +
      RegExp.escape(marker) +
      r'(</string>)',
    );
    final bundleMatches = bundlePattern.allMatches(text).toList();

    if (bundleMatches.length != 1) {
      throw const FormatException(
        'Unexpected macOS CFBundleName field.',
      );
    }

    return text.replaceFirstMapped(
      bundlePattern,
      (match) =>
          '${match.group(1)}$marker${match.group(2)}'
          '\n<key>CFBundleDisplayName</key>'
          '\n<string>${_escapeXml(displayName)}</string>',
    );
  }

  String _replaceXcodeBundleIdentifiers(
    String text,
    String applicationId, {
    required int expectedCount,
  }) {
    final pattern = RegExp(
      r'(PRODUCT_BUNDLE_IDENTIFIER\s*=\s*)'
      r'com\.example\.mobideTemplate(\.RunnerTests)?;',
    );
    final matches = pattern.allMatches(text).toList();
    if (matches.length != expectedCount) {
      throw FormatException(
        'Unexpected Xcode bundle identifier count: ${matches.length}.',
      );
    }
    return text.replaceAllMapped(
      pattern,
      (match) =>
          '${match.group(1)}$applicationId${match.group(2) ?? ''};',
    );
  }

  String _replaceRequired(
    String source,
    String expected,
    String replacement, {
    int expectedCount = 1,
  }) {
    final actualCount = expected.isEmpty
        ? 0
        : source.split(expected).length - 1;

    if (actualCount != expectedCount) {
      throw FormatException(
        'Unexpected occurrence count for template marker: $expected',
      );
    }

    return source.replaceAll(expected, replacement);
  }

  String _decode(List<int> bytes) => utf8.decode(bytes, allowMalformed: false);

  List<int> _encode(String value) => utf8.encode(value);

  String _escapeXml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  String _escapeHtml(String value) => _escapeXml(value);

  String _escapeCpp(String value) => value
      .replaceAll('\\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r');

  String _escapeRc(String value) => value
      .replaceAll('\\', r'\\')
      .replaceAll('"', r'\"');

  void _validatePath(String path) {
    if (path.isEmpty ||
        path.startsWith('/') ||
        path.contains('\\') ||
        path.contains(':') ||
        RegExp(r'[\x00-\x1F\x7F]').hasMatch(path)) {
      throw FormatException('Unsafe transformed template path: $path');
    }

    final segments = path.split('/');
    for (final segment in segments) {
      if (segment.isEmpty ||
          segment == '.' ||
          segment == '..' ||
          segment.trim() != segment ||
          segment.endsWith('.')) {
        throw FormatException('Unsafe transformed template path: $path');
      }
    }
  }

  void _validateFileDirectoryConflicts(
    List<ValidatedTemplateEntry> entries,
  ) {
    final filePaths = <String>{};
    final allPaths = <String>{};

    for (final entry in entries) {
      final path = entry.path.toLowerCase();
      allPaths.add(path);

      if (!entry.isDirectory) {
        filePaths.add(path);
      }
    }

    for (final path in allPaths) {
      final segments = path.split('/');

      for (var index = 1; index < segments.length; index++) {
        final parent = segments.take(index).join('/');

        if (filePaths.contains(parent)) {
          throw FormatException(
            'A transformed file path conflicts with a descendant: $parent',
          );
        }
      }
    }
  }
}
