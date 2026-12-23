import 'dart:typed_data';

import '../domain/template_extraction.dart';
import 'saf_workspace_gateway.dart';

class GatewaySafTemplateWriter implements SafTemplateWriter {
  GatewaySafTemplateWriter({
    required SafWorkspaceGateway workspaceGateway, // ignore: prefer_initializing_formals
    required SafFileManagerGateway fileManagerGateway, // ignore: prefer_initializing_formals
  })  : _workspaceGateway = workspaceGateway,
        _fileManagerGateway = fileManagerGateway;

  final SafWorkspaceGateway _workspaceGateway;
  final SafFileManagerGateway _fileManagerGateway;

  void _validateUri(String uri) {
    if (!uri.startsWith('content://')) {
      throw ArgumentError.value(uri, 'uri', 'A SAF content URI is required.');
    }
  }

  void _validateSegment(String segment) {
    if (segment.isEmpty ||
        segment == '.' ||
        segment == '..' ||
        segment.trim() != segment ||
        segment.contains('/') ||
        segment.contains(String.fromCharCode(92)) ||
        segment.contains(':') ||
        segment.endsWith('.') ||
        RegExp(r'[\x00-\x1F]').hasMatch(segment)) {
      throw ArgumentError.value(segment, 'pathSegment', 'Invalid path segment.');
    }
  }

  @override
  Future<String> ensureDirectory(
    String rootUri,
    List<String> pathSegments,
  ) async {
    _validateUri(rootUri);
    for (final segment in pathSegments) {
      _validateSegment(segment);
    }

    final directoryUri = await _workspaceGateway.ensureDirectory(
      rootUri,
      pathSegments,
    );
    _validateUri(directoryUri);

    final directory = await _fileManagerGateway.stat(directoryUri);
    if (directory == null ||
        directory.uri != directoryUri ||
        !directory.isDirectory) {
      throw StateError('The storage provider did not create a valid directory.');
    }

    return directoryUri;
  }

  @override
  Future<void> writeFile(
    String directoryUri,
    String fileName,
    List<int> content,
  ) async {
    _validateUri(directoryUri);
    _validateSegment(fileName);

    final directory = await _fileManagerGateway.stat(directoryUri);
    if (directory == null ||
        directory.uri != directoryUri ||
        !directory.isDirectory) {
      throw StateError('The destination is not a valid directory.');
    }

    final created = await _fileManagerGateway.createFileBytes(
      directoryUri,
      fileName,
      Uint8List.fromList(content),
    );

    late Object verificationError;

    try {
      _validateUri(created.uri);

      if (!created.isDirectory &&
          created.name == fileName &&
          created.length == content.length) {
        return;
      }

      verificationError = StateError(
        'The storage provider did not create the expected file.',
      );
    } catch (error) {
      verificationError = error;
    }

    try {
      _validateUri(created.uri);
      await _fileManagerGateway.delete(created.uri);
    } catch (recoveryError) {
      throw SafGatewayRecoveryException(
        operation: 'writeTemplateFile',
        recoveryUri: created.uri,
        operationError: verificationError,
        recoveryError: recoveryError,
      );
    }

    throw verificationError;
  }
}
