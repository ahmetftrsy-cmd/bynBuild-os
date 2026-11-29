import 'dart:convert';
import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/vault_models.dart';
import 'database_service.dart';

class FileVaultService {
  static String detectItemType(String fileName) {
    final ext = p.extension(fileName).toLowerCase().replaceAll('.', '');
    if (ext == 'pdf') return 'pdf';
    if (['doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'csv', 'rtf'].contains(ext)) return 'doc';
    if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic'].contains(ext)) return 'image';
    if (['mp4', 'mkv', 'avi', 'mov', 'webm', '3gp', 'flv'].contains(ext)) return 'video';
    if (['mp3', 'wav', 'aac', 'm4a', 'ogg', 'flac', 'opus'].contains(ext)) return 'audio';
    if (['zip', 'rar', '7z', 'tar', 'gz'].contains(ext)) return 'archive';
    if (['apk', 'xapk', 'apks'].contains(ext)) return 'apk';
    if (['txt', 'md', 'json', 'xml', 'log'].contains(ext)) return 'text';
    return 'file';
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const suffixes = ['B', 'KB', 'MB', 'GB', 'TB'];
    int i = 0;
    double size = bytes.toDouble();
    while (size >= 1024 && i < suffixes.length - 1) {
      size /= 1024;
      i++;
    }
    return '${size.toStringAsFixed(i == 0 ? 0 : 1)} ${suffixes[i]}';
  }

  /// Stream-copies large files safely without loading whole file into RAM
  static Future<VaultItem?> importPlatformFile(PlatformFile pf, {int? folderId}) async {
    if (pf.path == null) return null;
    final srcFile = File(pf.path!);
    if (!await srcFile.exists()) return null;

    final now = DateTime.now().millisecondsSinceEpoch;
    final ext = p.extension(pf.name);
    final safeFileName = '${now}_${pf.name.hashCode.abs()}$ext';
    final dstFull = await DatabaseService.instance.getFullFilePath(safeFileName);

    // Stream copy for large files (APK, Video, ZIP)
    final inputStream = srcFile.openRead();
    final outputSink = File(dstFull).openWrite();
    await inputStream.pipe(outputSink);
    await outputSink.flush();
    await outputSink.close();

    final stat = await File(dstFull).stat();
    final itemType = detectItemType(pf.name);

    String? textBody;
    if (itemType == 'text' && stat.size < 512 * 1024) {
      try {
        textBody = await File(dstFull).readAsString();
      } catch (_) {}
    }

    final item = VaultItem(
      folderId: folderId,
      title: pf.name,
      itemType: itemType,
      filePath: safeFileName,
      textContent: textBody,
      sizeBytes: stat.size,
      createdAt: now,
      updatedAt: now,
    );
    final id = await DatabaseService.instance.insertItem(item);
    return item.copyWith(id: id);
  }

  static Future<String> exportFullBackupZip() async {
    final db = DatabaseService.instance;
    final folders = await db.getFolders(includeHidden: true);
    final items = await db.getAllItems(includeHiddenFolders: true);
    final vaultDir = await db.getVaultDirectory();

    final tempDir = await getTemporaryDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final zipPath = p.join(tempDir.path, 'MyVault_Backup_$stamp.zip');

    final manifest = {
      'version': 1,
      'exported_at': stamp,
      'folders': folders.map((f) => f.toMap()).toList(),
      'items': items.map((i) => i.toMap()).toList(),
    };

    final manifestFile = File(p.join(tempDir.path, 'manifest_$stamp.json'));
    await manifestFile.writeAsString(jsonEncode(manifest));

    final encoder = ZipFileEncoder();
    encoder.create(zipPath);
    await encoder.addFile(manifestFile, 'manifest.json');

    for (final item in items) {
      if (item.filePath != null && item.filePath!.isNotEmpty) {
        final f = File(p.join(vaultDir.path, item.filePath!));
        if (await f.exists()) {
          await encoder.addFile(f, 'files/${item.filePath!}');
        }
      }
    }
    encoder.close();
    if (await manifestFile.exists()) {
      await manifestFile.delete();
    }

    await Share.shareXFiles([XFile(zipPath)], text: 'MyVault Backup');
    return zipPath;
  }

  static Future<bool> importBackupZip(String zipFilePath) async {
    final zipFile = File(zipFilePath);
    if (!await zipFile.exists()) return false;

    final tempDir = await getTemporaryDirectory();
    final extractDir = Directory(p.join(tempDir.path, 'restore_${DateTime.now().millisecondsSinceEpoch}'));
    await extractDir.create(recursive: true);

    try {
      final inputStream = InputFileStream(zipFilePath);
      final archive = ZipDecoder().decodeBuffer(inputStream);
      for (final file in archive) {
        if (file.isFile) {
          final outFile = File(p.join(extractDir.path, file.name));
          await outFile.parent.create(recursive: true);
          final outStream = OutputFileStream(outFile.path);
          file.writeContent(outStream);
          outStream.close();
        }
      }
      inputStream.close();

      final manifestFile = File(p.join(extractDir.path, 'manifest.json'));
      if (!await manifestFile.exists()) return false;

      final data = jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      final db = DatabaseService.instance;
      final vaultDir = await db.getVaultDirectory();

      final Map<int, int> folderIdMap = {};
      final rawFolders = (data['folders'] as List<dynamic>? ?? []);
      for (final rf in rawFolders) {
        final map = rf as Map<String, dynamic>;
        final oldId = map['id'] as int?;
        final newFolder = VaultFolder(
          name: map['name'] as String,
          colorValue: map['color_value'] as int,
          iconName: (map['icon_name'] as String?) ?? 'folder',
          isHidden: (map['is_hidden'] as int? ?? 0) == 1,
          createdAt: map['created_at'] as int,
        );
        final newId = await db.insertFolder(newFolder);
        if (oldId != null) {
          folderIdMap[oldId] = newId;
        }
      }

      final rawItems = (data['items'] as List<dynamic>? ?? []);
      for (final ri in rawItems) {
        final map = ri as Map<String, dynamic>;
        final oldFolderId = map['folder_id'] as int?;
        final mappedFolderId = oldFolderId != null ? folderIdMap[oldFolderId] : null;
        String? relPath = map['file_path'] as String?;

        if (relPath != null && relPath.isNotEmpty) {
          final extractedAsset = File(p.join(extractDir.path, 'files', relPath));
          if (await extractedAsset.exists()) {
            final newRelName = '${DateTime.now().microsecondsSinceEpoch}_$relPath';
            final targetAsset = File(p.join(vaultDir.path, newRelName));
            await extractedAsset.copy(targetAsset.path);
            relPath = newRelName;
          } else {
            relPath = null;
          }
        }

        final newItem = VaultItem(
          folderId: mappedFolderId,
          title: map['title'] as String,
          itemType: map['item_type'] as String,
          filePath: relPath,
          textContent: map['text_content'] as String?,
          url: map['url'] as String?,
          mimeType: map['mime_type'] as String?,
          sizeBytes: map['size_bytes'] as int? ?? 0,
          isFavorite: (map['is_favorite'] as int? ?? 0) == 1,
          isPrivate: (map['is_private'] as int? ?? 0) == 1,
          createdAt: map['created_at'] as int,
          updatedAt: map['updated_at'] as int,
        );
        await db.insertItem(newItem);
      }

      return true;
    } finally {
      if (await extractDir.exists()) {
        await extractDir.delete(recursive: true);
      }
    }
  }
}
