import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobide/features/projects/data/flutter_template_metadata_transformer.dart';
import 'package:mobide/features/projects/data/flutter_template_archive_validator.dart';
import 'package:mobide/features/projects/domain/flutter_project_installation.dart';
import 'package:mobide/features/projects/domain/flutter_template_validator.dart';

void main() {
  const transformer = FlutterTemplateMetadataTransformer();

  ProjectMetadata metadata({
    String displayName = 'My New App',
    String directoryName = 'my_new_app',
    String packageName = 'my_new_app',
    String organization = 'org.example',
    String dartPackageName = 'my_dart_app',
  }) {
    return ProjectMetadata(
      displayName: displayName,
      directoryName: directoryName,
      packageName: packageName,
      organization: organization,
      dartPackageName: dartPackageName,
    );
  }

  ValidatedTemplateArchive archive(List<ValidatedTemplateEntry> entries) {
    return ValidatedTemplateArchive(entries: entries);
  }

  String contentOf(ValidatedTemplateArchive result, String path) {
    final entry = result.entries.singleWhere((entry) => entry.path == path);
    return utf8.decode(entry.content);
  }

  group('FlutterTemplateMetadataTransformer', () {
    test('uses Dart package name in pubspec independently', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'pubspec.yaml',
          content: utf8.encode('name: mobide_template\n'),
        ),
      ]);

      final result = transformer.transform(
        input,
        metadata(packageName: 'platform_name', dartPackageName: 'dart_name'),
      );

      expect(contentOf(result, 'pubspec.yaml'), 'name: dart_name\n');
    });

    test('updates only CFBundleName in iOS Info.plist', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'ios/Runner/Info.plist',
          content: utf8.encode('''
<key>CFBundleDisplayName</key>
<string>Mobide Template</string>
<key>CFBundleName</key>
<string>mobide_template</string>
'''),
        ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = contentOf(result, 'ios/Runner/Info.plist');

      expect(output, contains('<string>Mobide Template</string>'));
      expect(output, contains('<string>My New App</string>'));
    });

    test('adds macOS display name without changing CFBundleName', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'macos/Runner/Info.plist',
          content: utf8.encode(
            '<key>CFBundleName</key>\n'
            '<string>\$(PRODUCT_NAME)</string>\n',
          ),
        ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = contentOf(result, 'macos/Runner/Info.plist');

      expect(
        output,
        contains(
          '<key>CFBundleName</key>\n<string>\$(PRODUCT_NAME)</string>',
        ),
      );
      expect(
        output,
        contains(
          '<key>CFBundleDisplayName</key>\n<string>My New App</string>',
        ),
      );
    });

    test('updates all iOS Xcode identifiers and preserves test suffixes', () {
      final identifiers = [
        'com.example.mobideTemplate',
        'com.example.mobideTemplate.RunnerTests',
        'com.example.mobideTemplate',
        'com.example.mobideTemplate.RunnerTests',
        'com.example.mobideTemplate',
        'com.example.mobideTemplate.RunnerTests',
      ];

      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'ios/Runner.xcodeproj/project.pbxproj',
          content: utf8.encode(
            identifiers
                .map((id) => 'PRODUCT_BUNDLE_IDENTIFIER = $id;')
                .join('\n'),
          ),
        ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = contentOf(
        result,
        'ios/Runner.xcodeproj/project.pbxproj',
      );

      expect(
        RegExp('PRODUCT_BUNDLE_IDENTIFIER = org\\.example\\.my_new_app;')
            .allMatches(output)
            .length,
        3,
      );
      expect(
        RegExp(
          r'PRODUCT_BUNDLE_IDENTIFIER = org\.example\.my_new_app\.RunnerTests;',
        ).allMatches(output).length,
        3,
      );
      expect(output, isNot(contains('com.example.mobideTemplate')));
    });

    test('rejects an unexpected iOS Xcode identifier count', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'ios/Runner.xcodeproj/project.pbxproj',
          content: utf8.encode(
            'PRODUCT_BUNDLE_IDENTIFIER = com.example.mobideTemplate;',
          ),
        ),
      ]);

      expect(
        () => transformer.transform(input, metadata()),
        throwsFormatException,
      );
    });

    test('updates macOS Xcode test identifiers', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'macos/Runner.xcodeproj/project.pbxproj',
          content: utf8.encode(List.filled(
            3,
            'PRODUCT_BUNDLE_IDENTIFIER = '
                'com.example.mobideTemplate.RunnerTests;',
          ).join('\n')),
        ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = contentOf(
        result,
        'macos/Runner.xcodeproj/project.pbxproj',
      );

      expect(
        RegExp(
          r'PRODUCT_BUNDLE_IDENTIFIER = org\.example\.my_new_app\.RunnerTests;',
        ).allMatches(output).length,
        3,
      );
    });

    test('moves Kotlin MainActivity to the new package path', () {
      const oldPath =
          'android/app/src/main/kotlin/com/example/mobide_template/MainActivity.kt';
      const newPath =
          'android/app/src/main/kotlin/org/example/my_new_app/MainActivity.kt';

      final input = archive([
        ValidatedTemplateEntry.file(
          path: oldPath,
          content: utf8.encode(
            'package com.example.mobide_template\nclass MainActivity',
          ),
        ),
      ]);

      final result = transformer.transform(input, metadata());

      expect(result.entries.single.path, newPath);
      expect(
        contentOf(result, newPath),
        contains('package org.example.my_new_app'),
      );
    });

    test('updates Android namespace and application id', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'android/app/build.gradle.kts',
          content: utf8.encode('''
android {
    namespace = "com.example.mobide_template"
    defaultConfig {
        applicationId = "com.example.mobide_template"
    }
}
'''),
        ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = contentOf(result, 'android/app/build.gradle.kts');

      expect(output, contains('namespace = "org.example.my_new_app"'));
      expect(output, contains('applicationId = "org.example.my_new_app"'));
      expect(output, isNot(contains('com.example.mobide_template')));
    });

    test('updates Android manifest label and escapes XML characters', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'android/app/src/main/AndroidManifest.xml',
          content: utf8.encode(
            '<application android:label="mobide_template" />',
          ),
        ),
      ]);

      final result = transformer.transform(
        input,
        metadata(displayName: 'Tom & Jerry'),
      );

      expect(
        contentOf(result, 'android/app/src/main/AndroidManifest.xml'),
        contains('android:label="Tom &amp; Jerry"'),
      );
    });

    test('updates Linux binary name and application id', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'linux/CMakeLists.txt',
          content: utf8.encode('''
set(BINARY_NAME "mobide_template")
set(APPLICATION_ID "com.example.mobide_template")
'''),
        ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = contentOf(result, 'linux/CMakeLists.txt');

      expect(output, contains('set(BINARY_NAME "my_new_app")'));
      expect(output, contains('set(APPLICATION_ID "org.example.my_new_app")'));
    });

    test('updates Linux GTK window title', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'linux/runner/my_application.cc',
          content: utf8.encode(
            'gtk_window_set_title(window, "mobide_template");',
          ),
        ),
      ]);

      final result = transformer.transform(input, metadata());

      expect(
        contentOf(result, 'linux/runner/my_application.cc'),
        contains('gtk_window_set_title(window, "My New App");'),
      );
    });

    test('updates macOS app configuration', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'macos/Runner/Configs/AppInfo.xcconfig',
          content: utf8.encode('''
PRODUCT_NAME = mobide_template
PRODUCT_BUNDLE_IDENTIFIER = com.example.mobideTemplate
PRODUCT_COPYRIGHT = Copyright © 2026 com.example. All rights reserved.
'''),
        ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = contentOf(
        result,
        'macos/Runner/Configs/AppInfo.xcconfig',
      );

      expect(output, contains('PRODUCT_NAME = my_new_app'));
      expect(
        output,
        contains('PRODUCT_BUNDLE_IDENTIFIER = org.example.my_new_app'),
      );
      expect(output, contains('Copyright © 2026 org.example.'));
    });

    test('updates macOS scheme app name', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'macos/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme',
          content: utf8.encode('''
BuildableName = "mobide_template.app"
BuildableName = "mobide_template.app"
BuildableName = "mobide_template.app"
BuildableName = "mobide_template.app"
BuildableName = "mobide_template.app"
'''),
        ),
      ]);

      final result = transformer.transform(input, metadata());

      final output = contentOf(
        result,
        'macos/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme',
      );

      expect('BuildableName = "my_new_app.app"'.allMatches(output).length, 5);
      expect(output, isNot(contains('mobide_template.app')));
    });

    test('updates web page titles and visible app name', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'web/index.html',
          content: utf8.encode('''
<meta name="apple-mobile-web-app-title" content="mobide_template">
<title>mobide_template</title>
'''),
        ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = contentOf(result, 'web/index.html');

      expect(
        output,
        contains('name="apple-mobile-web-app-title" content="My New App"'),
      );
      expect(output, contains('<title>My New App</title>'));
    });

    test('updates web manifest name and short name', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'web/manifest.json',
          content: utf8.encode(jsonEncode({
            'name': 'mobide_template',
            'short_name': 'mobide_template',
            'display': 'standalone',
          })),
        ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = jsonDecode(
        contentOf(result, 'web/manifest.json'),
      ) as Map<String, dynamic>;

      expect(output['name'], 'My New App');
      expect(output['short_name'], 'My New App');
      expect(output['display'], 'standalone');
    });

    test('updates Windows CMake project and binary names', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'windows/CMakeLists.txt',
          content: utf8.encode('''
project(mobide_template LANGUAGES CXX)
set(BINARY_NAME "mobide_template")
'''),
        ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = contentOf(result, 'windows/CMakeLists.txt');

      expect(output, contains('project(my_new_app LANGUAGES CXX)'));
      expect(output, contains('set(BINARY_NAME "my_new_app")'));
    });

    test('updates Windows window title', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'windows/runner/main.cpp',
          content: utf8.encode(
            'window.Create(L"mobide_template",',
          ),
        ),
      ]);

      final result = transformer.transform(input, metadata());

      expect(
        contentOf(result, 'windows/runner/main.cpp'),
        contains('window.Create(L"My New App"'),
      );
    });

    test('updates Windows resource metadata', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'windows/runner/Runner.rc',
          content: utf8.encode('''
VALUE "CompanyName", "com.example"
VALUE "FileDescription", "mobide_template"
VALUE "InternalName", "mobide_template"
VALUE "LegalCopyright", "Copyright (C) 2026 com.example. All rights reserved."
VALUE "OriginalFilename", "mobide_template.exe"
VALUE "ProductName", "mobide_template"
'''),
        ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = contentOf(result, 'windows/runner/Runner.rc');

      expect(output, contains('VALUE "CompanyName", "org.example"'));
      expect(output, contains('VALUE "FileDescription", "My New App"'));
      expect(output, contains('VALUE "InternalName", "my_new_app"'));
      expect(
        output,
        contains(
          'VALUE "LegalCopyright", '
          '"Copyright (C) 2026 org.example. All rights reserved."',
        ),
      );
      expect(
        output,
        contains('VALUE "OriginalFilename", "my_new_app.exe"'),
      );
      expect(output, contains('VALUE "ProductName", "My New App"'));
    });

    test(
      'validates and transforms the generated Flutter 3.50.3 template',
      () async {
        final templateFile = File(
          'assets/templates/flutter-template-3.50.3.zip',
        );
        final validation = const FlutterTemplateArchiveValidator().validate(
          await templateFile.readAsBytes(),
        );

        expect(
          validation.isValid,
          isTrue,
          reason: 'Generated Flutter template validation failed: '
              '${validation.error}',
        );

        final transformed = transformer.transform(
          validation.template!,
          metadata(),
        );
        final windowsResources = contentOf(
          transformed,
          'windows/runner/Runner.rc',
        );

        expect(
          windowsResources,
          contains(
            'VALUE "LegalCopyright", '
            '"Copyright (C) 2026 org.example.',
          ),
        );
      },
      skip: !File(
        'assets/templates/flutter-template-3.50.3.zip',
      ).existsSync(),
    );

    test('updates README heading', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'README.md',
          content: utf8.encode('# mobide_template\n'),
        ),
      ]);

      final result = transformer.transform(input, metadata());

      expect(contentOf(result, 'README.md'), contains('# My New App'));
    });

    test('updates all four module references in IDEA modules file', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: '.idea/modules.xml',
          content: utf8.encode('''
<module fileurl="file://mobide_template.iml" filepath="mobide_template.iml" />
<module fileurl="file://mobide_template_android.iml" filepath="mobide_template_android.iml" />
''',
        ),
          ),
      ]);

      final result = transformer.transform(input, metadata());
      final output = contentOf(result, '.idea/modules.xml');

      expect('my_new_app'.allMatches(output).length, 4);
      expect(output, isNot(contains('mobide_template')));
    });

    test('preserves binary content byte-for-byte', () {
      final bytes = <int>[0, 255, 17, 128, 42, 0, 99];
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'assets/images/icon.png',
          content: bytes,
        ),
      ]);

      final result = transformer.transform(input, metadata());

      expect(result.entries.single.content, orderedEquals(bytes));
    });

    test('does not modify the input archive', () {
      const oldPath =
          'android/app/src/main/kotlin/com/example/mobide_template/MainActivity.kt';
      final original = utf8.encode(
        'package com.example.mobide_template',
      );
      final input = archive([
        ValidatedTemplateEntry.file(
          path: oldPath,
          content: original,
        ),
      ]);

      transformer.transform(input, metadata());

      expect(input.entries.single.path, oldPath);
      expect(input.entries.single.content, orderedEquals(original));
    });

    test('rejects invalid metadata', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'README.md',
          content: utf8.encode('# mobide_template'),
        ),
      ]);

      expect(
        () => transformer.transform(
          input,
          metadata(packageName: 'Invalid-Package'),
        ),
        throwsArgumentError,
      );
    });

    test('rejects a file used as a parent of another entry', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'conflict',
          content: utf8.encode('file'),
        ),
        const ValidatedTemplateEntry.directory(path: 'conflict/child'),
      ]);

      expect(
        () => transformer.transform(input, metadata()),
        throwsFormatException,
      );
    });

    test('rejects duplicate paths regardless of entry type', () {
      final input = archive([
        ValidatedTemplateEntry.file(
          path: 'same',
          content: utf8.encode('file'),
        ),
        const ValidatedTemplateEntry.directory(path: 'same'),
      ]);

      expect(
        () => transformer.transform(input, metadata()),
        throwsFormatException,
      );
    });
  });
}
