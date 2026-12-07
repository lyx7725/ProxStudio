import '../models/mifare_card.dart';

/// 读卡 Dump 历史快照（用于历史对比）
class DumpSnapshot {
  final String id;
  final DateTime createdAt;
  final String note;
  final String uid;
  final MifareCardType cardType;
  final List<String?> blockHexList; // 按全局块号排列，每个元素为 32 位 Hex 或 null

  const DumpSnapshot({
    required this.id,
    required this.createdAt,
    required this.note,
    required this.uid,
    required this.cardType,
    required this.blockHexList,
  });

  factory DumpSnapshot.fromCard(MifareCard card, {String note = ''}) {
    final list = <String?>[];
    for (final s in card.sectors) {
      for (final b in s.blocks) {
        list.add(b.isRead ? b.hexData : null);
      }
    }
    return DumpSnapshot(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      createdAt: DateTime.now(),
      note: note,
      uid: card.uid,
      cardType: card.type,
      blockHexList: list,
    );
  }

  String get timeTag {
    final m = createdAt.month.toString().padLeft(2, '0');
    final d = createdAt.day.toString().padLeft(2, '0');
    final hh = createdAt.hour.toString().padLeft(2, '0');
    final mm = createdAt.minute.toString().padLeft(2, '0');
    final ss = createdAt.second.toString().padLeft(2, '0');
    return '$m-$d $hh:$mm:$ss';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'note': note,
        'uid': uid,
        'cardType': cardType.name,
        'blockHexList': blockHexList,
      };

  factory DumpSnapshot.fromJson(Map<String, dynamic> json) => DumpSnapshot(
        id: json['id'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
        note: json['note'] as String? ?? '',
        uid: json['uid'] as String? ?? '',
        cardType: MifareCardType.values.firstWhere(
          (e) => e.name == json['cardType'],
          orElse: () => MifareCardType.classic1k,
        ),
        blockHexList: (json['blockHexList'] as List<dynamic>? ?? [])
            .map((e) => e as String?)
            .toList(),
      );
}
