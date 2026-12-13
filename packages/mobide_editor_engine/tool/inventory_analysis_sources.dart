import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:path/path.dart' as p;

String readFile(String path) => File(path).readAsStringSync();

String canonicalPath(String path) {
  final absolute = p.normalize(p.absolute(path));
  try {
    return p.normalize(File(absolute).resolveSymbolicLinksSync());
  } on FileSystemException {
    return absolute;
  }
}

class LibraryMapVisitor extends RecursiveAstVisitor<void> {
  final Map<String, String> libraries = {};

  @override
  void visitMapLiteralEntry(MapLiteralEntry node) {
    final key = node.key;
    final value = node.value;

    if (key is StringLiteral &&
        key.stringValue?.startsWith('dart:') == true &&
        value is InstanceCreationExpression) {
      final arguments = value.argumentList.arguments;

      if (arguments.isNotEmpty && arguments.first is StringLiteral) {
        final uri = key.stringValue!;
        final relative = (arguments.first as StringLiteral).stringValue;

        if (relative != null && relative.isNotEmpty) {
          libraries[uri] = relative;
        }
      }
    }

    super.visitMapLiteralEntry(node);
  }
}

Map<String, String> readSdkLibraryMap(String sdk) {
  final file = p.join(
    sdk,
    'lib/_internal/sdk_library_metadata/lib/libraries.dart',
  );

  final parsed = parseString(content: readFile(file), path: file);

  if (parsed.errors.isNotEmpty) {
    throw StateError(
      'Cannot parse Dart SDK libraries.dart: ${parsed.errors.length} errors',
    );
  }

  final visitor = LibraryMapVisitor();
  parsed.unit.accept(visitor);
  return visitor.libraries;
}

String decodeYamlScalar(String value) {
  final text = value.trim();

  if (text.length >= 2 &&
      text.startsWith('"') &&
      text.endsWith('"')) {
    final decoded = jsonDecode(text);
    if (decoded is String) return decoded;
  }

  if (text.length >= 2 &&
      text.startsWith("'") &&
      text.endsWith("'")) {
    return text.substring(1, text.length - 1).replaceAll("''", "'");
  }

  final comment = text.indexOf(' #');
  return comment < 0 ? text : text.substring(0, comment).trim();
}

Map<String, String> readEmbedderMap(String sky) {
  final file = p.join(sky, '_embedder.yaml');
  final lines = readFile(file).split('\n');
  final result = <String, String>{};
  var inside = false;

  for (final line in lines) {
    final trimmed = line.trim();

    if (trimmed == 'embedded_libs:') {
      inside = true;
      continue;
    }

    if (!inside || trimmed.isEmpty || trimmed.startsWith('#')) {
      continue;
    }

    final indented =
        line.startsWith(' ') || line.startsWith('\t');

    if (!indented) {
      inside = false;
      continue;
    }

    final separator = trimmed.indexOf(': ');
    if (separator <= 0) continue;

    final uri = decodeYamlScalar(
      trimmed.substring(0, separator),
    );
    final relative = decodeYamlScalar(
      trimmed.substring(separator + 2),
    );

    if (uri.startsWith('dart:') && relative.isNotEmpty) {
      result[uri] = relative;
    }
  }

  if (!result.containsKey('dart:ui')) {
    throw StateError(
      'Flutter embedder mapping does not contain dart:ui. '
      'The YAML mapping could not be read reliably.',
    );
  }

  return result;
}

Uri resolvePackageUri(Uri rootUri, String packageUriText) {
  final packageBaseUri = rootUri.path.endsWith('/')
      ? rootUri
      : rootUri.replace(path: '${rootUri.path}/');

  return packageBaseUri.resolve(packageUriText);
}

Map<String, String> readPackageRoots(String configPath) {
  final configFile = File(configPath);

  if (!configFile.existsSync()) {
    throw StateError('Package configuration not found: $configPath');
  }

  final decoded = jsonDecode(readFile(configPath));
  if (decoded is! Map || decoded['packages'] is! List) {
    throw StateError('Invalid package_config.json structure.');
  }

  final configUri = configFile.absolute.uri;
  final result = <String, String>{};

  for (final item in decoded['packages'] as List) {
    if (item is! Map) continue;

    final name = item['name'];
    final rootUriText = item['rootUri'];
    final packageUriText = item['packageUri'] ?? 'lib/';

    if (name is! String ||
        rootUriText is! String ||
        packageUriText is! String) {
      continue;
    }

    final rootUri = configUri.resolve(rootUriText);
    final packageUri = resolvePackageUri(rootUri, packageUriText);

    if (packageUri.scheme != 'file') {
      continue;
    }

    final packagePath = canonicalPath(packageUri.toFilePath());

    if (Directory(packagePath).existsSync()) {
      result[name] = packagePath;
    }
  }

  if (!result.containsKey('flutter')) {
    Map? flutterEntry;

    for (final item in decoded['packages'] as List) {
      if (item is Map && item['name'] == 'flutter') {
        flutterEntry = item;
        break;
      }
    }

    final rootUriText = flutterEntry?['rootUri'];
    final packageUriText = flutterEntry?['packageUri'] ?? 'lib/';
    final resolvedRoot = rootUriText is String
        ? configUri.resolve(rootUriText)
        : null;
    final resolvedPackage = resolvedRoot != null &&
            packageUriText is String
        ? resolvePackageUri(resolvedRoot, packageUriText)
        : null;
    final packagePath = resolvedPackage?.scheme == 'file'
        ? canonicalPath(resolvedPackage!.toFilePath())
        : null;

    throw StateError([
      'Flutter package could not be resolved from package_config.json.',
      'Config: ${configFile.absolute.path}',
      'Flutter entry found: ${flutterEntry != null}',
      'rootUri: $rootUriText',
      'packageUri: $packageUriText',
      'resolved root: $resolvedRoot',
      'resolved package: $resolvedPackage',
      'package directory: $packagePath',
      'package directory exists: ${packagePath != null && Directory(packagePath).existsSync()}',
    ].join('\n'));
  }

  return result;
}

class ScanResult {
  final Set<String> files = {};
  final Set<String> missingFiles = {};
  final Set<String> unresolvedDartUris = {};
  final Set<String> unresolvedPackageUris = {};
  final Set<String> externalPaths = {};
  final Set<String> parseErrors = {};
}

bool isInsideAny(String path, List<String> roots) {
  return roots.any(
    (root) => path == root || p.isWithin(root, path),
  );
}

void addUri({
  required String uri,
  required String currentFile,
  required List<MapEntry<String, Map<String, String>>> mappings,
  required List<String> roots,
  required Map<String, String> packageRoots,
  required List<String> queue,
  required ScanResult result,
}) {
  if (uri.isEmpty ||
      uri.startsWith('http:') ||
      uri.startsWith('https:') ||
      uri.startsWith('data:')) {
    return;
  }

  String? target;

  if (uri.startsWith('dart:')) {
    for (final mapping in mappings) {
      final relative = mapping.value[uri];

      if (relative != null) {
        target = p.join(mapping.key, relative);
        break;
      }
    }

    if (target == null) {
      result.unresolvedDartUris.add(uri);
      return;
    }
  } else if (uri.startsWith('package:')) {
    final parts = uri.substring('package:'.length).split('/');
    if (parts.isEmpty || parts.first.isEmpty) {
      result.unresolvedPackageUris.add(uri);
      return;
    }

    final packageRoot = packageRoots[parts.first];
    if (packageRoot == null) {
      result.unresolvedPackageUris.add(uri);
      return;
    }

    target = p.joinAll([packageRoot, ...parts.skip(1)]);
  } else if (uri.startsWith('file:')) {
    final parsedUri = Uri.tryParse(uri);
    if (parsedUri == null || parsedUri.scheme != 'file') return;
    target = parsedUri.toFilePath();
  } else {
    target = p.join(p.dirname(currentFile), uri);
  }

  final absolute = p.normalize(p.absolute(target));
  final normalized = canonicalPath(absolute);

  if (!isInsideAny(normalized, roots)) {
    result.externalPaths.add('$uri -> $normalized');
    return;
  }

  if (!File(normalized).existsSync()) {
    result.missingFiles.add(normalized);
    return;
  }

  if (normalized.endsWith('.dart')) {
    queue.add(normalized);
  }
}

ScanResult scan({
  required List<String> roots,
  required List<MapEntry<String, Map<String, String>>> mappings,
  required Map<String, String> packageRoots,
  required List<String> seeds,
}) {
  final result = ScanResult();
  final queue = <String>[...seeds];

  while (queue.isNotEmpty) {
    final file = canonicalPath(queue.removeLast());

    if (result.files.contains(file)) continue;

    if (!File(file).existsSync()) {
      result.missingFiles.add(file);
      continue;
    }

    if (!isInsideAny(file, roots)) {
      result.externalPaths.add('seed -> $file');
      continue;
    }

    result.files.add(file);

    final parsed = parseString(
      content: readFile(file),
      path: file,
    );

    if (parsed.errors.isNotEmpty) {
      result.parseErrors.add(
        '$file: ${parsed.errors.length} parser error(s)',
      );
    }

    for (final directive in parsed.unit.directives) {
      if (directive is ImportDirective || directive is ExportDirective) {
        final baseUri = directive is ImportDirective
            ? directive.uri.stringValue
            : (directive as ExportDirective).uri.stringValue;

        addUri(
          uri: baseUri ?? '',
          currentFile: file,
          mappings: mappings,
          roots: roots,
          packageRoots: packageRoots,
          queue: queue,
          result: result,
        );

        final configurations = directive is ImportDirective
            ? directive.configurations
            : (directive as ExportDirective).configurations;

        for (final configuration in configurations) {
          addUri(
            uri: configuration.uri.stringValue ?? '',
            currentFile: file,
            mappings: mappings,
            roots: roots,
            packageRoots: packageRoots,
            queue: queue,
            result: result,
          );
        }
      } else if (directive is PartDirective) {
        addUri(
          uri: directive.uri.stringValue ?? '',
          currentFile: file,
          mappings: mappings,
          roots: roots,
          packageRoots: packageRoots,
          queue: queue,
          result: result,
        );
      }
    }
  }

  return result;
}

List<String> publicDartEntrypoints(String root) {
  final directory = Directory(root);
  if (!directory.existsSync()) return [];

  return directory
      .listSync(followLinks: false)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .map((file) => canonicalPath(file.path))
      .toList();
}

int totalBytes(Iterable<String> files) {
  var total = 0;

  for (final file in files.toSet()) {
    if (File(file).existsSync()) {
      total += File(file).lengthSync();
    }
  }

  return total;
}

void report(String title, Iterable<String> files) {
  final unique = files.toSet();
  final bytes = totalBytes(unique);

  print('\n===== $title =====');
  print('Files: ${unique.length}');
  print('Bytes: $bytes');
  print('MiB: ${(bytes / 1048576).toStringAsFixed(2)}');
}

void reportIssues(String title, Set<String> issues) {
  print('\n===== $title =====');

  if (issues.isEmpty) {
    print('None');
    return;
  }

  for (final issue in issues.toList()..sort()) {
    print(issue);
  }
}

void main(List<String> args) {
  if (args.length != 4) {
    stderr.writeln(
      'Usage: inventory_analysis_sources.dart SDK_ROOT SKY_LIB FLUTTER_LIB PACKAGE_CONFIG',
    );
    exitCode = 2;
    return;
  }

  final sdk = canonicalPath(args[0]);
  final sky = canonicalPath(args[1]);
  final flutter = canonicalPath(args[2]);
  final packageConfig = p.normalize(p.absolute(args[3]));

  for (final root in [sdk, sky, flutter]) {
    if (!Directory(root).existsSync()) {
      stderr.writeln('Missing resource directory: $root');
      exitCode = 2;
      return;
    }
  }

  try {
    final sdkLib = canonicalPath(p.join(sdk, 'lib'));
    final packageRoots = readPackageRoots(packageConfig);

    final roots = <String>{
      sdkLib,
      sky,
      flutter,
      ...packageRoots.values,
    }.toList();

    final sdkMap = readSdkLibraryMap(sdk);
    final skyMap = readEmbedderMap(sky);

    print('===== Library and package configuration =====');
    print('Dart SDK libraries: ${sdkMap.length}');
    print('Flutter embedder mappings: ${skyMap.length}');
    print('Resolved packages: ${packageRoots.length}');
    print('Package configuration: $packageConfig');

    if (sdkMap.isEmpty || skyMap.isEmpty) {
      throw StateError('An SDK or Flutter embedder library map is empty.');
    }

    final sdkResult = scan(
      roots: roots,
      mappings: [MapEntry(sdkLib, sdkMap)],
      packageRoots: packageRoots,
      seeds: sdkMap.values.map((path) => p.join(sdkLib, path)).toList(),
    );

    final skyResult = scan(
      roots: roots,
      mappings: [
        MapEntry(sky, skyMap),
        MapEntry(sdkLib, sdkMap),
      ],
      packageRoots: packageRoots,
      seeds: skyMap.values.map((path) => p.join(sky, path)).toList(),
    );

    final flutterResult = scan(
      roots: roots,
      mappings: [
        MapEntry(sky, skyMap),
        MapEntry(sdkLib, sdkMap),
      ],
      packageRoots: packageRoots,
      seeds: publicDartEntrypoints(flutter),
    );

    final sdkAndSky = {
      ...sdkResult.files,
      ...skyResult.files,
    };

    final skyOnly = skyResult.files.difference(sdkResult.files);

    final allSources = {
      ...sdkAndSky,
      ...flutterResult.files,
    };

    report('Dart SDK dependency closure', sdkResult.files);
    report('sky_engine dependency closure', skyOnly);
    report('Dart SDK + sky_engine unique sources', sdkAndSky);
    report('Flutter and transitive package dependency closure',
        flutterResult.files);
    report('All candidate sources without duplicates', allSources);

    report(
      'Package configuration metadata',
      [packageConfig],
    );

    final metadata = [
      p.join(sdk, 'version'),
      p.join(
        sdk,
        'lib/_internal/allowed_experiments.json',
      ),
      p.join(
        sdk,
        'lib/_internal/sdk_library_metadata/lib/libraries.dart',
      ),
      p.join(sky, '_embedder.yaml'),
    ].where((file) => File(file).existsSync());

    report('SDK and embedder metadata files', metadata);

    final missing = {
      ...sdkResult.missingFiles,
      ...skyResult.missingFiles,
      ...flutterResult.missingFiles,
    };

    final unresolvedDart = {
      ...sdkResult.unresolvedDartUris,
      ...skyResult.unresolvedDartUris,
      ...flutterResult.unresolvedDartUris,
    };

    final unresolvedPackages = {
      ...sdkResult.unresolvedPackageUris,
      ...skyResult.unresolvedPackageUris,
      ...flutterResult.unresolvedPackageUris,
    };

    final external = {
      ...sdkResult.externalPaths,
      ...skyResult.externalPaths,
      ...flutterResult.externalPaths,
    };

    final parseErrors = {
      ...sdkResult.parseErrors,
      ...skyResult.parseErrors,
      ...flutterResult.parseErrors,
    };

    reportIssues('Missing source files', missing);
    reportIssues('Unresolved Dart SDK URIs', unresolvedDart);
    reportIssues('Unresolved package URIs', unresolvedPackages);
    reportIssues('Paths outside scanned roots', external);
    reportIssues('Dart parser errors', parseErrors);

    print('\n===== Final validation =====');

    final failed = missing.isNotEmpty ||
        unresolvedDart.isNotEmpty ||
        unresolvedPackages.isNotEmpty ||
        external.isNotEmpty ||
        parseErrors.isNotEmpty;

    if (failed) {
      print('FAILED: The source inventory is incomplete.');
      exitCode = 1;
    } else {
      print('PASSED: All discovered source dependencies are accounted for.');
    }

    print(
      'This inventory measures source dependencies only. '
      'It does not prove runtime sufficiency for AnalysisContextCollection.',
    );
  } catch (error, stack) {
    stderr.writeln('Inventory failed: $error');
    stderr.writeln(stack);
    exitCode = 1;
  }
}
