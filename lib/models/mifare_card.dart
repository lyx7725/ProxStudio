/// Mifare Classic 卡片容量类型
enum MifareCardType {
  unknown('未知类型', 0),
  mini('Mifare Mini (320B)', 5),
  classic1k('Mifare Classic 1K', 16),
  classic2k('Mifare Classic 2K', 32),
  classic4k('Mifare Classic 4K', 40);

  final String label;
  final int sectorCount;
  const MifareCardType(this.label, this.sectorCount);

  /// 每个扇区的块数（4K 前 32 扇区每扇区 4 块，后 8 扇区每扇区 16 块）
  int blocksInSector(int sectorIndex) {
    if (this == MifareCardType.classic4k && sectorIndex >= 32) {
      return 16;
    }
    return 4;
  }

  /// 该扇区起始全局块号
  int firstBlockOfSector(int sectorIndex) {
    if (this == MifareCardType.classic4k && sectorIndex >= 32) {
      return 128 + (sectorIndex - 32) * 16;
    }
    return sectorIndex * 4;
  }

  /// 总块数
  int get totalBlocks {
    switch (this) {
      case MifareCardType.mini:
        return 20;
      case MifareCardType.classic1k:
        return 64;
      case MifareCardType.classic2k:
        return 128;
      case MifareCardType.classic4k:
        return 256;
      case MifareCardType.unknown:
        return 0;
    }
  }
}

/// 扇区读取/密钥验证状态（用于 UI 颜色区分）
enum SectorStatus {
  /// 灰色：未读取/未验证
  unread,

  /// 绿色：已验证密钥（至少 KeyA 或 KeyB 已验证/数据已读取）
  verified,

  /// 红色：验证失败或读取损坏
  failed,
}

/// 单个块的数据模型（16 字节 = 32 位十六进制字符）
class MifareBlock {
  final int sectorIndex;
  final int blockIndexInSector;
  final int globalBlockIndex;
  String? hexData; // 32 个大写十六进制字符，无空格
  bool isRead;
  bool hasError;

  MifareBlock({
    required this.sectorIndex,
    required this.blockIndexInSector,
    required this.globalBlockIndex,
    this.hexData,
    this.isRead = false,
    this.hasError = false,
  });

  bool get isTrailer =>
      (sectorIndex < 32 && blockIndexInSector == 3) ||
      (sectorIndex >= 32 && blockIndexInSector == 15);

  bool get isManufacturerBlock => globalBlockIndex == 0;

  String get formattedHex {
    if (hexData == null || hexData!.isEmpty) return '-- ' * 16;
    final clean = hexData!.replaceAll(' ', '').toUpperCase();
    final buf = StringBuffer();
    for (int i = 0; i < clean.length; i += 2) {
      if (i > 0) buf.write(' ');
      buf.write(clean.substring(i, (i + 2).clamp(0, clean.length)));
    }
    return buf.toString();
  }

  String get asciiPreview {
    if (hexData == null || hexData!.length < 32) return '................';
    final buf = StringBuffer();
    for (int i = 0; i < 32; i += 2) {
      final byteVal = int.tryParse(hexData!.substring(i, i + 2), radix: 16) ?? 0;
      if (byteVal >= 32 && byteVal <= 126) {
        buf.writeCharCode(byteVal);
      } else {
        buf.write('.');
      }
    }
    return buf.toString();
  }

  MifareBlock copy() => MifareBlock(
        sectorIndex: sectorIndex,
        blockIndexInSector: blockIndexInSector,
        globalBlockIndex: globalBlockIndex,
        hexData: hexData,
        isRead: isRead,
        hasError: hasError,
      );
}

/// 扇区模型
class MifareSector {
  final int index;
  final List<MifareBlock> blocks;
  String? keyA;
  String? keyB;
  bool keyAValid;
  bool keyBValid;
  SectorStatus status;
  String? errorMessage;

  MifareSector({
    required this.index,
    required this.blocks,
    this.keyA,
    this.keyB,
    this.keyAValid = false,
    this.keyBValid = false,
    this.status = SectorStatus.unread,
    this.errorMessage,
  });

  int get readBlockCount => blocks.where((b) => b.isRead && !b.hasError).length;

  bool get isFullyRead =>
      blocks.isNotEmpty && blocks.every((b) => b.isRead && !b.hasError);

  MifareSector copy() => MifareSector(
        index: index,
        blocks: blocks.map((b) => b.copy()).toList(),
        keyA: keyA,
        keyB: keyB,
        keyAValid: keyAValid,
        keyBValid: keyBValid,
        status: status,
        errorMessage: errorMessage,
      );
}

/// Mifare 卡片完整信息与扇区集合
class MifareCard {
  final String uid;
  final String atqa;
  final String sak;
  final MifareCardType type;
  final String? magicType; // 例如 "Gen1a", "Gen2/CUID", null 表示普通卡或未检测
  final bool prngWeak;
  final List<MifareSector> sectors;

  const MifareCard({
    required this.uid,
    required this.atqa,
    required this.sak,
    required this.type,
    this.magicType,
    this.prngWeak = false,
    required this.sectors,
  });

  factory MifareCard.empty({MifareCardType type = MifareCardType.classic1k}) {
    final sectors = List.generate(type.sectorCount, (s) {
      final count = type.blocksInSector(s);
      final first = type.firstBlockOfSector(s);
      final blocks = List.generate(count, (b) {
        return MifareBlock(
          sectorIndex: s,
          blockIndexInSector: b,
          globalBlockIndex: first + b,
        );
      });
      return MifareSector(index: s, blocks: blocks);
    });
    return MifareCard(
      uid: '',
      atqa: '',
      sak: '',
      type: type,
      sectors: sectors,
    );
  }

  bool get hasUid => uid.isNotEmpty;

  int get verifiedSectorCount =>
      sectors.where((s) => s.status == SectorStatus.verified).length;

  int get failedSectorCount =>
      sectors.where((s) => s.status == SectorStatus.failed).length;

  MifareCard copyWith({
    String? uid,
    String? atqa,
    String? sak,
    MifareCardType? type,
    String? magicType,
    bool clearMagicType = false,
    bool? prngWeak,
    List<MifareSector>? sectors,
  }) {
    return MifareCard(
      uid: uid ?? this.uid,
      atqa: atqa ?? this.atqa,
      sak: sak ?? this.sak,
      type: type ?? this.type,
      magicType: clearMagicType ? null : (magicType ?? this.magicType),
      prngWeak: prngWeak ?? this.prngWeak,
      sectors: sectors ?? this.sectors.map((s) => s.copy()).toList(),
    );
  }
}
