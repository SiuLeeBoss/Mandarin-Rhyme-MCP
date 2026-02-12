import 'package:collection/collection.dart';

class PinyinSyllable {
  final String base;
  final int? tone;

  const PinyinSyllable._(this.base, this.tone);

  factory PinyinSyllable.parse(String input) {
    final trimmed = input.trim().toLowerCase();
    if (trimmed.isEmpty) {
      throw FormatException('Empty pinyin syllable');
    }

    final last = trimmed.codeUnitAt(trimmed.length - 1);
    if (last >= 0x30 && last <= 0x35) {
      final tone = last - 0x30;
      final base = trimmed.substring(0, trimmed.length - 1);
      return PinyinSyllable._(base, tone == 0 ? null : tone);
    }

    return PinyinSyllable._(trimmed, null);
  }

  String rhymeKey({required bool includeTone, bool broad = false}) {
    final finalPart = _extractFinal(base);

    if (broad) {
      final group = _broadRhymeMap[finalPart] ?? finalPart;
      // For broad rhyme, we usually ignore tone, but if includeTone is true, we append it.
      // However, typical usage of "13 Che" is just the rhyme group.
      if (!includeTone) return group;
      final t = tone ?? 0;
      return '$group$t';
    }

    if (!includeTone) return finalPart;
    final t = tone ?? 0;
    return '$finalPart$t';
  }

  @override
  String toString() => tone == null ? base : '$base$tone';
}

const _broadRhymeMap = <String, String>{
  // 发花 (a, ia, ua)
  'a': 'a', 'ia': 'a', 'ua': 'a',
  // 梭波 (o, e, uo)
  'o': 'o', 'e': 'o', 'uo': 'o',
  // 乜斜 (ie, ve)
  'ie': 'ie', 've': 'ie', 'ue': 'ie',
  // 一七 (i, v, er) - Note: er is often separate in modern context but part of 13 Che
  'i': 'i', 'v': 'i', 'er': 'i',
  // 姑苏 (u)
  'u': 'u',
  // 怀来 (ai, uai)
  'ai': 'ai', 'uai': 'ai',
  // 灰堆 (ei, ui)
  'ei': 'ei', 'ui': 'ei', 'uei': 'ei',
  // 遥条 (ao, iao)
  'ao': 'ao', 'iao': 'ao',
  // 由求 (ou, iu)
  'ou': 'ou', 'iu': 'ou', 'iou': 'ou',
  // 言前 (an, ian, uan, van)
  'an': 'an', 'ian': 'an', 'uan': 'an', 'van': 'an',
  // 人辰 (en, in, un, vn)
  'en': 'en', 'in': 'en', 'un': 'en', 'vn': 'en', 'uen': 'en',
  // 江阳 (ang, iang, uang)
  'ang': 'ang', 'iang': 'ang', 'uang': 'ang',
  // 中东 (eng, ing, ong, iong, ueng)
  'eng': 'eng', 'ing': 'eng', 'ong': 'eng', 'iong': 'eng', 'ueng': 'eng',
};

const _finalsByLengthDesc = <String>[
  'iang',
  'iong',
  'uang',
  'ueng',
  'iang',
  'uang',
  'iong',
  'uai',
  'iao',
  'ian',
  'ing',
  'ong',
  'ang',
  'eng',
  'uan',
  'uen',
  'ui',
  'un',
  'uo',
  'ua',
  'ie',
  'ue',
  've',
  'er',
  'ai',
  'ei',
  'ao',
  'ou',
  'an',
  'en',
  'in',
  'ia',
  'iu',
  'i',
  'u',
  'v',
  'a',
  'o',
  'e',
];

String _extractFinal(String base) {
  final normalized = base.replaceAll('ü', 'v');

  final match = _finalsByLengthDesc.firstWhereOrNull(
    (f) => normalized.endsWith(f),
  );

  if (match != null) return match;

  final idx = normalized.indexOf(RegExp(r'[aeiouv]'));
  if (idx < 0) return normalized;
  return normalized.substring(idx);
}
