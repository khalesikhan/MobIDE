import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:path/path.dart' as p;

Future<void> validateProject({
  required String label,
  required String sdkPath,
  required String projectRoot,
  required String probePath,
  required String source,
}) async {
  final probe = File(probePath);
  AnalysisContextCollection? collection;

  try {
    await probe.parent.create(recursive: true);
    await probe.writeAsString(source);

    collection = AnalysisContextCollection(
      includedPaths: [projectRoot],
      sdkPath: sdkPath,
    );

    final context = collection.contextFor(probePath);
    final result =
        await context.currentSession.getResolvedUnit(probePath);

    print('\n===== $label =====');

    if (result is! ResolvedUnitResult) {
      throw StateError(
        'Analyzer did not produce ResolvedUnitResult. '
        'Actual result: ${result.runtimeType}',
      );
    }

    print('Resolved unit: ${result.unit.runtimeType}');
    print('Diagnostics: ${result.errors.length}');

    if (result.errors.isNotEmpty) {
      for (final error in result.errors) {
        stderr.writeln(
          '${error.errorCode.name}: ${error.message}',
        );
      }

      throw StateError('$label returned analyzer diagnostics.');
    }

    print('PASSED: No analyzer diagnostics.');
  } finally {
    try {
      final activeCollection = collection;
      if (activeCollection != null) {
        await activeCollection.dispose();
      }
    } finally {
      if (await probe.exists()) {
        await probe.delete();
      }
    }
  }
}

Future<void> main(List<String> args) async {
  if (args.length != 3) {
    stderr.writeln(
      'Usage: validate_analyzer_runtime.dart SDK_ROOT ENGINE_ROOT FLUTTER_APP_ROOT',
    );
    exitCode = 2;
    return;
  }

  final sdk = p.normalize(p.absolute(args[0]));
  final engine = p.normalize(p.absolute(args[1]));
  final app = p.normalize(p.absolute(args[2]));

  if (!File(
    p.join(engine, '.dart_tool', 'package_config.json'),
  ).existsSync()) {
    throw StateError('Engine package configuration is missing.');
  }

  if (!File(
    p.join(app, '.dart_tool', 'package_config.json'),
  ).existsSync()) {
    throw StateError('Flutter app package configuration is missing.');
  }

  try {
    await validateProject(
      label: 'Dart SDK + MobIDE Engine',
      sdkPath: sdk,
      projectRoot: engine,
      probePath: p.join(
        engine,
        'tool',
        '.mobide_dart_runtime_probe.dart',
      ),
      source: '''
import 'dart:async';
import 'dart:convert';

Future<void> main() async {
  final value = await Future<String>.value('MobIDE');
  final encoded = jsonEncode(value);

  if (encoded != '"MobIDE"') {
    throw StateError('Unexpected Dart SDK result.');
  }
}
''',
    );

    await validateProject(
      label: 'Flutter framework + sky_engine',
      sdkPath: sdk,
      projectRoot: app,
      probePath: p.join(
        app,
        'lib',
        '.mobide_flutter_runtime_probe.dart',
      ),
      source: '''
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

void main() {
  runApp(
    MaterialApp(
      home: SizedBox(width: ui.Size.zero.width),
    ),
  );
}
''',
    );

    print('\nPASSED: Both Analyzer runtime probes completed.');
  } catch (error, stack) {
    stderr.writeln('\nFAILED: Analyzer runtime validation.');
    stderr.writeln(error);
    stderr.writeln(stack);
    exitCode = 1;
  }
}
