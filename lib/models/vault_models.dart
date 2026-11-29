class VaultFolder {
  final int? id;
  final String name;
  final int colorValue;
  final String iconName;
  final bool isHidden;
  final int createdAt;

  VaultFolder({
    this.id,
    required this.name,
    required this.colorValue,
    this.iconName = 'folder',
    this.isHidden = false,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'color_value': colorValue,
      'icon_name': iconName,
      'is_hidden': isHidden ? 1 : 0,
      'created_at': createdAt,
    };
  }

  factory VaultFolder.fromMap(Map<String, dynamic> map) {
    return VaultFolder(
      id: map['id'] as int?,
      name: map['name'] as String,
      colorValue: map['color_value'] as int,
      iconName: (map['icon_name'] as String?) ?? 'folder',
      isHidden: (map['is_hidden'] as int? ?? 0) == 1,
      createdAt: map['created_at'] as int,
    );
  }

  VaultFolder copyWith({
    int? id,
    String? name,
    int? colorValue,
    String? iconName,
    bool? isHidden,
    int? createdAt,
  }) {
    return VaultFolder(
      id: id ?? this.id,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
      iconName: iconName ?? this.iconName,
      isHidden: isHidden ?? this.isHidden,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

class VaultItem {
  final int? id;
  final int? folderId;
  final String title;
  final String itemType; // pdf, doc, image, video, audio, archive, apk, note, text, link, file
  final String? filePath; // relative path inside app vault dir
  final String? textContent;
  final String? url;
  final String? mimeType;
  final int sizeBytes;
  final bool isFavorite;
  final bool isPrivate;
  final int createdAt;
  final int updatedAt;

  VaultItem({
    this.id,
    this.folderId,
    required this.title,
    required this.itemType,
    this.filePath,
    this.textContent,
    this.url,
    this.mimeType,
    this.sizeBytes = 0,
    this.isFavorite = false,
    this.isPrivate = false,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'folder_id': folderId,
      'title': title,
      'item_type': itemType,
      'file_path': filePath,
      'text_content': textContent,
      'url': url,
      'mime_type': mimeType,
      'size_bytes': sizeBytes,
      'is_favorite': isFavorite ? 1 : 0,
      'is_private': isPrivate ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory VaultItem.fromMap(Map<String, dynamic> map) {
    return VaultItem(
      id: map['id'] as int?,
      folderId: map['folder_id'] as int?,
      title: map['title'] as String,
      itemType: map['item_type'] as String,
      filePath: map['file_path'] as String?,
      textContent: map['text_content'] as String?,
      url: map['url'] as String?,
      mimeType: map['mime_type'] as String?,
      sizeBytes: map['size_bytes'] as int? ?? 0,
      isFavorite: (map['is_favorite'] as int? ?? 0) == 1,
      isPrivate: (map['is_private'] as int? ?? 0) == 1,
      createdAt: map['created_at'] as int,
      updatedAt: map['updated_at'] as int,
    );
  }

  VaultItem copyWith({
    int? id,
    int? folderId,
    bool clearFolder = false,
    String? title,
    String? itemType,
    String? filePath,
    String? textContent,
    String? url,
    String? mimeType,
    int? sizeBytes,
    bool? isFavorite,
    bool? isPrivate,
    int? createdAt,
    int? updatedAt,
  }) {
    return VaultItem(
      id: id ?? this.id,
      folderId: clearFolder ? null : (folderId ?? this.folderId),
      title: title ?? this.title,
      itemType: itemType ?? this.itemType,
      filePath: filePath ?? this.filePath,
      textContent: textContent ?? this.textContent,
      url: url ?? this.url,
      mimeType: mimeType ?? this.mimeType,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      isFavorite: isFavorite ?? this.isFavorite,
      isPrivate: isPrivate ?? this.isPrivate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
