import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_strings.dart';
import '../models/vault_models.dart';
import '../services/database_service.dart';
import '../services/file_vault_service.dart';
import 'media_viewer_screen.dart';
import 'note_editor_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppStrings strings;
  final bool isDarkMode;
  final ValueChanged<bool> onThemeChanged;
  final ValueChanged<bool> onLanguageChanged;

  const HomeScreen({
    super.key,
    required this.strings,
    required this.isDarkMode,
    required this.onThemeChanged,
    required this.onLanguageChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<VaultFolder> _folders = [];
  List<VaultItem> _allItems = [];
  List<VaultItem> _filteredItems = [];
  VaultFolder? _selectedFolder;
  bool _showHiddenFolders = false;
  bool _loading = true;
  bool _importing = false;
  final TextEditingController _searchController = TextEditingController();
  int _tabIndex = 0; // 0: All/Home, 1: Favorites

  @override
  void initState() {
    super.initState();
    _refreshData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshData() async {
    setState(() => _loading = true);
    final db = DatabaseService.instance;
    final folders = await db.getFolders(includeHidden: _showHiddenFolders);
    List<VaultItem> items;
    if (_searchController.text.trim().isNotEmpty) {
      items = await db.searchItems(_searchController.text, includeHiddenFolders: _showHiddenFolders);
    } else if (_selectedFolder != null) {
      items = await db.getItemsByFolder(_selectedFolder!.id!);
    } else {
      items = await db.getAllItems(includeHiddenFolders: _showHiddenFolders);
    }

    final globalAll = await db.getAllItems(includeHiddenFolders: _showHiddenFolders);

    if (mounted) {
      setState(() {
        _folders = folders;
        _allItems = globalAll;
        _filteredItems = _tabIndex == 1 ? items.where((i) => i.isFavorite).toList() : items;
        _loading = false;
      });
    }
  }

  int get _totalBytes => _allItems.fold(0, (sum, item) => sum + item.sizeBytes);

  Future<void> _openItem(VaultItem item) async {
    if (item.itemType == 'note' || item.itemType == 'text') {
      final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => NoteEditorScreen(
            existingItem: item,
            itemType: item.itemType,
            folders: _folders,
            strings: widget.strings,
          ),
        ),
      );
      if (changed == true) _refreshData();
      return;
    }

    if (item.itemType == 'link' && item.url != null) {
      final uri = Uri.tryParse(item.url!.startsWith('http') ? item.url! : 'https://${item.url!}');
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return;
    }

    if (['image', 'video', 'audio'].contains(item.itemType)) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MediaViewerScreen(item: item, strings: widget.strings),
        ),
      );
      return;
    }

    if (item.filePath != null) {
      final fullPath = await DatabaseService.instance.getFullFilePath(item.filePath!);
      await OpenFilex.open(fullPath);
    }
  }

  void _showAddBottomSheet() {
    final s = widget.strings;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Wrap(
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(s.addContent, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
              ),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                childAspectRatio: 2.8,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  _addOptionTile(Icons.attach_file_rounded, s.addFile, Colors.blue, () {
                    Navigator.pop(ctx);
                    _pickFiles(FileType.any);
                  }),
                  _addOptionTile(Icons.image_rounded, s.addImage, Colors.teal, () {
                    Navigator.pop(ctx);
                    _pickImages();
                  }),
                  _addOptionTile(Icons.video_library_rounded, s.addVideo, Colors.purple, () {
                    Navigator.pop(ctx);
                    _pickVideo();
                  }),
                  _addOptionTile(Icons.note_add_rounded, s.createNote, Colors.orange, () {
                    Navigator.pop(ctx);
                    _openNewEditor('note');
                  }),
                  _addOptionTile(Icons.text_fields_rounded, s.writeText, Colors.indigo, () {
                    Navigator.pop(ctx);
                    _openNewEditor('text');
                  }),
                  _addOptionTile(Icons.link_rounded, s.addLink, Colors.cyan, () {
                    Navigator.pop(ctx);
                    _promptAddLink();
                  }),
                  _addOptionTile(Icons.create_new_folder_rounded, s.createFolder, Colors.amber.shade800, () {
                    Navigator.pop(ctx);
                    _promptFolderDialog();
                  }),
                  _addOptionTile(Icons.mic_rounded, s.recordAudio, Colors.red, () {
                    Navigator.pop(ctx);
                    _showAudioRecorderDialog();
                  }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _addOptionTile(IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: color.withOpacity(0.12),
        ),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickFiles(FileType type) async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true, type: type);
    if (result == null || result.files.isEmpty) return;

    setState(() => _importing = true);
    try {
      for (final pf in result.files) {
        await FileVaultService.importPlatformFile(pf, folderId: _selectedFolder?.id);
      }
    } finally {
      if (mounted) setState(() => _importing = false);
      await _refreshData();
    }
  }

  Future<void> _pickImages() async {
    final picker = ImagePicker();
    final images = await picker.pickMultiImage();
    if (images.isEmpty) return;

    setState(() => _importing = true);
    try {
      for (final img in images) {
        final pf = PlatformFile(name: img.name, size: await img.length(), path: img.path);
        await FileVaultService.importPlatformFile(pf, folderId: _selectedFolder?.id);
      }
    } finally {
      if (mounted) setState(() => _importing = false);
      await _refreshData();
    }
  }

  Future<void> _pickVideo() async {
    final picker = ImagePicker();
    final vid = await picker.pickVideo(source: ImageSource.gallery);
    if (vid == null) return;

    setState(() => _importing = true);
    try {
      final pf = PlatformFile(name: vid.name, size: await vid.length(), path: vid.path);
      await FileVaultService.importPlatformFile(pf, folderId: _selectedFolder?.id);
    } finally {
      if (mounted) setState(() => _importing = false);
      await _refreshData();
    }
  }

  Future<void> _openNewEditor(String type) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => NoteEditorScreen(
          itemType: type,
          defaultFolderId: _selectedFolder?.id,
          folders: _folders,
          strings: widget.strings,
        ),
      ),
    );
    if (changed == true) _refreshData();
  }

  Future<void> _promptAddLink() async {
    final titleCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final s = widget.strings;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.addLink),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleCtrl, decoration: InputDecoration(labelText: s.title)),
            const SizedBox(height: 12),
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: 'URL', hintText: s.urlHint),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s.save)),
        ],
      ),
    );
    if (ok == true && urlCtrl.text.trim().isNotEmpty) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final url = urlCtrl.text.trim();
      final title = titleCtrl.text.trim().isEmpty ? url : titleCtrl.text.trim();
      await DatabaseService.instance.insertItem(
        VaultItem(
          folderId: _selectedFolder?.id,
          title: title,
          itemType: 'link',
          url: url,
          sizeBytes: url.length,
          createdAt: now,
          updatedAt: now,
        ),
      );
      _refreshData();
    }
  }

  Future<void> _promptFolderDialog({VaultFolder? editing}) async {
    final s = widget.strings;
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    int selectedColor = editing?.colorValue ?? 0xFF1E88E5;
    bool isHidden = editing?.isHidden ?? false;

    const palette = [
      0xFFE53935,
      0xFF8E24AA,
      0xFF1E88E5,
      0xFF00897B,
      0xFF43A047,
      0xFFFB8C00,
      0xFF6D4C41,
      0xFF546E7A,
    ];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(editing == null ? s.createFolder : s.rename),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(controller: nameCtrl, decoration: InputDecoration(labelText: s.folderName)),
              const SizedBox(height: 16),
              Text(s.selectColor),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: palette.map((c) {
                  return GestureDetector(
                    onTap: () => setDlgState(() => selectedColor = c),
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: Color(c),
                      child: selectedColor == c ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.hideFolder),
                value: isHidden,
                onChanged: (v) => setDlgState(() => isHidden = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s.save)),
          ],
        ),
      ),
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (editing != null) {
        await DatabaseService.instance.updateFolder(
          editing.copyWith(name: nameCtrl.text.trim(), colorValue: selectedColor, isHidden: isHidden),
        );
      } else {
        await DatabaseService.instance.insertFolder(
          VaultFolder(
            name: nameCtrl.text.trim(),
            colorValue: selectedColor,
            isHidden: isHidden,
            createdAt: now,
          ),
        );
      }
      _refreshData();
    }
  }

  Future<void> _showAudioRecorderDialog() async {
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.strings.micPermissionDenied)));
      }
      return;
    }

    final recorder = AudioRecorder();
    final now = DateTime.now().millisecondsSinceEpoch;
    final fileName = 'rec_$now.m4a';
    final fullPath = await DatabaseService.instance.getFullFilePath(fileName);

    await recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: fullPath);
    int seconds = 0;
    Timer? timer;

    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
            if (ctx.mounted) setDlgState(() => seconds++);
          });
          return AlertDialog(
            title: Text(widget.strings.recordAudio),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.mic_rounded, size: 56, color: Colors.red),
                const SizedBox(height: 12),
                Text(widget.strings.recording),
                const SizedBox(height: 8),
                Text(
                  '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}',
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            actions: [
              FilledButton.icon(
                onPressed: () async {
                  timer?.cancel();
                  await recorder.stop();
                  await recorder.dispose();
                  final pf = PlatformFile(name: 'تسجيل_$now.m4a', size: 0, path: fullPath);
                  await FileVaultService.importPlatformFile(pf, folderId: _selectedFolder?.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                icon: const Icon(Icons.stop),
                label: Text(widget.strings.stopAndSave),
              ),
            ],
          );
        },
      ),
    );
    timer?.cancel();
    _refreshData();
  }

  void _showItemActions(VaultItem item) {
    final s = widget.strings;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: Icon(item.isFavorite ? Icons.star : Icons.star_border, color: Colors.amber),
              title: Text(item.isFavorite ? s.unfavorite : s.favorite),
              onTap: () async {
                Navigator.pop(ctx);
                await DatabaseService.instance.updateItem(item.copyWith(isFavorite: !item.isFavorite));
                _refreshData();
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: Text(s.rename),
              onTap: () {
                Navigator.pop(ctx);
                _promptRenameItem(item);
              },
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_move_rounded),
              title: Text(s.move),
              onTap: () {
                Navigator.pop(ctx);
                _promptMoveItem(item);
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_all_rounded),
              title: Text(s.copy),
              onTap: () async {
                Navigator.pop(ctx);
                await DatabaseService.instance.duplicateItem(item);
                _refreshData();
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_rounded),
              title: Text(s.share),
              onTap: () async {
                Navigator.pop(ctx);
                if (item.filePath != null) {
                  final full = await DatabaseService.instance.getFullFilePath(item.filePath!);
                  await Share.shareXFiles([XFile(full)], text: item.title);
                } else if (item.textContent != null) {
                  await Share.share(item.textContent!);
                } else if (item.url != null) {
                  await Share.share(item.url!);
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_rounded, color: Colors.red),
              title: Text(s.delete, style: const TextStyle(color: Colors.red)),
              onTap: () async {
                Navigator.pop(ctx);
                await DatabaseService.instance.deleteItem(item);
                _refreshData();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _promptRenameItem(VaultItem item) async {
    final ctrl = TextEditingController(text: item.title);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.strings.rename),
        content: TextField(controller: ctrl),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(widget.strings.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(widget.strings.save)),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await DatabaseService.instance.updateItem(item.copyWith(title: ctrl.text.trim()));
      _refreshData();
    }
  }

  Future<void> _promptMoveItem(VaultItem item) async {
    final target = await showDialog<int?>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(widget.strings.move),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, -1),
            child: Text(widget.strings.rootFolder),
          ),
          ..._folders.map(
            (f) => SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, f.id),
              child: Row(
                children: [
                  Icon(Icons.folder, color: Color(f.colorValue)),
                  const SizedBox(width: 8),
                  Text(f.name),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (target != null) {
      await DatabaseService.instance.updateItem(
        item.copyWith(folderId: target == -1 ? null : target, clearFolder: target == -1),
      );
      _refreshData();
    }
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'pdf':
        return Icons.picture_as_pdf_rounded;
      case 'doc':
        return Icons.description_rounded;
      case 'image':
        return Icons.image_rounded;
      case 'video':
        return Icons.movie_rounded;
      case 'audio':
        return Icons.audiotrack_rounded;
      case 'archive':
        return Icons.folder_zip_rounded;
      case 'apk':
        return Icons.android_rounded;
      case 'note':
      case 'text':
        return Icons.sticky_note_2_rounded;
      case 'link':
        return Icons.language_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  Color _colorForType(String type) {
    switch (type) {
      case 'pdf':
        return Colors.red;
      case 'doc':
        return Colors.blue;
      case 'image':
        return Colors.teal;
      case 'video':
        return Colors.purple;
      case 'audio':
        return Colors.deepOrange;
      case 'archive':
        return Colors.brown;
      case 'apk':
        return Colors.green;
      case 'note':
      case 'text':
        return Colors.amber.shade800;
      case 'link':
        return Colors.cyan.shade700;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final theme = Theme.of(context);
    final recentItems = _allItems.take(5).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selectedFolder != null ? _selectedFolder!.name : s.appName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        leading: _selectedFolder != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  setState(() => _selectedFolder = null);
                  _refreshData();
                },
              )
            : null,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_rounded),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(
                    strings: s,
                    isDarkMode: widget.isDarkMode,
                    showHiddenFolders: _showHiddenFolders,
                    onThemeChanged: widget.onThemeChanged,
                    onLanguageChanged: widget.onLanguageChanged,
                    onShowHiddenChanged: (v) {
                      setState(() => _showHiddenFolders = v);
                      _refreshData();
                    },
                    onDataRestored: _refreshData,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _refreshData,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                // Search Bar
                TextField(
                  controller: _searchController,
                  onChanged: (_) => _refreshData(),
                  decoration: InputDecoration(
                    hintText: s.searchHint,
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              _refreshData();
                            },
                          )
                        : null,
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Stats Card
                if (_selectedFolder == null && _searchController.text.isEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: _statCard(
                          s.totalFiles,
                          '${_allItems.length}',
                          Icons.folder_copy_rounded,
                          theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _statCard(
                          s.usedSpace,
                          FileVaultService.formatBytes(_totalBytes),
                          Icons.storage_rounded,
                          theme.colorScheme.secondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Folders Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(s.folders, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                      IconButton(
                        icon: const Icon(Icons.create_new_folder_outlined),
                        onPressed: () => _promptFolderDialog(),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 92,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _folders.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (ctx, idx) {
                        final f = _folders[idx];
                        return GestureDetector(
                          onTap: () {
                            setState(() => _selectedFolder = f);
                            _refreshData();
                          },
                          onLongPress: () => _showFolderOptions(f),
                          child: Container(
                            width: 125,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Color(f.colorValue).withOpacity(0.14),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Color(f.colorValue).withOpacity(0.4)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Icon(Icons.folder_rounded, color: Color(f.colorValue), size: 28),
                                    if (f.isHidden) const Icon(Icons.lock, size: 16),
                                  ],
                                ),
                                Text(
                                  f.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Recently Added Horizontal Strip
                  if (recentItems.isNotEmpty) ...[
                    Text(s.recentFiles, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 76,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: recentItems.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (ctx, idx) {
                          final item = recentItems[idx];
                          final c = _colorForType(item.itemType);
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _openItem(item),
                            child: Container(
                              width: 170,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.5),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: c.withOpacity(0.15),
                                    child: Icon(_iconForType(item.itemType), color: c, size: 20),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                        Text(FileVaultService.formatBytes(item.sizeBytes), style: theme.textTheme.bodySmall),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ],

                // Filter Chips (All vs Favorites)
                Row(
                  children: [
                    FilterChip(
                      selected: _tabIndex == 0,
                      label: Text(s.allFiles),
                      onSelected: (_) {
                        setState(() => _tabIndex = 0);
                        _refreshData();
                      },
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      selected: _tabIndex == 1,
                      label: Text(s.favorites),
                      onSelected: (_) {
                        setState(() => _tabIndex = 1);
                        _refreshData();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Main Files List
                if (_loading)
                  const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
                else if (_filteredItems.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(40),
                      child: Column(
                        children: [
                          Icon(Icons.folder_open_rounded, size: 64, color: theme.colorScheme.outline),
                          const SizedBox(height: 12),
                          Text(s.noFilesYet, textAlign: TextAlign.center),
                        ],
                      ),
                    ),
                  )
                else
                  ..._filteredItems.map((item) {
                    final c = _colorForType(item.itemType);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: c.withOpacity(0.15),
                          child: Icon(_iconForType(item.itemType), color: c),
                        ),
                        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          '${item.itemType.toUpperCase()} • ${FileVaultService.formatBytes(item.sizeBytes)}',
                          style: theme.textTheme.bodySmall,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (item.isFavorite) const Icon(Icons.star_rounded, color: Colors.amber, size: 20),
                            IconButton(
                              icon: const Icon(Icons.more_vert_rounded),
                              onPressed: () => _showItemActions(item),
                            ),
                          ],
                        ),
                        onTap: () => _openItem(item),
                      ),
                    );
                  }),
              ],
            ),
          ),
          if (_importing)
            Container(
              color: Colors.black45,
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 16),
                        Text(s.processing),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddBottomSheet,
        icon: const Icon(Icons.add_rounded, size: 28),
        label: Text(s.isArabic ? 'إضافة' : 'Add', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ),
    );
  }

  void _showFolderOptions(VaultFolder folder) {
    final s = widget.strings;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: Text(s.rename),
              onTap: () {
                Navigator.pop(ctx);
                _promptFolderDialog(editing: folder);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_rounded, color: Colors.red),
              title: Text(s.delete, style: const TextStyle(color: Colors.red)),
              onTap: () async {
                Navigator.pop(ctx);
                await DatabaseService.instance.deleteFolder(folder.id!);
                if (_selectedFolder?.id == folder.id) _selectedFolder = null;
                _refreshData();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
