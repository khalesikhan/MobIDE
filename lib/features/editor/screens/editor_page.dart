import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobide_editor_flutter/mobide_editor_flutter.dart';

import '../../../l10n/generated/app_localizations.dart';

import '../application/editor_session.dart';
import '../application/editor_document_manager.dart';
import '../utils/project_file_support.dart';
import '../widgets/project_file_browser.dart';
import '../widgets/code_editor_surface.dart';
import '../widgets/programming_keyboard.dart';

class EditorPage extends StatefulWidget {
  const EditorPage({
    super.key,
    this.session,
    this.initialPath,
    this.initialDocument,
  }) : assert(
          (initialPath == null) == (initialDocument == null),
          'An initial path and document must be provided together.',
        );

  final EditorSession? session;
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
  bool _isSwitchingFile = false;
  bool _isSaving = false;
  bool _allowPop = false;
  bool _isHandlingExit = false;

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

    _documentManager = EditorDocumentManager(
      initialScratchDocument: widget.initialPath == null
          ? (widget.initialDocument ?? welcomeDocument)
          : welcomeDocument,
    );

    _engine = EditorController(
      document: widget.initialDocument ?? _documentManager.scratchDocument,
    );

    _activePath = widget.initialPath;
    final session = widget.session;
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

      final session = widget.session;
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
  }

  Future<void> _handleSessionPathChanges(
    Map<String, String> mappings,
  ) async {
    final activePath = _activePath;
    final session = widget.session;
    if (!mounted || activePath == null || session == null) return;

    final newPath = mappings[activePath];
    if (newPath == null || newPath == activePath) return;

    _activePath = newPath;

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

    if (newPath.toLowerCase().endsWith('.dart')) {
      final diagnosticsController = SyntaxDiagnosticsController(
        textController: _textController,
        path: newPath,
      );
      _diagnosticsController = diagnosticsController;

      _diagnosticsSubscription = diagnosticsController.diagnostics.listen(
        (diagnostics) {
          if (!mounted ||
              !identical(_diagnosticsController, diagnosticsController)) {
            return;
          }

          _adapter.updateDiagnostics(diagnostics);
          setState(() {
            _diagnostics =
                List<EditorDiagnostic>.unmodifiable(diagnostics);
          });
        },
      );
    }

    if (mounted) {
      setState(() {});
      await _refreshProjectFiles();
    }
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

    unawaited(_releaseEditor());

    super.dispose();
  }


  Future<void> _refreshProjectFiles() async {
    final session = widget.session;
    if (session == null) return;

    final requestId = ++_projectFilesRequestId;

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
    final session = widget.session;
    if (session == null) return const {};

    return session.openDocuments.documentsByPath.keys
        .where(session.isDirty)
        .toSet();
  }

  bool get _hasUnsavedChanges =>
      _documentManager.isScratchDirty || _dirtyPaths.isNotEmpty;


  Future<void> _saveCurrentFile() async {
    final session = widget.session;
    final path = _activePath;
    if (session == null || path == null || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      session.updateDocument(path, _engine.document);
      await session.saveFile(path);
      if (!mounted) return;

      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('File saved')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save file: $error')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }



  Future<void> _selectProjectFile(String path) async {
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

    final session = widget.session;
    if (session == null ||
        path == _activePath ||
        _isSwitchingFile) {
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
        session.updateDocument(path, updatedDocument);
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
      _diagnostics = const [];

      committed = true;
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
    final session = widget.session;

    try {
      if (!_hasUnsavedChanges) {
        session?.close();
        if (!mounted) return;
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
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.scratchSaveAsRequired)),
          );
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

      session?.close(discardChanges: choice == 'discard');

      if (!mounted) return;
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
    if (widget.session == null) return;

    if (_showExplorerPanel) {
      setState(() => _showExplorerPanel = false);
      return;
    }

    await _refreshProjectFiles();
    if (!mounted) return;
    setState(() => _showExplorerPanel = true);
  }

  Widget _buildExplorerPanel() {
    final l10n = AppLocalizations.of(context)!;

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
                  onPressed: _showFileActionComingSoon,
                  icon: const Icon(Icons.note_add_outlined, color: _accentColor),
                ),
                IconButton(
                  tooltip: l10n.fileActionNewFolder,
                  onPressed: _showFileActionComingSoon,
                  icon: const Icon(Icons.create_new_folder_outlined, color: _accentColor),
                ),
                IconButton(
                  tooltip: l10n.fileActionRename,
                  onPressed: _showFileActionComingSoon,
                  icon: const Icon(Icons.drive_file_rename_outline),
                ),
                IconButton(
                  tooltip: l10n.fileActionCopy,
                  onPressed: _showFileActionComingSoon,
                  icon: const Icon(Icons.copy_outlined),
                ),
                IconButton(
                  tooltip: l10n.fileActionMove,
                  onPressed: _showFileActionComingSoon,
                  icon: const Icon(Icons.drive_file_move_outlined),
                ),
                IconButton(
                  tooltip: l10n.fileActionDelete,
                  onPressed: _showFileActionComingSoon,
                  icon: const Icon(Icons.delete_outline_rounded, color: _accentColor),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: Color(0xFF34465A)),
        Expanded(
          child: ProjectFileBrowser(
            files: _projectFiles,
            activePath: _activePath,
            dirtyPaths: _dirtyPaths,
            onFileSelected: (path) => _selectProjectFile(path),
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
          if (widget.session != null)
            IconButton(
              tooltip: 'Project files',
              onPressed: _isSwitchingFile ? null : _showProjectFiles,
              icon: const Icon(Icons.folder_open_rounded),
            ),
          if (widget.session != null)
            IconButton(
              tooltip: 'Save file',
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
            tooltip: 'Find and Replace',
            onPressed: _toggleSearchPanel,
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: 'Problems',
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
          IconButton(
            tooltip: 'Comment / Uncomment',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 40, height: 48),
            onPressed: _toggleComment,
            icon: const Icon(Icons.comment_outlined),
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
                    tooltip: 'Undo',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 40, height: 48),
                    onPressed: history.canUndo ? _engine.undo : null,
                    icon: const Icon(Icons.undo_rounded),
                  ),
                  IconButton(
                    tooltip: 'Redo',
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
                            textDirection: Localizations.localeOf(context).languageCode == 'fa'
                                ? TextDirection.rtl
                                : TextDirection.ltr,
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
