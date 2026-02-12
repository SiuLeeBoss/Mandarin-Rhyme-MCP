import 'dart:convert';
import 'dart:io';

import 'pinyin.dart';

class PinyinDictionary {
  final Map<String, List<PinyinSyllable>> _charToPinyin;
  final Set<String> commonChars;

  PinyinDictionary._(this._charToPinyin, {Set<String>? commonChars})
    : commonChars = commonChars ?? const {};

  factory PinyinDictionary.builtInMinimal() {
    return PinyinDictionary._({
      '我': [PinyinSyllable.parse('wo3')],
      '你': [PinyinSyllable.parse('ni3')],
      '他': [PinyinSyllable.parse('ta1')],
      '她': [PinyinSyllable.parse('ta1')],
      '它': [PinyinSyllable.parse('ta1')],
      '愛': [PinyinSyllable.parse('ai4')],
      '爱': [PinyinSyllable.parse('ai4')],
      '在': [PinyinSyllable.parse('zai4')],
      '來': [PinyinSyllable.parse('lai2')],
      '来': [PinyinSyllable.parse('lai2')],
      '海': [PinyinSyllable.parse('hai3')],
      '台': [PinyinSyllable.parse('tai2')],
      '臺': [PinyinSyllable.parse('tai2')],
      '光': [PinyinSyllable.parse('guang1')],
      '夢': [PinyinSyllable.parse('meng4')],
      '梦': [PinyinSyllable.parse('meng4')],
      '心': [PinyinSyllable.parse('xin1')],
      '情': [PinyinSyllable.parse('qing2')],
      '風': [PinyinSyllable.parse('feng1')],
      '风': [PinyinSyllable.parse('feng1')],
      '雨': [PinyinSyllable.parse('yu3')],
      '月': [PinyinSyllable.parse('yue4')],
      '夜': [PinyinSyllable.parse('ye4')],
      '歌': [PinyinSyllable.parse('ge1')],
    });
  }

  static PinyinDictionary fromJsonMap(
    Map<String, Object?> json, {
    Set<String>? commonChars,
  }) {
    final map = <String, List<PinyinSyllable>>{};

    for (final entry in json.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key.isEmpty) continue;

      if (value is String) {
        map[key] = [PinyinSyllable.parse(value)];
        continue;
      }

      if (value is List) {
        final items = <PinyinSyllable>[];
        for (final v in value) {
          if (v is String && v.trim().isNotEmpty) {
            items.add(PinyinSyllable.parse(v));
          }
        }
        if (items.isNotEmpty) {
          map[key] = items;
        }
      }
    }

    return PinyinDictionary._(map, commonChars: commonChars);
  }

  static Future<PinyinDictionary> fromJsonFile(
    String path, {
    String? commonCharsPath,
  }) async {
    final file = File(path);
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, Object?>) {
      throw FormatException('Dictionary JSON must be an object map');
    }

    Set<String>? common;
    if (commonCharsPath != null) {
      final f = File(commonCharsPath);
      if (await f.exists()) {
        try {
          final content = await f.readAsString();
          common = content.runes.map((r) => String.fromCharCode(r)).toSet();
        } catch (e) {
          stderr.writeln('Warning: Failed to load common chars: $e');
        }
      }
    }

    return fromJsonMap(decoded, commonChars: common);
  }

  List<PinyinSyllable>? lookupChar(String hanChar) => _charToPinyin[hanChar];

  bool isCommon(String hanChar) => commonChars.contains(hanChar);

  Iterable<MapEntry<String, List<PinyinSyllable>>> get entries =>
      _charToPinyin.entries;
}
