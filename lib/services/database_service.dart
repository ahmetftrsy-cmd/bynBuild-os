import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../models/vault_models.dart';

class DatabaseService {
  static final DatabaseService instance = DatabaseService._internal();
  DatabaseService._internal();

  Database? _db;
  Directory? _vaultDir;

  Future<Directory> getVaultDirectory() async {
    if (_vaultDir != null && await _vaultDir!.exists()) {
      return _vaultDir!;
    }
    final appDocDir = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(appDocDir.path, 'my_vault_storage'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _vaultDir = dir;
    return dir;
  }

  Future<String> getFullFilePath(String relativePath) async {
    final dir = await getVaultDirectory();
    return p.join(dir.path, relativePath);
  }

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'my_vault_v1.db');
    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE folders (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            color_value INTEGER NOT NULL,
            icon_name TEXT NOT NULL,
            is_hidden INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            folder_id INTEGER,
            title TEXT NOT NULL,
            item_type TEXT NOT NULL,
            file_path TEXT,
            text_content TEXT,
            url TEXT,
            mime_type TEXT,
            size_bytes INTEGER NOT NULL DEFAULT 0,
            is_favorite INTEGER NOT NULL DEFAULT 0,
            is_private INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            FOREIGN KEY (folder_id) REFERENCES folders (id) ON DELETE SET NULL
          )
        ''');

        await _seedDefaultFolders(db);
      },
    );
  }

  Future<void> _seedDefaultFolders(Database db) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final defaults = [
      {'name': 'الملفات المهمة', 'color_value': 0xFFE53935, 'icon_name': 'star', 'is_hidden': 0, 'created_at': now},
      {'name': 'الصور', 'color_value': 0xFF1E88E5, 'icon_name': 'image', 'is_hidden': 0, 'created_at': now + 1},
      {'name': 'الفيديوهات', 'color_value': 0xFF8E24AA, 'icon_name': 'video', 'is_hidden': 0, 'created_at': now + 2},
      {'name': 'الملاحظات', 'color_value': 0xFFFB8C00, 'icon_name': 'note', 'is_hidden': 0, 'created_at': now + 3},
      {'name': 'البرامج والألعاب', 'color_value': 0xFF43A047, 'icon_name': 'apps', 'is_hidden': 0, 'created_at': now + 4},
    ];
    for (final f in defaults) {
      await db.insert('folders', f);
    }
  }

  // Folder Operations
  Future<List<VaultFolder>> getFolders({bool includeHidden = false}) async {
    final db = await database;
    final maps = await db.query(
      'folders',
      where: includeHidden ? null : 'is_hidden = 0',
      orderBy: 'created_at ASC',
    );
    return maps.map((m) => VaultFolder.fromMap(m)).toList();
  }

  Future<int> insertFolder(VaultFolder folder) async {
    final db = await database;
    return await db.insert('folders', folder.toMap());
  }

  Future<int> updateFolder(VaultFolder folder) async {
    final db = await database;
    return await db.update('folders', folder.toMap(), where: 'id = ?', whereArgs: [folder.id]);
  }

  Future<void> deleteFolder(int id) async {
    final db = await database;
    await db.update('items', {'folder_id': null}, where: 'folder_id = ?', whereArgs: [id]);
    await db.delete('folders', where: 'id = ?', whereArgs: [id]);
  }

  // Item Operations
  Future<List<VaultItem>> getAllItems({bool includeHiddenFolders = false}) async {
    final db = await database;
    if (includeHiddenFolders) {
      final maps = await db.query('items', orderBy: 'updated_at DESC');
      return maps.map((m) => VaultItem.fromMap(m)).toList();
    } else {
      final maps = await db.rawQuery('''
        SELECT items.* FROM items
        LEFT JOIN folders ON items.folder_id = folders.id
        WHERE items.folder_id IS NULL OR folders.is_hidden = 0
        ORDER BY items.updated_at DESC
      ''');
      return maps.map((m) => VaultItem.fromMap(m)).toList();
    }
  }

  Future<List<VaultItem>> getItemsByFolder(int folderId) async {
    final db = await database;
    final maps = await db.query(
      'items',
      where: 'folder_id = ?',
      whereArgs: [folderId],
      orderBy: 'updated_at DESC',
    );
    return maps.map((m) => VaultItem.fromMap(m)).toList();
  }

  Future<List<VaultItem>> searchItems(String query, {bool includeHiddenFolders = false}) async {
    final db = await database;
    final q = '%${query.trim()}%';
    final hiddenClause = includeHiddenFolders ? '' : 'AND (items.folder_id IS NULL OR folders.is_hidden = 0)';
    final maps = await db.rawQuery('''
      SELECT items.* FROM items
      LEFT JOIN folders ON items.folder_id = folders.id
      WHERE (
        items.title LIKE ? OR
        items.item_type LIKE ? OR
        items.text_content LIKE ? OR
        items.url LIKE ? OR
        folders.name LIKE ?
      )
      $hiddenClause
      ORDER BY items.updated_at DESC
    ''', [q, q, q, q, q]);
    return maps.map((m) => VaultItem.fromMap(m)).toList();
  }

  Future<int> insertItem(VaultItem item) async {
    final db = await database;
    return await db.insert('items', item.toMap());
  }

  Future<int> updateItem(VaultItem item) async {
    final db = await database;
    return await db.update('items', item.toMap(), where: 'id = ?', whereArgs: [item.id]);
  }

  Future<void> deleteItem(VaultItem item) async {
    final db = await database;
    if (item.filePath != null && item.filePath!.isNotEmpty) {
      final fullPath = await getFullFilePath(item.filePath!);
      final f = File(fullPath);
      if (await f.exists()) {
        await f.delete();
      }
    }
    await db.delete('items', where: 'id = ?', whereArgs: [item.id]);
  }

  Future<VaultItem?> duplicateItem(VaultItem item) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    String? newRelativePath;
    if (item.filePath != null && item.filePath!.isNotEmpty) {
      final srcFull = await getFullFilePath(item.filePath!);
      final srcFile = File(srcFull);
      if (await srcFile.exists()) {
        final ext = p.extension(item.filePath!);
        newRelativePath = '${now}_copy$ext';
        final dstFull = await getFullFilePath(newRelativePath);
        await srcFile.copy(dstFull);
      }
    }
    final copy = VaultItem(
      folderId: item.folderId,
      title: '${item.title} (نسخة)',
      itemType: item.itemType,
      filePath: newRelativePath,
      textContent: item.textContent,
      url: item.url,
      mimeType: item.mimeType,
      sizeBytes: item.sizeBytes,
      isFavorite: false,
      isPrivate: item.isPrivate,
      createdAt: now,
      updatedAt: now,
    );
    final id = await insertItem(copy);
    return copy.copyWith(id: id);
  }
}
