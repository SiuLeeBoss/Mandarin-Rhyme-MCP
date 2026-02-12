import 'package:collection/collection.dart';

import 'dictionary.dart';
import 'pinyin.dart';
import 'rhyme_options.dart';

class RhymeEntry {
  final String hanChar;
  final PinyinSyllable pinyin;

  const RhymeEntry(this.hanChar, this.pinyin);
}

class RhymeAnalysis {
  final String hanChar;
  final PinyinSyllable pinyin;
  final String rhymeKey;

  const RhymeAnalysis({
    required this.hanChar,
    required this.pinyin,
    required this.rhymeKey,
  });
}

class RhymeEngine {
  final PinyinDictionary dictionary;
  late final Map<String, List<RhymeEntry>> _rhymeIndexFinalOnly;
  late final Map<String, List<RhymeEntry>> _rhymeIndexFinalAndTone;
  late final Map<String, List<RhymeEntry>> _rhymeIndexBroad;

  RhymeEngine({required this.dictionary}) {
    _rhymeIndexFinalOnly = <String, List<RhymeEntry>>{};
    _rhymeIndexFinalAndTone = <String, List<RhymeEntry>>{};
    _rhymeIndexBroad = <String, List<RhymeEntry>>{};

    for (final entry in dictionary.entries) {
      final hanChar = entry.key;
      for (final p in entry.value) {
        final e = RhymeEntry(hanChar, p);

        final k1 = p.rhymeKey(includeTone: false);
        (_rhymeIndexFinalOnly[k1] ??= []).add(e);

        final k2 = p.rhymeKey(includeTone: true);
        (_rhymeIndexFinalAndTone[k2] ??= []).add(e);

        final k3 = p.rhymeKey(includeTone: false, broad: true);
        (_rhymeIndexBroad[k3] ??= []).add(e);
      }
    }

    for (final m in [
      _rhymeIndexFinalOnly,
      _rhymeIndexFinalAndTone,
      _rhymeIndexBroad,
    ]) {
      for (final k in m.keys) {
        m[k]!.sort((a, b) {
          final isCommonA = dictionary.isCommon(a.hanChar);
          final isCommonB = dictionary.isCommon(b.hanChar);
          if (isCommonA && !isCommonB) return -1;
          if (!isCommonA && isCommonB) return 1;
          return a.hanChar.compareTo(b.hanChar);
        });
      }
    }
  }

  RhymeAnalysis? analyzeText(
    String text, {
    RhymeOptions options = const RhymeOptions(),
  }) {
    if (text.isEmpty) return null;
    // 取最後一個漢字
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;

    final lastCode = trimmed.runes.last;
    final lastChar = String.fromCharCode(lastCode);
    return _analyzeChar(lastChar, options: options);
  }

  /// 分析整串文字，回傳每個漢字的分析結果
  List<RhymeAnalysis> analyzeString(
    String text, {
    RhymeOptions options = const RhymeOptions(),
  }) {
    final results = <RhymeAnalysis>[];
    for (final code in text.trim().runes) {
      final char = String.fromCharCode(code);
      final analysis = _analyzeChar(char, options: options);
      if (analysis != null) {
        results.add(analysis);
      }
    }
    return results;
  }

  RhymeAnalysis? _analyzeChar(
    String char, {
    RhymeOptions options = const RhymeOptions(),
  }) {
    final pinyins = dictionary.lookupChar(char);
    if (pinyins == null || pinyins.isEmpty) return null;

    // 預設取第一個讀音
    final pinyin = pinyins.first;

    // 根據選項產生 rhymeKey
    final includeTone = options.granularity == RhymeGranularity.finalAndTone;
    final broad = options.granularity == RhymeGranularity.broad;
    final key = pinyin.rhymeKey(includeTone: includeTone, broad: broad);

    return RhymeAnalysis(hanChar: char, pinyin: pinyin, rhymeKey: key);
  }

  /// 取得多字押韻矩陣（Rhyme Matrix）
  /// 回傳每一位置的押韻候選字列表
  List<List<RhymeEntry>> getRhymeMatrix(
    String text, {
    RhymeOptions options = const RhymeOptions(),
    int limit = 50,
  }) {
    final analysis = analyzeString(text, options: options);
    final matrix = <List<RhymeEntry>>[];

    for (final item in analysis) {
      final candidates = candidatesForRhymeKey(
        item.rhymeKey,
        options: options,
        limit: limit,
      );
      matrix.add(candidates);
    }

    return matrix;
  }

  String? rhymeKeyForText(
    String text, {
    RhymeOptions options = const RhymeOptions(),
  }) {
    return analyzeText(text, options: options)?.rhymeKey;
  }

  String? rhymeKeyForHanChar(
    String hanChar, {
    RhymeOptions options = const RhymeOptions(),
  }) {
    final pinyins = dictionary.lookupChar(hanChar);
    final p = pinyins?.firstOrNull;
    if (p == null) return null;

    final includeTone = options.granularity == RhymeGranularity.finalAndTone;
    final broad = options.granularity == RhymeGranularity.broad;
    return p.rhymeKey(includeTone: includeTone, broad: broad);
  }

  bool areRhyming(
    String a,
    String b, {
    RhymeOptions options = const RhymeOptions(),
  }) {
    final ka = rhymeKeyForText(a, options: options);
    final kb = rhymeKeyForText(b, options: options);
    if (ka == null || kb == null) return false;
    return ka == kb;
  }

  /// 檢查兩個字串是否押韻（支援多字雙押/多押）
  /// 從最後一個字開始倒序比對，直到其中一方沒字為止
  bool checkRhyme(
    String a,
    String b, {
    RhymeOptions options = const RhymeOptions(),
  }) {
    final listA = analyzeString(a, options: options);
    final listB = analyzeString(b, options: options);
    if (listA.isEmpty || listB.isEmpty) return false;

    final minLen = listA.length < listB.length ? listA.length : listB.length;
    for (var i = 1; i <= minLen; i++) {
      final keyA = listA[listA.length - i].rhymeKey;
      final keyB = listB[listB.length - i].rhymeKey;
      if (keyA != keyB) return false;
    }
    return true;
  }

  List<RhymeEntry> candidatesForRhymeKey(
    String key, {
    RhymeOptions options = const RhymeOptions(),
    int limit = 50,
  }) {
    final Map<String, List<RhymeEntry>> index;
    switch (options.granularity) {
      case RhymeGranularity.finalOnly:
        index = _rhymeIndexFinalOnly;
        break;
      case RhymeGranularity.finalAndTone:
        index = _rhymeIndexFinalAndTone;
        break;
      case RhymeGranularity.broad:
        index = _rhymeIndexBroad;
        break;
    }

    final list = index[key];
    if (list == null || list.isEmpty) return const [];
    if (limit <= 0) return const [];
    return list.take(limit).toList(growable: false);
  }
}

String? _lastHanChar(String text) {
  for (final cp in text.runes.toList().reversed) {
    if (_isHanCodePoint(cp)) {
      return String.fromCharCode(cp);
    }
  }
  return null;
}

bool _isHanCodePoint(int cp) {
  if (cp >= 0x4E00 && cp <= 0x9FFF) return true;
  if (cp >= 0x3400 && cp <= 0x4DBF) return true;
  if (cp >= 0x20000 && cp <= 0x2A6DF) return true;
  if (cp >= 0x2A700 && cp <= 0x2B73F) return true;
  if (cp >= 0x2B740 && cp <= 0x2B81F) return true;
  if (cp >= 0x2B820 && cp <= 0x2CEAF) return true;
  if (cp >= 0x2CEB0 && cp <= 0x2EBEF) return true;
  if (cp >= 0x30000 && cp <= 0x3134F) return true;
  return false;
}
