import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../l10n/app_strings.dart';
import '../models/vault_models.dart';
import '../services/database_service.dart';

class NoteEditorScreen extends StatefulWidget {
  final VaultItem? existingItem;
  final String itemType; // 'note' or 'text'
  final int? defaultFolderId;
  final List<VaultFolder> folders;
  final AppStrings strings;

  const NoteEditorScreen({
    super.key,
    this.existingItem,
    this.itemType = 'note',
    this.defaultFolderId,
    required this.folders,
    required this.strings,
  });

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  late TextEditingController _titleController;
  late TextEditingController _bodyController;
  int? _selectedFolderId;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.existingItem?.title ?? '');
    _bodyController = TextEditingController(text: widget.existingItem?.textContent ?? '');
    _selectedFolderId = widget.existingItem?.folderId ?? widget.defaultFolderId;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleController.text.trim().isEmpty
        ? (widget.strings.isArabic ? 'ملاحظة بدون عنوان' : 'Untitled Note')
        : _titleController.text.trim();
    final body = _bodyController.text;
    final now = DateTime.now().millisecondsSinceEpoch;
    final bytes = body.codeUnits.length;

    if (widget.existingItem != null) {
      if (widget.existingItem!.filePath != null) {
        final full = await DatabaseService.instance.getFullFilePath(widget.existingItem!.filePath!);
        final f = File(full);
        if (await f.exists()) {
          await f.writeAsString(body);
        }
      }
      final updated = widget.existingItem!.copyWith(
        title: title,
        textContent: body,
        folderId: _selectedFolderId,
        clearFolder: _selectedFolderId == null,
        sizeBytes: bytes,
        updatedAt: now,
      );
      await DatabaseService.instance.updateItem(updated);
    } else {
      final item = VaultItem(
        folderId: _selectedFolderId,
        title: title,
        itemType: widget.itemType,
        textContent: body,
        sizeBytes: bytes,
        createdAt: now,
        updatedAt: now,
      );
      await DatabaseService.instance.insertItem(item);
    }

    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existingItem == null ? widget.strings.createNote : widget.existingItem!.title),
        actions: [
          IconButton(
            tooltip: widget.strings.copy,
            icon: const Icon(Icons.copy_rounded),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: '${_titleController.text}\n\n${_bodyController.text}'));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.strings.copiedText)));
            },
          ),
          IconButton(
            tooltip: widget.strings.share,
            icon: const Icon(Icons.share_rounded),
            onPressed: () {
              Share.share('${_titleController.text}\n\n${_bodyController.text}');
            },
          ),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: Text(widget.strings.save),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _titleController,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                hintText: widget.strings.title,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              value: _selectedFolderId,
              decoration: InputDecoration(
                labelText: widget.strings.folders,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              items: [
                DropdownMenuItem<int?>(value: null, child: Text(widget.strings.rootFolder)),
                ...widget.folders.map((f) => DropdownMenuItem<int?>(value: f.id, child: Text(f.name))),
              ],
              onChanged: (v) => setState(() => _selectedFolderId = v),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TextField(
                controller: _bodyController,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  hintText: widget.strings.content,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
