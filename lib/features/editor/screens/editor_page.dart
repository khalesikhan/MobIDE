import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobide_editor_flutter/mobide_editor_flutter.dart';

import '../../../l10n/generated/app_localizations.dart';

import '../application/editor_session.dart';
import '../application/workspace_editor_session.dart';
import '../application/editor_file_operations.dart';
import '../../projects/application/saf_project_controller.dart';
import '../application/editor_document_manager.dart';
import '../utils/project_file_support.dart';
import '../widgets/project_file_browser.dart';
import '../widgets/code_editor_surface.dart';
import '../widgets/programming_keyboard.dart';

class EditorPage extends StatefulWidget {
  const EditorPage({
    super.key,
    this.session,
    this.workspaceController,
    this.initialPath,
    this.initialDocument,
  }) : assert(
          (initialPath == null) == (initialDocument == null),
          'An initial path and document must be provided together.',
        );

  final EditorSession? session;
  final SafProjectController? workspaceController;
  final String? initialPath;
  final EditorDocument? initialDocument;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  static const _backgroundColor = Color(0xFF111A27);
  static const _editorColor = Color(0xFF1E2938);
  static const _textColor = Color(0xFFD4DCE7);
  static const _accentColor = Color(0xFFFF7547);

  EditorSession? _session;
  bool _ownsSession = false;
  late EditorController _engine;
  late EditorDocumentManager _documentManager;
  late FlutterTextEditorAdapter _adapter;
  late TextEditingController _textController;

  SyntaxDiagnosticsController? _diagnosticsController;
  StreamSubscription<List<EditorDiagnostic>>? _diagnosticsSubscription;
  StreamSubscription<EditorDocument>? _documentSubscription;
  StreamSubscription<Map<String, String>>? _pathChangesSubscription;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final FocusNode _editorFocusNode = FocusNode();

  bool _showSearchPanel = false;
  bool _showProblemsPanel = false;
  bool _showExplorerPanel = false;
  EditorPanelPosition _explorerPanelPosition = EditorPanelPosition.left;
  double _explorerPanelHeight = 260;
  double _explorerPanelWidth = 280;
  ProblemsPanelPosition _problemsPanelPosition =
      ProblemsPanelPosition.bottom;
  double _problemsPanelHeight = 230;
  double _problemsPanelWidth = 300;
  List<EditorDiagnostic> _diagnostics = const [];
  String? _activePath;
  List<WorkspaceFile> _projectFiles = const [];
  int _projectFilesRequestId = 0;
  int _explorerRefreshToken = 0;
  String? _selectedExplorerPath;
  bool? _selectedExplorerIsDirectory;
  final Set<String> _expandedExplorerFolders = {};
  bool _explorerRootExpanded = false;
  Future<void> _workspaceStateSaveTail = Future<void>.value();
  bool _multiSelectionMode = false;
  final Set<String> _multiSelectedExplorerPaths = {};
  List<String> _pendingMoveSourcePaths = const [];
  String? _pendingDestinationAction;
  String? _pendingSaveAsName;
  String? _destinationPath;
  bool _isSwitchingFile = false;
  bool _isRestoringWorkspaceState = false;
  bool _isSaving = false;
  bool _allowPop = false;
  bool _isHandlingExit = false;
  bool _exitAfterSaveAs = false;

  @override
  void initState() {
    super.initState();

    const welcomeDocument = EditorDocument(
      id: 'mobide-welcome',
      text: '''void main() {
  final appName = 'MobIDE';
  print('Welcome to \$appName');
}''',
    );

    _session = widget.session;
    _documentManager = EditorDocumentManager(
      initialScratchDocument: widget.initialPath == null
          ? (widget.initialDocument ?? welcomeDocument)
          : welcomeDocument,
    );

    _engine = EditorController(
      document: widget.initialDocument ?? _documentManager.scratchDocument,
    );

    _activePath = widget.initialPath;
    final session = _session;
    if (session != null) {
      unawaited(_refreshProjectFiles());
      if (session is EditorSessionPathChanges) {
        _pathChangesSubscription =
              (session as EditorSessionPathChanges).pathChanges.listen(
        (mappings) => unawaited(_handleSessionPathChanges(mappings)),
      );
      }
    }
    _adapter = FlutterTextEditorAdapter();
    unawaited(_adapter.attach(_engine));
    _textController = _adapter.textController;

    _documentSubscription = _engine.documentChanges.listen((document) {
      final activePath = _activePath;

      if (activePath == null) {
        _documentManager.updateScratchDocument(document);
        return;
      }

      final session = _session;
      if (session != null) {
        session.updateDocument(activePath, document);
      }
    });

    final currentPath = widget.initialPath;
    if (currentPath != null && currentPath.toLowerCase().endsWith('.dart')) {
      final diagnosticsController = SyntaxDiagnosticsController(
        textController: _textController,
        path: currentPath,
      );
      _diagnosticsController = diagnosticsController;

      _diagnosticsSubscription =
          diagnosticsController.diagnostics.listen((diagnostics) {
        if (!mounted) return;
        _adapter.updateDiagnostics(diagnostics);
        setState(() {
          _diagnostics = List<EditorDiagnostic>.unmodifiable(diagnostics);
        });
      });
    }

    if (session != null) {
      unawaited(_restoreWorkspaceEditorState(session));
    }
  }

  Future<void> _restoreWorkspaceEditorState(EditorSession session) async {
    final controller = widget.workspaceController;
    if (controller == null || _isRestoringWorkspaceState) return;
    _isRestoringWorkspaceState = true;

    final pathBeforeRestore = _activePath;

    try {
      final workspaceId = session.workspace.id;
      final state = await controller.loadWorkspaceEditorState(workspaceId);

      if (!mounted ||
          !identical(_session, session) ||
          _activePath != pathBeforeRestore) {
        return;
      }

      final expanded = state['expandedFolders'];
      final savedPath = state['lastOpenedPath'];
      final rootExpanded = state['rootExpanded'];

      setState(() {
        _expandedExplorerFolders
          ..clear()
          ..addAll(
            expanded is List
                ? expanded.whereType<String>()
                : const <String>[],
          );
        _explorerRootExpanded =
            rootExpanded is bool ? rootExpanded : false;
      });

      var restoredPath = false;
      if (savedPath is String &&
          savedPath.isNotEmpty &&
          savedPath != _activePath &&
          ProjectFileSupport.isEditable(savedPath)) {
        final files = await session.listFiles();

        if (!mounted ||
            !identical(_session, session) ||
            _activePath != pathBeforeRestore) {
          return;
        }

        if (files.any((file) => file.path == savedPath)) {
          await _selectProjectFile(savedPath, restoring: true);
          restoredPath = _activePath == savedPath;
        }
      } else {
        restoredPath = savedPath == _activePath;
      }

      if (!restoredPath) {
        await _saveWorkspaceEditorState();
      }
    } catch (error, stackTrace) {
      debugPrint('Workspace editor-state restore warning: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _isRestoringWorkspaceState = false;
    }
  }

  Future<void> _saveWorkspaceEditorState() {
    final session = _session;
    final controller = widget.workspaceController;
    if (session == null || controller == null) {
      return Future<void>.value();
    }

    final workspaceId = session.workspace.id;
    final lastOpenedPath = _activePath;
    final expandedFolders = List<String>.unmodifiable(
      _expandedExplorerFolders,
    );
    final rootExpanded = _explorerRootExpanded;

    _workspaceStateSaveTail = _workspaceStateSaveTail
        .catchError((Object _) {})
        .then((_) => controller.saveWorkspaceEditorState(
              workspaceId,
              lastOpenedPath: lastOpenedPath,
              expandedFolders: expandedFolders,
              rootExpanded: rootExpanded,
            ))
        .catchError((Object _) {});
    return _workspaceStateSaveTail;
  }

  Future<void> _handleSessionPathChanges(
    Map<String, String> mappings,
  ) async {
    final session = _session;
    if (!mounted || session == null || mappings.isEmpty) return;

    final changedMappings = Map<String, String>.fromEntries(
      mappings.entries.where((entry) => entry.key != entry.value),
    );
    if (changedMappings.isEmpty) return;

    final activePath = _activePath;
    final newActivePath = activePath == null
        ? null
        : _mapWorkspacePath(activePath, changedMappings);
    final selectedPath = _selectedExplorerPath;
    final newSelectedPath = selectedPath == null
        ? null
        : _mapWorkspacePath(selectedPath, changedMappings);

    if (newSelectedPath != null && newSelectedPath != selectedPath) {
      _selectedExplorerPath = newSelectedPath;
    }

    final mappedExpandedFolders = _expandedExplorerFolders
        .map((path) => _mapWorkspacePath(path, changedMappings))
        .toSet();
    _expandedExplorerFolders
      ..clear()
      ..addAll(mappedExpandedFolders);

    if (newActivePath != null && newActivePath != activePath) {
      final mappedActivePath = newActivePath;
      _activePath = mappedActivePath;

      await _cleanupSafely(() async {
        await _diagnosticsSubscription?.cancel();
      });
      _diagnosticsSubscription = null;

      await _cleanupSafely(() async {
        await _diagnosticsController?.dispose();
      });
      _diagnosticsController = null;

      _diagnostics = const [];
      _adapter.updateDiagnostics(const []);

      if (mappedActivePath.toLowerCase().endsWith('.dart')) {
        final diagnosticsController = SyntaxDiagnosticsController(
          textController: _textController,
          path: mappedActivePath,
        );
        _diagnosticsController = diagnosticsController;
        _diagnosticsSubscription =
            diagnosticsController.diagnostics.listen((diagnostics) {
          if (!mounted ||
              !identical(_diagnosticsController, diagnosticsController)) {
            return;
          }

          _adapter.updateDiagnostics(diagnostics);
          setState(() {
            _diagnostics =
                List<EditorDiagnostic>.unmodifiable(diagnostics);
          });
        });
      }
    }

    if (mounted) {
      setState(() {});
      await _refreshProjectFiles();
      await _saveWorkspaceEditorState();
    }
  }

  String _mapWorkspacePath(
    String path,
    Map<String, String> mappings,
  ) {
    String? matchedPath;
    String? mappedPath;

    for (final entry in mappings.entries) {
      final oldPath = entry.key;
      if (path != oldPath && !path.startsWith('$oldPath/')) {
        continue;
      }

      if (matchedPath == null || oldPath.length > matchedPath.length) {
        matchedPath = oldPath;
        mappedPath = entry.value;
      }
    }

    if (matchedPath == null || mappedPath == null) return path;
    return '$mappedPath${path.substring(matchedPath.length)}';
  }

  Future<void> _cleanupSafely(
    Future<void> Function() cleanup,
  ) async {
    try {
      await cleanup();
    } catch (error, stackTrace) {
      debugPrint('Editor cleanup warning: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _releaseEditor() async {
    await _cleanupSafely(() async {
      await _documentSubscription?.cancel();
    });
    await _cleanupSafely(() async {
      await _pathChangesSubscription?.cancel();
    });
    await _cleanupSafely(() async {
      await _diagnosticsSubscription?.cancel();
    });
    await _cleanupSafely(() async {
      await _diagnosticsController?.dispose();
    });
    await _cleanupSafely(() async {
      await _adapter.detach();
    });
    await _cleanupSafely(() async {
      await _engine.dispose();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _replaceController.dispose();
    _editorFocusNode.dispose();

    if (_ownsSession) {
      _session?.close(discardChanges: true);
      _ownsSession = false;
    }
    unawaited(_releaseEditor());

    super.dispose();
  }


  Future<void> _openFolder() async {
    final controller = widget.workspaceController;
    if (controller == null ||
        _isSwitchingFile ||
        _isRestoringWorkspaceState ||
        _isSaving) {
      return;
    }

    WorkspaceEditorSession? pickedSession;
    try {
      pickedSession = await controller.pickGeneralWorkspace();

      if (!mounted) {
        pickedSession?.close(discardChanges: true);
        return;
      }

      if (pickedSession == null) {
        final message = controller.errorMessage;
        if (message != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(message)),
          );
        }
        return;
      }

      // Do not replace an existing project session from this general-editor action.
      if (_session != null) {
        pickedSession.close(discardChanges: true);
        return;
      }

      final attachedSession = pickedSession;

      setState(() {
        _session = attachedSession;
        _ownsSession = true;
        _projectFiles = const [];
        _showExplorerPanel = true;
      });

      _pathChangesSubscription = attachedSession.pathChanges.listen(
        (mappings) => unawaited(_handleSessionPathChanges(mappings)),
      );

      await _refreshProjectFiles();
      if (mounted && identical(_session, attachedSession)) {
        await _restoreWorkspaceEditorState(attachedSession);
      }
    } catch (error) {
      pickedSession?.close(discardChanges: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open folder: $error')),
      );
    }
  }

  Future<void> _refreshProjectFiles() async {
    final session = _session;
    if (session == null) return;

    final requestId = ++_projectFilesRequestId;

    final hasFileOperations = _hasFileOperationsFor(session);

    if (hasFileOperations) {
      if (!mounted) return;
      setState(() => _explorerRefreshToken++);
      return;
    }

    try {
      final files = await session.listFiles();
      if (!mounted || requestId != _projectFilesRequestId) return;
      setState(() {
        _projectFiles = List<WorkspaceFile>.unmodifiable(files);
      });
    } catch (error) {
      if (!mounted || requestId != _projectFilesRequestId) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load project files: $error')),
      );
    }
  }

  Set<String> get _dirtyPaths {
    final session = _session;
    if (session == null) return const {};

    return session.openDocuments.documentsByPath.keys
        .where(session.isDirty)
        .toSet();
  }

  bool get _hasUnsavedChanges =>
      _documentManager.isScratchDirty || _dirtyPaths.isNotEmpty;


  void _startSaveAs() {
    final session = _session;
    if (!mounted ||
        _isSaving ||
        session is! EditorSessionSaveAs ||
        !_hasFileOperationsFor(session)) {
      return;
    }

    setState(() {
      _pendingDestinationAction = 'saveAs';
      _pendingSaveAsName = null;
      _pendingMoveSourcePaths = const [];
      _destinationPath = null;
      _multiSelectionMode = false;
      _multiSelectedExplorerPaths.clear();
      _showExplorerPanel = true;
    });
  }

  Future<void> _createSaveAsDestinationFolder() async {
    final session = _session;
    if (_pendingDestinationAction != 'saveAs' ||
        session is! EditorSessionFileOperations ||
        !_hasFileOperationsFor(session) ||
        _isSaving) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final name = await _showExplorerNameDialog(
      title: l10n.fileActionNewFolder,
      hint: l10n.fileActionNameHint,
      cancelLabel: l10n.cancel,
      confirmLabel: l10n.fileActionCreate,
    );

    if (!mounted ||
        name == null ||
        name.trim().isEmpty ||
        _pendingDestinationAction != 'saveAs' ||
        _isSaving) {
      return;
    }

    try {
      final created = await session.createDirectory(
        _destinationPath ?? '',
        name.trim(),
      );
      if (!mounted) return;
      setState(() => _destinationPath = created.path);
      await _refreshProjectFiles();
    } catch (error) {
      if (!mounted) return;
      _showEditorSnackBar(error.toString());
    }
  }

  void _showEditorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _editorColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF34465A)),
          ),
          content: Text(
            message,
            style: const TextStyle(color: _textColor),
          ),
        ),
      );
  }

  Future<void> _saveCurrentFile() async {
    final session = _session;
    final path = _activePath;
    if (session == null || path == null || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      session.updateDocument(path, _engine.document);
      await session.saveFile(path);
      if (!mounted) return;

      setState(() {});
      _showEditorSnackBar(AppLocalizations.of(context)!.fileSaved);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save file: $error')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }



  Future<void> _selectProjectFile(
    String path, {
    bool restoring = false,
  }) async {
    if (!ProjectFileSupport.isEditable(path)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This file type is not supported.'),
          ),
        );
      }
      return;
    }

    final session = _session;
    if (session == null ||
        path == _activePath ||
        _isSwitchingFile ||
        (_isRestoringWorkspaceState && !restoring)) {
      return;
    }

    setState(() => _isSwitchingFile = true);

    EditorController? pendingEngine;
    FlutterTextEditorAdapter? pendingAdapter;
    SyntaxDiagnosticsController? pendingDiagnostics;
    StreamSubscription<EditorDocument>? pendingDocumentSubscription;
    StreamSubscription<List<EditorDiagnostic>>?
        pendingDiagnosticsSubscription;

    var committed = false;

    try {
      final document = await session.openFile(path);
      if (!mounted) {
        throw StateError('Editor page was closed');
      }

      final newEngine = EditorController(document: document);
      pendingEngine = newEngine;

      final newAdapter = FlutterTextEditorAdapter();
      pendingAdapter = newAdapter;

      await newAdapter.attach(newEngine);
      if (!mounted) {
        throw StateError('Editor page was closed');
      }

      SyntaxDiagnosticsController? newDiagnostics;

      if (path.toLowerCase().endsWith('.dart')) {
        newDiagnostics = SyntaxDiagnosticsController(
          textController: newAdapter.textController,
          path: path,
        );
        pendingDiagnostics = newDiagnostics;

        pendingDiagnosticsSubscription =
            newDiagnostics.diagnostics.listen((items) {
          if (!mounted || !identical(_adapter, newAdapter)) {
            return;
          }

          newAdapter.updateDiagnostics(items);
          setState(() {
            _diagnostics =
                List<EditorDiagnostic>.unmodifiable(items);
          });
        });
      }

      pendingDocumentSubscription =
          newEngine.documentChanges.listen((updatedDocument) {
        if (!mounted || !identical(_engine, newEngine)) {
          return;
        }

        final activePath = _activePath;
        if (activePath != null) {
          session.updateDocument(activePath, updatedDocument);
        }
      });

      final previousPath = _activePath;
    if (previousPath != null) {
      session.updateDocument(previousPath, _engine.document);
    } else {
      _documentManager.updateScratchDocument(_engine.document);
    }

      final oldEngine = _engine;
      final oldAdapter = _adapter;
      final oldDocumentSubscription = _documentSubscription;
      final oldDiagnosticsSubscription = _diagnosticsSubscription;
      final oldDiagnostics = _diagnosticsController;

      _engine = newEngine;
      _adapter = newAdapter;
      _textController = newAdapter.textController;
      _documentSubscription = pendingDocumentSubscription;
      _diagnosticsSubscription = pendingDiagnosticsSubscription;
      _diagnosticsController = newDiagnostics;
      _activePath = path;
      _selectedExplorerPath = path;
      _selectedExplorerIsDirectory = false;
      _diagnostics = const [];

      committed = true;
      unawaited(_saveWorkspaceEditorState());
      pendingEngine = null;
      pendingAdapter = null;
      pendingDocumentSubscription = null;
      pendingDiagnosticsSubscription = null;
      pendingDiagnostics = null;

      if (mounted) {
        setState(() => _isSwitchingFile = false);
      }

      await _cleanupSafely(() async {
        await oldDocumentSubscription?.cancel();
      });
      await _cleanupSafely(() async {
        await oldDiagnosticsSubscription?.cancel();
      });
      await _cleanupSafely(() async {
        await oldDiagnostics?.dispose();
      });
      await _cleanupSafely(() async {
        await oldAdapter.detach();
      });
      await _cleanupSafely(() async {
        await oldEngine.dispose();
      });
    } catch (error) {
      if (!committed) {
        await _cleanupSafely(() async {
          await pendingDocumentSubscription?.cancel();
        });
        await _cleanupSafely(() async {
          await pendingDiagnosticsSubscription?.cancel();
        });
        await _cleanupSafely(() async {
          await pendingDiagnostics?.dispose();
        });
        if (pendingAdapter != null) {
          await _cleanupSafely(() async {
            await pendingAdapter!.detach();
          });
        }
        if (pendingEngine != null) {
          await _cleanupSafely(() async {
            await pendingEngine!.dispose();
          });
        }
      }

      if (mounted) {
        setState(() => _isSwitchingFile = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open file: $error')),
        );
      }
    }
  }

  Future<void> _handleExit() async {
    if (_allowPop || _isHandlingExit || !mounted) return;

    _isHandlingExit = true;
    final session = _session;

    try {
      if (!_hasUnsavedChanges) {
        await _saveWorkspaceEditorState();
        if (!mounted) return;
        if (_ownsSession) {
          session?.close();
          _ownsSession = false;
        }
        setState(() => _allowPop = true);
        Navigator.of(context).pop();
        return;
      }

      final l10n = AppLocalizations.of(context)!;
      final choice = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.unsavedChangesTitle),
          content: Text(l10n.unsavedChangesMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'cancel'),
              child: Text(l10n.continueEditing),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'discard'),
              child: Text(l10n.discardChanges),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, 'save'),
              child: Text(l10n.saveAndExit),
            ),
          ],
        ),
      );

      if (!mounted || choice == null || choice == 'cancel') return;

      if (choice == 'save') {
        if (_documentManager.isScratchDirty) {
          if (_session == null) {
            _exitAfterSaveAs = true;
            await _openFolder();
            if (!mounted) return;
          }

          final workspaceSession = _session;
          if (workspaceSession is EditorSessionSaveAs &&
              _hasFileOperationsFor(workspaceSession)) {
            _exitAfterSaveAs = true;
            _startSaveAs();
          } else {
            _exitAfterSaveAs = false;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.scratchSaveAsRequired)),
            );
          }
          return;
        }

        if (session != null) {
          final activePath = _activePath;
          if (activePath != null) {
            session.updateDocument(activePath, _engine.document);
          }

          for (final path in _dirtyPaths.toList()) {
            await session.saveFile(path);
          }
        }
      } else if (choice == 'discard') {
        _documentManager.discardScratchChanges();
      } else {
        return;
      }

      await _saveWorkspaceEditorState();
      if (!mounted) return;

      if (_ownsSession) {
        session?.close(discardChanges: choice == 'discard');
        _ownsSession = false;
      }

      setState(() => _allowPop = true);
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not finish project exit: $error')),
      );
    } finally {
      _isHandlingExit = false;
    }
  }

  Future<void> _showProjectFiles() async {
    if (_session == null) return;

    if (_showExplorerPanel) {
      setState(() => _showExplorerPanel = false);
      return;
    }

    await _refreshProjectFiles();
    if (!mounted) return;
    setState(() => _showExplorerPanel = true);
  }

  void _toggleExplorerMultiSelectionMode() {
    if (!mounted) return;
    setState(() {
      _multiSelectionMode = !_multiSelectionMode;
      _multiSelectedExplorerPaths.clear();
    });
  }

  void _toggleExplorerMultiSelection(String path) {
    if (!mounted || !_multiSelectionMode) return;
    setState(() {
      if (!_multiSelectedExplorerPaths.add(path)) {
        _multiSelectedExplorerPaths.remove(path);
      }
    });
  }

  void _selectExplorerNode(String path, bool isDirectory) {
    if (!mounted ||
        (_selectedExplorerPath == path &&
            _selectedExplorerIsDirectory == isDirectory)) {
      return;
    }

    setState(() {
      _selectedExplorerPath = path;
      _selectedExplorerIsDirectory = isDirectory;
    });
  }

  Future<void> _showExplorerNodeMenu(
    String path,
    bool isDirectory,
  ) async {
    _selectExplorerNode(path, isDirectory);
    if (!mounted) return;

    final l10n = AppLocalizations.of(context)!;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          path,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.note_add_outlined),
              title: Text(l10n.fileActionNewFile),
              onTap: () => Navigator.pop(dialogContext, 'newFile'),
            ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: Text(l10n.fileActionNewFolder),
              onTap: () => Navigator.pop(dialogContext, 'newFolder'),
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: Text(l10n.fileActionRename),
              onTap: () => Navigator.pop(dialogContext, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: Text(l10n.fileActionCopy),
              onTap: () => Navigator.pop(dialogContext, 'copy'),
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_move_outlined),
              title: Text(l10n.fileActionMove),
              onTap: () => Navigator.pop(dialogContext, 'move'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: Text(l10n.fileActionDelete),
              onTap: () => Navigator.pop(dialogContext, 'delete'),
            ),
          ],
        ),
      ),
    );

    if (!mounted || action == null) return;
    _handleExplorerAction(action);
  }

  bool _hasFileOperationsFor(EditorSession? session) {
    if (session is! EditorSessionFileOperations) return false;
    if (session is EditorSessionFileOperationsAvailability) {
      return session.hasFileOperations;
    }
    return true;
  }

  EditorSessionFileOperations? _fileOperationsFor(
    EditorSession? session,
  ) {
    return _hasFileOperationsFor(session)
        ? session as EditorSessionFileOperations
        : null;
  }

  Future<void> _createExplorerItem({required bool isDirectory}) async {
    final session = _session;
    final selectedPath = _selectedExplorerPath;
    final selectedIsDirectory = _selectedExplorerIsDirectory;

    final fileOperations = _fileOperationsFor(session);
    if (fileOperations == null ||
        (selectedPath != null && selectedIsDirectory == null)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final name = await _showExplorerNameDialog(
      title: isDirectory ? l10n.fileActionNewFolder : l10n.fileActionNewFile,
      hint: l10n.fileActionNameHint,
      cancelLabel: l10n.cancel,
      confirmLabel: l10n.fileActionCreate,
    );

    if (!mounted || name == null || name.isEmpty) return;

    final parentPath = selectedPath == null
        ? ''
        : selectedIsDirectory == true
            ? selectedPath
            : selectedPath.contains('/')
                ? selectedPath.substring(0, selectedPath.lastIndexOf('/'))
                : '';

    try {
      final created = isDirectory
          ? await fileOperations.createDirectory(parentPath, name)
          : await fileOperations.createFile(parentPath, name);

      if (!mounted) return;

      setState(() {
        _selectedExplorerPath = created.path;
        _selectedExplorerIsDirectory = isDirectory;
      });

      await _refreshProjectFiles();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Future<void> _renameExplorerItem() async {
    final session = _session;
    final selectedPath = _selectedExplorerPath;
    final selectedIsDirectory = _selectedExplorerIsDirectory;
    final isBatch = _multiSelectionMode;
    final sourcePaths = isBatch
        ? _multiSelectedExplorerPaths.toList(growable: false)
        : selectedPath == null
            ? const <String>[]
            : [selectedPath];

    if (sourcePaths.isEmpty) return;

    final fileOperations = _fileOperationsFor(session);
    if (fileOperations == null) return;
    if (isBatch && session is! EditorSessionBatchFileOperations) return;
    if (!isBatch && selectedIsDirectory == null) return;

    final l10n = AppLocalizations.of(context)!;
    final newName = await _showExplorerNameDialog(
      title: isBatch ? l10n.explorerBatchRenameTitle : l10n.fileActionRename,
      hint: isBatch ? l10n.explorerBatchRenameHint : l10n.fileActionNameHint,
      cancelLabel: l10n.cancel,
      confirmLabel: l10n.fileActionRename,
      initialValue: isBatch ? '' : selectedPath!.split('/').last,
    );

    if (!mounted || newName == null || newName.trim().isEmpty) return;

    try {
      if (isBatch) {
        final result = await (session as EditorSessionBatchFileOperations)
            .renameMany(sourcePaths, newName.trim());
        if (!mounted) return;

        setState(() {
          _multiSelectionMode = false;
          _multiSelectedExplorerPaths.clear();

          if (result.completedEntries.isNotEmpty) {
            final lastRenamed = result.completedEntries.last;
            _selectedExplorerPath = lastRenamed.path;
            _selectedExplorerIsDirectory = lastRenamed.isDirectory;
          } else {
            _selectedExplorerPath = null;
            _selectedExplorerIsDirectory = null;
          }
        });

        await _refreshProjectFiles();
        if (!mounted || result.errors.isEmpty) return;

        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(result.errors.values.first.toString())),
          );
        return;
      }

      final renamed = await fileOperations.rename(selectedPath!, newName);
      if (!mounted) return;

      setState(() {
        _selectedExplorerPath = renamed.path;
        _selectedExplorerIsDirectory = selectedIsDirectory;
      });
      await _refreshProjectFiles();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
    }
  }

Future<void> _deleteExplorerItem() async {
  final session = _session;
  final isBatch = _multiSelectionMode;
  final sourcePaths = isBatch
      ? _multiSelectedExplorerPaths.toList(growable: false)
      : _selectedExplorerPath == null
          ? const <String>[]
          : [_selectedExplorerPath!];

  if (sourcePaths.isEmpty) return;

  final fileOperations = _fileOperationsFor(session);
  if (!isBatch && fileOperations == null) return;
  if (isBatch && session is! EditorSessionBatchFileOperations) return;

  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.explorerDeleteConfirmTitle),
      content: Text(l10n.explorerDeleteConfirmMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(l10n.fileActionDelete),
        ),
      ],
    ),
  );

  if (!mounted || confirmed != true) return;

  try {
    if (isBatch) {
      final result = await (session as EditorSessionBatchFileOperations)
          .deleteMany(sourcePaths);
      if (!mounted) return;

      final controller = widget.workspaceController;
      if (controller != null) {
        for (final entry in result.completedEntries) {
          if (!entry.isDirectory) continue;
          final deletedUri = result.deletedUris[entry.path];
          if (deletedUri == null) continue;

          final isRememberedProject = controller.recentProjects.any(
            (record) => record.uri == deletedUri,
          );
          if (isRememberedProject) {
            try {
              await controller.removeRecentProject(deletedUri);
            } catch (_) {
              // Deletion succeeded; Recent cleanup is a separate step.
            }
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _multiSelectionMode = false;
        _multiSelectedExplorerPaths.clear();
        _selectedExplorerPath = null;
        _selectedExplorerIsDirectory = null;
      });
      await _refreshProjectFiles();

      if (!mounted || result.errors.isEmpty) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(result.errors.values.first.toString())),
        );
      return;
    }

    final selectedPath = sourcePaths.single;
    final selectedIsDirectory = _selectedExplorerIsDirectory;
    if (selectedIsDirectory == null) return;

    String? deletedUri;
    if (selectedIsDirectory &&
        session is EditorSessionFileDeletionWithUri) {
      deletedUri = await session.deleteAndGetUri(selectedPath);
    } else {
      await fileOperations!.delete(selectedPath);
    }

    if (!mounted) return;
    if (deletedUri != null) {
      final controller = widget.workspaceController;
      final isRememberedProject = controller?.recentProjects.any(
            (record) => record.uri == deletedUri,
          ) ??
          false;
      if (isRememberedProject) {
        try {
          await controller!.removeRecentProject(deletedUri);
        } catch (_) {
          // Folder deletion succeeded; Recent cleanup is a separate step.
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _selectedExplorerPath = null;
      _selectedExplorerIsDirectory = null;
    });
    await _refreshProjectFiles();
  } catch (error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
  }
}

void _handleExplorerAction(String action) {
    const supportedActions = {
      'newFile',
      'newFolder',
      'rename',
      'copy',
      'move',
      'delete',
    };

    if (!supportedActions.contains(action)) return;

    if (action == 'newFile' || action == 'newFolder') {
      _createExplorerItem(isDirectory: action == 'newFolder');
      return;
    }

    if (action == 'rename') {
      _renameExplorerItem();
      return;
    }

    if (action == 'copy') {
      final sourcePaths = _multiSelectionMode
          ? _multiSelectedExplorerPaths.toList(growable: false)
          : _selectedExplorerPath == null
              ? const <String>[]
              : [_selectedExplorerPath!];

      if (sourcePaths.isEmpty) return;

      setState(() {
        _pendingDestinationAction = action;
        _pendingMoveSourcePaths = sourcePaths;
        _destinationPath = null;
      });
      return;
    }

    if (action == 'move') {
      final sourcePaths = _multiSelectionMode
          ? _multiSelectedExplorerPaths.toList(growable: false)
          : _selectedExplorerPath == null
              ? const <String>[]
              : [_selectedExplorerPath!];

      if (sourcePaths.isEmpty) return;

      setState(() {
        _pendingDestinationAction = action;
        _pendingMoveSourcePaths = sourcePaths;
        _destinationPath = null;
      });
      return;
    }

    if (action == 'delete') {
      _deleteExplorerItem();
      return;
    }
  }

  void _selectExplorerDestination(String path) {
    final action = _pendingDestinationAction;
    final sourcePath = _selectedExplorerPath;
    final sourcePaths = _pendingMoveSourcePaths.isNotEmpty
        ? _pendingMoveSourcePaths
        : sourcePath == null
            ? const <String>[]
            : [sourcePath];
    if (!mounted || action == null) return;
    if (action != 'saveAs' && sourcePaths.isEmpty) return;
    final isInsideSource = action != 'saveAs' && sourcePaths.any(
      (source) =>
          source.isNotEmpty &&
          (path == source || path.startsWith('$source/')),
    );

    if (isInsideSource) {
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(l10n.explorerInvalidDestination)),
        );
      return;
    }

    setState(() => _destinationPath = path);
  }

  void _cancelExplorerDestination() {
    if (!mounted) return;
    setState(() {
      _pendingDestinationAction = null;
      _pendingSaveAsName = null;
      _exitAfterSaveAs = false;
      _pendingMoveSourcePaths = const [];
      _destinationPath = null;
      _multiSelectionMode = false;
      _multiSelectedExplorerPaths.clear();
    });
  }

  Future<void> _confirmExplorerDestination() async {
    final action = _pendingDestinationAction;
    final sourcePath = _selectedExplorerPath;
    final sourceIsDirectory = _selectedExplorerIsDirectory;
    final sourcePaths = _pendingMoveSourcePaths;
    final isMultiMove = action == 'move' && _multiSelectionMode;
    final isMultiCopy = action == 'copy' && _multiSelectionMode;
    final destinationPath = _destinationPath;
    final session = _session;

    if (action == null || destinationPath == null) return;

    if (action == 'saveAs') {
      final workspaceSession = session;
      if (workspaceSession is! EditorSessionSaveAs ||
          !_hasFileOperationsFor(workspaceSession) ||
          _isSaving) {
        return;
      }

      final l10n = AppLocalizations.of(context)!;
      final name = await _showExplorerNameDialog(
        title: l10n.scratchSaveAsTitle,
        hint: l10n.fileActionNameHint,
        cancelLabel: l10n.cancel,
        confirmLabel: l10n.fileActionCreate,
      );

      if (!mounted) return;
      if (name == null || name.trim().isEmpty) {
        _cancelExplorerDestination();
        return;
      }

      _pendingSaveAsName = name.trim();
      final savedSnapshot = _engine.document;

      var shouldExitAfterSave = false;
      setState(() => _isSaving = true);
      try {
        final created = await workspaceSession.createFileFromDocument(
          destinationPath,
          _pendingSaveAsName!,
          savedSnapshot,
        );
        if (!mounted) return;

        final latestDocument = _engine.document;
        if (latestDocument.revision != savedSnapshot.revision ||
            latestDocument.text != savedSnapshot.text) {
          workspaceSession.updateDocument(created.path, latestDocument);
        }

        // Edits made during the write now belong to the workspace file.
        _documentManager.markScratchSaved(latestDocument);

        shouldExitAfterSave = _exitAfterSaveAs;
        setState(() {
          _pendingDestinationAction = null;
          _pendingSaveAsName = null;
          _pendingMoveSourcePaths = const [];
          _destinationPath = null;
          _activePath = created.path;
          _selectedExplorerPath = created.path;
          _selectedExplorerIsDirectory = false;
        });

        await _refreshProjectFiles();
      } catch (error) {
        _exitAfterSaveAs = false;
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(error.toString())),
          );
      } finally {
        if (mounted) setState(() => _isSaving = false);
      }

      if (mounted && shouldExitAfterSave) {
        _exitAfterSaveAs = false;
        unawaited(_handleExit());
      }
      return;
    }

    if (action != 'copy' && action != 'move') {
      _cancelExplorerDestination();
      _showFileActionComingSoon();
      return;
    }

    final fileOperations = _fileOperationsFor(session);
    if (fileOperations == null) return;

    if (isMultiCopy) {
      if (sourcePaths.isEmpty ||
          session is! EditorSessionBatchFileOperations) {
        return;
      }

      try {
        final batchOperations = session as EditorSessionBatchFileOperations;
        final result = await batchOperations.copyMany(
          sourcePaths,
          destinationPath,
        );
        if (!mounted) return;

        setState(() {
          _pendingDestinationAction = null;
          _pendingMoveSourcePaths = const [];
          _destinationPath = null;
          _multiSelectionMode = false;
          _multiSelectedExplorerPaths.clear();

          if (result.completedEntries.isNotEmpty) {
            final lastCopied = result.completedEntries.last;
            _selectedExplorerPath = lastCopied.path;
            _selectedExplorerIsDirectory = lastCopied.isDirectory;
          } else {
            _selectedExplorerPath = null;
            _selectedExplorerIsDirectory = null;
          }
        });

        await _refreshProjectFiles();
        if (!mounted || result.errors.isEmpty) return;

        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(result.errors.values.first.toString())),
          );
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(error.toString())),
          );
      }
      return;
    }

    if (isMultiMove) {
      if (sourcePaths.isEmpty) return;

      try {
        final result = await fileOperations.moveMany(sourcePaths, destinationPath);
        if (!mounted) return;

        setState(() {
          _pendingDestinationAction = null;
          _pendingMoveSourcePaths = const [];
          _destinationPath = null;
          _multiSelectionMode = false;
          _multiSelectedExplorerPaths.clear();

          if (result.movedEntries.isNotEmpty) {
            final lastMoved = result.movedEntries.last;
            _selectedExplorerPath = lastMoved.path;
            _selectedExplorerIsDirectory = lastMoved.isDirectory;
          } else {
            _selectedExplorerPath = null;
            _selectedExplorerIsDirectory = null;
          }
        });

        await _refreshProjectFiles();
        final moveError = result.errors.isNotEmpty
            ? result.errors.values.first
            : result.error;
        if (!mounted || moveError == null) return;

        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(moveError.toString())),
          );
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(error.toString())),
          );
      }
      return;
    }

    if (sourcePath == null || sourceIsDirectory == null) return;

    try {
      final result = action == 'copy'
          ? await fileOperations.copy(sourcePath, destinationPath)
          : await fileOperations.move(sourcePath, destinationPath);
      if (!mounted) return;

      setState(() {
        _pendingDestinationAction = null;
        _pendingMoveSourcePaths = const [];
        _destinationPath = null;
        _selectedExplorerPath = result.path;
        _selectedExplorerIsDirectory = sourceIsDirectory;
      });

      await _refreshProjectFiles();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
    }
  }

  Future<String?> _showExplorerNameDialog({
    required String title,
    required String hint,
    required String cancelLabel,
    required String confirmLabel,
    String initialValue = '',
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _ExplorerNameDialog(
        title: title,
        hint: hint,
        cancelLabel: cancelLabel,
        confirmLabel: confirmLabel,
        initialValue: initialValue,
      ),
    );
  }

  Widget _buildExplorerPanel() {
    final l10n = AppLocalizations.of(context)!;
    final session = _session;
    final EditorSessionFileOperations? fileOperations =
        _fileOperationsFor(session);
    final isSelectingDestination = _pendingDestinationAction != null;
    final canCreateExplorerItem = fileOperations != null &&
        !_multiSelectionMode &&
        !isSelectingDestination;
    final canCreateSaveAsFolder = fileOperations != null &&
        _pendingDestinationAction == 'saveAs' &&
        !_isSaving;
    final canRunMoveAction = fileOperations != null &&
        !isSelectingDestination &&
        (_multiSelectionMode
            ? _multiSelectedExplorerPaths.isNotEmpty
            : _selectedExplorerPath != null);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 8),
          child: Row(
            children: [
              const Icon(Icons.folder_open_rounded, color: _accentColor, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.projectFilesTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _textColor,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    fontSize: 12,
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.fileActionRefresh,
                visualDensity: VisualDensity.compact,
                onPressed: _refreshProjectFiles,
                icon: const Icon(Icons.refresh_rounded, size: 19),
            ),
            IconButton(
              tooltip: _multiSelectionMode
                  ? l10n.explorerExitMultiSelection
                  : l10n.explorerEnterMultiSelection,
              visualDensity: VisualDensity.compact,
              onPressed: fileOperations == null || isSelectingDestination
                  ? null
                  : _toggleExplorerMultiSelectionMode,
              icon: Icon(
                _multiSelectionMode
                    ? Icons.close_rounded
                    : Icons.checklist_rounded,
                size: 19,
                color: _multiSelectionMode ? _accentColor : null,
              ),
            ),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0xFF34465A)),
        SizedBox(
          height: 44,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: l10n.fileActionNewFile,
                  onPressed: canCreateExplorerItem
                    ? () => _handleExplorerAction('newFile')
                    : null,
                  icon: const Icon(Icons.note_add_outlined, color: _accentColor),
                ),
                IconButton(
                  tooltip: l10n.fileActionNewFolder,
                  onPressed: canCreateSaveAsFolder
                      ? _createSaveAsDestinationFolder
                      : canCreateExplorerItem
                          ? () => _handleExplorerAction('newFolder')
                          : null,
                  icon: const Icon(Icons.create_new_folder_outlined, color: _accentColor),
                ),
                IconButton(
                  tooltip: l10n.fileActionRename,
                  onPressed: canRunMoveAction
                    ? () => _handleExplorerAction('rename')
                    : null,
                  icon: const Icon(Icons.drive_file_rename_outline),
                ),
                IconButton(
                  tooltip: l10n.fileActionCopy,
                  onPressed: canRunMoveAction
                    ? () => _handleExplorerAction('copy')
                    : null,
                  icon: const Icon(Icons.copy_outlined),
                ),
                IconButton(
                  tooltip: l10n.fileActionMove,
                  onPressed: canRunMoveAction
                    ? () => _handleExplorerAction('move')
                    : null,
                  icon: const Icon(Icons.drive_file_move_outlined),
                ),
                IconButton(
                  tooltip: l10n.fileActionDelete,
                  onPressed: canRunMoveAction
                    ? () => _handleExplorerAction('delete')
                    : null,
                  icon: const Icon(Icons.delete_outline_rounded, color: _accentColor),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: Color(0xFF34465A)),
        if (isSelectingDestination)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.explorerSelectDestination,
                  style: const TextStyle(
                    color: _textColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    TextButton(
                      onPressed: _cancelExplorerDestination,
                      child: Text(l10n.cancel),
                    ),
                    FilledButton(
                      onPressed: _destinationPath == null
                          ? null
                          : _confirmExplorerDestination,
                      child: Text(l10n.explorerUseDestination),
                    ),
                  ],
                ),
              ],
            ),
          ),
        Expanded(
          child: ProjectFileBrowser(
            files: _projectFiles,
            rootName: _session is EditorSessionDisplayName
                ? (_session as EditorSessionDisplayName).workspaceDisplayName
                : '',
            expandedFolders: _expandedExplorerFolders,
            rootExpanded: _explorerRootExpanded,
            onExpandedFoldersChanged: (paths) {
              setState(() {
                _expandedExplorerFolders
                  ..clear()
                  ..addAll(paths);
              });
              unawaited(_saveWorkspaceEditorState());
            },
            onRootExpandedChanged: (expanded) {
              setState(() => _explorerRootExpanded = expanded);
              unawaited(_saveWorkspaceEditorState());
            },
            activePath: _activePath,
            dirtyPaths: _dirtyPaths,
            onFileSelected: (path) => _selectProjectFile(path),
            selectedPath: _selectedExplorerPath,
            multiSelectionMode: _multiSelectionMode && !isSelectingDestination,
            multiSelectedPaths: _multiSelectedExplorerPaths,
            onMultiSelectionToggle: _toggleExplorerMultiSelection,
            onNodeSelected: _selectExplorerNode,
            onNodeLongPress: _showExplorerNodeMenu,
            destinationSelection: isSelectingDestination,
            destinationPath: _destinationPath,
            onDestinationSelected: _selectExplorerDestination,
            loadDirectory: fileOperations == null
                ? null
                : (path) => fileOperations.listDirectory(path),
            refreshToken: _explorerRefreshToken,
          ),
        ),
      ],
    );
  }

  Widget _buildEditorWithProblemsPanel() {
    final l10n = AppLocalizations.of(context)!;
    final editor = CodeEditorSurface(
      controller: _textController,
      focusNode: _editorFocusNode,
    );

    if (!_showProblemsPanel) return editor;

    return ProblemsPanelDock(
      position: _problemsPanelPosition,
      height: _problemsPanelHeight,
      width: _problemsPanelWidth,
      panelLabel: l10n.problemsPanelTitle,
      moveLabel: l10n.problemsDockMoveLabel,
      moveTooltip: l10n.problemsDockMoveTooltip,
      onPositionChanged: (position) {
        setState(() => _problemsPanelPosition = position);
      },
      onHeightChanged: (height) {
        setState(() => _problemsPanelHeight = height);
      },
      onWidthChanged: (width) {
        setState(() => _problemsPanelWidth = width);
      },
      editor: editor,
      panel: ProblemsPanel(
        diagnostics: _diagnostics,
        source: _textController.text,
        onDiagnosticSelected: _selectDiagnostic,
      ),
    );
  }

  void _showFileActionComingSoon() {
    if (!mounted) return;

    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.featureComingSoon),
        ),
      );
  }

  void _toggleSearchPanel() {
    setState(() {
      _showSearchPanel = !_showSearchPanel;
    });
  }

  void _toggleProblemsPanel() {
    setState(() {
      _showProblemsPanel = !_showProblemsPanel;
    });
  }

  void _selectDiagnostic(EditorDiagnostic diagnostic) {
    final text = _textController.text;
    final start = diagnostic.startOffset.clamp(0, text.length).toInt();
    final end = diagnostic.endOffset.clamp(start, text.length).toInt();

    _textController.selection = TextSelection(
      baseOffset: start,
      extentOffset: end,
    );
    _editorFocusNode.requestFocus();
  }

  void _findNext() {
    final query = _searchController.text;
    if (query.isEmpty) return;

    if (_engine.findNext(query)) {
      _editorFocusNode.requestFocus();
    }
  }

  void _findPrevious() {
    final query = _searchController.text;
    if (query.isEmpty) return;

    if (_engine.findPrevious(query)) {
      _editorFocusNode.requestFocus();
    }
  }

  void _replaceCurrent() {
    final query = _searchController.text;
    if (query.isEmpty) return;

    _engine.replaceCurrent(
      query,
      _replaceController.text,
    );
  }

  void _replaceAll() {
    final query = _searchController.text;
    if (query.isEmpty) return;

    _engine.replaceAll(
      query,
      _replaceController.text,
    );
  }

  void _toggleComment() {
    final extension = _activePath?.split('.').last.toLowerCase();
    final prefix = extension == 'py' ? '#' : '//';

    if (extension == 'html' || extension == 'htm' || extension == 'css') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Line comments are not configured for this file type.'),
        ),
      );
      return;
    }

    _engine.toggleLineComment(prefix: prefix);
  }

  void _insertKeyboardText(String value) {
    final text = _textController.text;
    final selection = _textController.selection;

    final start = selection.isValid
        ? selection.start.clamp(0, text.length).toInt()
        : text.length;
    final end = selection.isValid
        ? selection.end.clamp(start, text.length).toInt()
        : text.length;

    _engine.selectRange(start, end);
    _engine.insertText(value);

    if (value == '()' || value == '{}' || value == '[]') {
      _engine.selectRange(start + 1, start + 1);
    }

    _editorFocusNode.requestFocus();
  }

  IconData _activeFileIcon() {
    final extension = _activePath?.split('.').last.toLowerCase();

    return switch (extension) {
      'dart' => Icons.flutter_dash_rounded,
      'py' => Icons.code_rounded,
      'cs' => Icons.tag_rounded,
      'swift' => Icons.bolt_rounded,
      'html' || 'htm' => Icons.html_rounded,
      'css' => Icons.css_rounded,
      'js' => Icons.javascript_rounded,
      'json' => Icons.data_object_rounded,
      'yaml' || 'yml' => Icons.settings_suggest_outlined,
      'xml' => Icons.code_rounded,
      'sql' => Icons.storage_rounded,
      'sh' => Icons.terminal_rounded,
      'md' => Icons.article_outlined,
      'txt' => Icons.description_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
  }

  Widget _buildSearchPanel() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 10,
      ),
      color: _backgroundColor,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _findNext(),
                  style: const TextStyle(
                    color: _textColor,
                    fontSize: 14,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Find',
                    hintStyle: TextStyle(color: Colors.white54),
                    filled: true,
                    fillColor: _editorColor,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Previous match',
                onPressed: _findPrevious,
                icon: const Icon(
                  Icons.keyboard_arrow_up_rounded,
                  color: Colors.white,
                ),
              ),
              IconButton(
                tooltip: 'Next match',
                onPressed: _findNext,
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: Colors.white,
                ),
              ),
              IconButton(
                tooltip: 'Close search',
                onPressed: _toggleSearchPanel,
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _replaceController,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _replaceCurrent(),
                  style: const TextStyle(
                    color: _textColor,
                    fontSize: 14,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Replace with',
                    hintStyle: TextStyle(color: Colors.white54),
                    filled: true,
                    fillColor: _editorColor,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Replace current',
                onPressed: _replaceCurrent,
                icon: const Icon(
                  Icons.find_replace_rounded,
                  color: _accentColor,
                ),
              ),
              IconButton(
                tooltip: 'Replace all',
                onPressed: _replaceAll,
                icon: const Icon(
                  Icons.done_all_rounded,
                  color: _accentColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeFileName = _activePath?.split('/').last;

    return PopScope<void>(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_handleExit());
      },
      child: Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        backgroundColor: _backgroundColor,
        foregroundColor: Colors.white,
        elevation: 0,
        title: activeFileName == null
            ? null
            : Row(
                children: [
                  Icon(
                    _activeFileIcon(),
                    size: 21,
                    color: _accentColor,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      activeFileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
        actions: [
          if (widget.workspaceController != null)
            IconButton(
              tooltip: AppLocalizations.of(context)!.openWorkspace,
              visualDensity: VisualDensity.compact,
              onPressed: _isSwitchingFile || _isSaving ? null : _openFolder,
              icon: const Icon(Icons.folder_open_rounded),
            ),
          if (_session != null)
            IconButton(
              tooltip: AppLocalizations.of(context)!.projectFilesTitle,
              visualDensity: VisualDensity.compact,
              onPressed: _isSwitchingFile ? null : _showProjectFiles,
              icon: const Icon(Icons.account_tree_outlined),
            ),
          if (_session != null)
            IconButton(
              tooltip: AppLocalizations.of(context)!.saveFileTooltip,
              visualDensity: VisualDensity.compact,
              onPressed: _isSaving || _activePath == null
                  ? null
                  : _saveCurrentFile,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_rounded),
            ),
          IconButton(
            tooltip: AppLocalizations.of(context)!.findReplaceTooltip,
            visualDensity: VisualDensity.compact,
            onPressed: _toggleSearchPanel,
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: AppLocalizations.of(context)!.problemsTooltip,
            visualDensity: VisualDensity.compact,
            onPressed: _toggleProblemsPanel,
            icon: Badge(
              isLabelVisible: _diagnostics.isNotEmpty,
              label: Text('${_diagnostics.length}'),
              child: Icon(
                _showProblemsPanel
                    ? Icons.warning_amber_rounded
                    : Icons.warning_amber_outlined,
              ),
            ),
          ),
          StreamBuilder<EditorHistoryState>(
            stream: _engine.historyChanges,
            initialData: _engine.historyState,
            builder: (context, snapshot) {
              final history = snapshot.data ?? _engine.historyState;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: AppLocalizations.of(context)!.undoTooltip,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 40, height: 48),
                    onPressed: history.canUndo ? _engine.undo : null,
                    icon: const Icon(Icons.undo_rounded),
                  ),
                  IconButton(
                    tooltip: AppLocalizations.of(context)!.redoTooltip,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 40, height: 48),
                    onPressed: history.canRedo ? _engine.redo : null,
                    icon: const Icon(Icons.redo_rounded),
                  ),
                ],
              );
            },
          ),
          PopupMenuButton<String>(
            tooltip: AppLocalizations.of(context)!.moreActionsTooltip,
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (value) {
              if (value == 'saveAs') {
                _startSaveAs();
              } else if (value == 'comment') {
                _toggleComment();
              }
            },
            itemBuilder: (context) => [
              if (_session is EditorSessionSaveAs &&
                  _hasFileOperationsFor(_session))
                PopupMenuItem<String>(
                  value: 'saveAs',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.save_as_outlined, size: 20),
                      const SizedBox(width: 12),
                      Text(AppLocalizations.of(context)!.scratchSaveAsTooltip),
                    ],
                  ),
                ),
              PopupMenuItem<String>(
                value: 'comment',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.comment_outlined, size: 20),
                    const SizedBox(width: 12),
                    Text(AppLocalizations.of(context)!.commentUncommentTooltip),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: ColoredBox(
          color: _editorColor,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: [
                if (_showSearchPanel) _buildSearchPanel(),
                Expanded(
                  child: _showExplorerPanel
                      ? EditorPanelDock(
                          position: _explorerPanelPosition,
                          height: _explorerPanelHeight,
                          width: _explorerPanelWidth,
                          keyPrefix: 'explorer-panel',
                          panelLabel: AppLocalizations.of(context)!.explorerPanelTitle,
                          moveLabel: AppLocalizations.of(context)!.explorerDockMoveLabel,
                          moveTooltip: AppLocalizations.of(context)!.explorerDockMoveTooltip,
                          onPositionChanged: (position) {
                            setState(() => _explorerPanelPosition = position);
                          },
                          onHeightChanged: (height) {
                            setState(() => _explorerPanelHeight = height);
                          },
                          onWidthChanged: (width) {
                            setState(() => _explorerPanelWidth = width);
                          },
                          editor: _buildEditorWithProblemsPanel(),
                          panel: Directionality(
                            // Keep Explorer structure and icon positions physical
                            // LTR in every locale; filename text is directed
                            // independently inside ProjectFileBrowser.
                            textDirection: TextDirection.ltr,
                            child: _buildExplorerPanel(),
                          ),
                        )
                      : _buildEditorWithProblemsPanel(),
                ),
                ProgrammingKeyboard(onInsert: _insertKeyboardText),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _ExplorerNameDialog extends StatefulWidget {
  const _ExplorerNameDialog({
    required this.title,
    required this.hint,
    required this.cancelLabel,
    required this.confirmLabel,
    this.initialValue = '',
  });

  final String title;
  final String hint;
  final String cancelLabel;
  final String confirmLabel;
  final String initialValue;

  @override
  State<_ExplorerNameDialog> createState() => _ExplorerNameDialogState();
}

class _ExplorerNameDialogState extends State<_ExplorerNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        textDirection: Localizations.localeOf(context).languageCode == 'fa'
            ? TextDirection.rtl
            : TextDirection.ltr,
        autofocus: true,
        decoration: InputDecoration(hintText: widget.hint),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
