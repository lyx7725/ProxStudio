import 'dart:io';
import 'dart:typed_data';

import '../models/mifare_card.dart';

/// Dump 导出与 Restore 导入服务（支持 .bin 和 .eml 格式）
class DumpFileService {
  /// 将卡片所有块数据导出为二进制 .bin 文件
  static Future<void> exportBin(MifareCard card, String filePath) async {
    final totalBlocks = card.type.totalBlocks;
    final bytes = Uint8List(totalBlocks * 16);

    for (final sector in card.sectors) {
      for (final block in sector.blocks) {
        final offset = block.globalBlockIndex * 16;
        if (offset + 16 > bytes.length) continue;
        final hex = block.hexData;
        if (hex != null && hex.length == 32) {
          for (int i = 0; i < 16; i++) {
            bytes[offset + i] =
                int.tryParse(hex.substring(i * 2, i * 2 + 2), radix: 16) ?? 0;
          }
        }
      }
    }

    await File(filePath).writeAsBytes(bytes, flush: true);
  }

  /// 将卡片所有块数据导出为 .eml 文本文件（每行 32 位十六进制字符）
  static Future<void> exportEml(MifareCard card, String filePath) async {
    final lines = <String>[];
    for (final sector in card.sectors) {
      for (final block in sector.blocks) {
        final hex = (block.hexData != null && block.hexData!.length == 32)
            ? block.hexData!.toUpperCase()
            : '0' * 32;
        lines.add(hex);
      }
    }
    await File(filePath).writeAsString('${lines.join('\n')}\n', flush: true);
  }

  /// 从 .bin 或 .eml 文件导入并构建 MifareCard 模型
  static Future<MifareCard> importFile(String filePath) async {
    final lower = filePath.toLowerCase();
    final List<String> blockHexList = [];

    if (lower.endsWith('.eml')) {
      final content = await File(filePath).readAsString();
      final lines = content.split(RegExp(r'\r?\n'));
      for (final line in lines) {
        final clean = line.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toUpperCase();
        if (clean.length == 32) {
          blockHexList.add(clean);
        }
      }
    } else {
      final bytes = await File(filePath).readAsBytes();
      final blockCount = bytes.length ~/ 16;
      for (int i = 0; i < blockCount; i++) {
        final buf = StringBuffer();
        for (int j = 0; j < 16; j++) {
          buf.write(bytes[i * 16 + j].toRadixString(16).padLeft(2, '0'));
        }
        blockHexList.add(buf.toString().toUpperCase());
      }
    }

    final type = _inferTypeFromBlockCount(blockHexList.length);
    final baseCard = MifareCard.empty(type: type);
    final updatedSectors = <MifareSector>[];

    for (final sector in baseCard.sectors) {
      final updatedBlocks = <MifareBlock>[];
      for (final block in sector.blocks) {
        if (block.globalBlockIndex < blockHexList.length) {
          final hex = blockHexList[block.globalBlockIndex];
          updatedBlocks.add(
            MifareBlock(
              sectorIndex: block.sectorIndex,
              blockIndexInSector: block.blockIndexInSector,
              globalBlockIndex: block.globalBlockIndex,
              hexData: hex,
              isRead: true,
              hasError: false,
            ),
          );
        } else {
          updatedBlocks.add(block);
        }
      }

      // 从扇区尾块提取 KeyA / KeyB
      String? keyA;
      String? keyB;
      if (updatedBlocks.isNotEmpty && updatedBlocks.last.hexData != null) {
        final trailer = updatedBlocks.last.hexData!;
        if (trailer.length == 32) {
          keyA = trailer.substring(0, 12);
          keyB = trailer.substring(20, 32);
        }
      }

      final allRead = updatedBlocks.every((b) => b.isRead);
      updatedSectors.add(
        MifareSector(
          index: sector.index,
          blocks: updatedBlocks,
          keyA: keyA,
          keyB: keyB,
          keyAValid: keyA != null,
          keyBValid: keyB != null,
          status: allRead ? SectorStatus.verified : SectorStatus.unread,
        ),
      );
    }

    // 从 Block 0 前 4 字节提取 UID
    String uid = '';
    if (blockHexList.isNotEmpty && blockHexList.first.length >= 8) {
      final b0 = blockHexList.first;
      uid = '${b0.substring(0, 2)} ${b0.substring(2, 4)} ${b0.substring(4, 6)} ${b0.substring(6, 8)}';
    }

    return MifareCard(
      uid: uid,
      atqa: '-- --',
      sak: '--',
      type: type,
      sectors: updatedSectors,
    );
  }

  static MifareCardType _inferTypeFromBlockCount(int blocks) {
    if (blocks <= 20) return MifareCardType.mini;
    if (blocks <= 64) return MifareCardType.classic1k;
    if (blocks <= 128) return MifareCardType.classic2k;
    return MifareCardType.classic4k;
  }
}
