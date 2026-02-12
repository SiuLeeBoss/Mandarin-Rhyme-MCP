import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

Future<void> initDictionary({required String outPath, Uri? sourceZip}) async {
  final source =
      sourceZip ??
      Uri.parse('https://www.unicode.org/Public/UCD/latest/ucd/Unihan.zip');
  final tmpDir = await Directory.systemTemp.createTemp('mandarin_rhyme_tool_');
  try {
    final zipFile = File('${tmpDir.path}${Platform.pathSeparator}Unihan.zip');
    await _downloadToFile(source, zipFile);

    final bytes = await zipFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    final entry = archive.files.firstWhere(
      (f) => f.name == 'Unihan_Readings.txt',
      orElse: () => throw StateError('Unihan_Readings.txt not found in zip'),
    );

    final contentBytes = entry.content as List<int>;
    final content = utf8.decode(contentBytes, allowMalformed: true);

    final map = parseUnihanReadings(content);

    final outFile = File(outPath);
    await outFile.parent.create(recursive: true);
    await outFile.writeAsString(jsonEncode(map));
  } finally {
    try {
      await tmpDir.delete(recursive: true);
    } catch (_) {}
  }
}

Map<String, List<String>> parseUnihanReadings(String content) {
  final map = <String, List<String>>{};
  for (final line in const LineSplitter().convert(content)) {
    if (line.isEmpty || line.startsWith('#')) continue;
    final parts = line.split('\t');
    if (parts.length < 3) continue;
    final code = parts[0];
    final field = parts[1];
    final value = parts[2];
    if (field != 'kMandarin') continue;
    if (!code.startsWith('U+')) continue;
    final hex = code.substring(2);
    final cp = int.tryParse(hex, radix: 16);
    if (cp == null) continue;

    final han = String.fromCharCode(cp);
    final readings = value
        .split(' ')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .map(_normalizePinyin)
        .toSet()
        .toList(growable: false);
    if (readings.isEmpty) continue;
    map[han] = readings;
  }
  return map;
}

String _normalizePinyin(String input) {
  final trimmed = input.trim().toLowerCase();
  if (trimmed.isEmpty) return trimmed;

  final last = trimmed.codeUnitAt(trimmed.length - 1);
  if (last >= 0x31 && last <= 0x35) {
    return trimmed;
  }

  var tone = 0;
  final out = StringBuffer();

  for (final rune in trimmed.runes) {
    final mapped = _toneMarkedCharToBaseAndTone[rune];
    if (mapped != null) {
      out.writeCharCode(mapped.$1);
      tone = mapped.$2;
    } else {
      out.writeCharCode(rune);
    }
  }

  if (tone != 0) {
    out.write(tone.toString());
  }
  return out.toString();
}

const _toneMarkedCharToBaseAndTone = <int, (int, int)>{
  0x0101: (0x0061, 1), // ā
  0x00E1: (0x0061, 2), // á
  0x01CE: (0x0061, 3), // ǎ
  0x00E0: (0x0061, 4), // à
  0x0113: (0x0065, 1), // ē
  0x00E9: (0x0065, 2), // é
  0x011B: (0x0065, 3), // ě
  0x00E8: (0x0065, 4), // è
  0x012B: (0x0069, 1), // ī
  0x00ED: (0x0069, 2), // í
  0x01D0: (0x0069, 3), // ǐ
  0x00EC: (0x0069, 4), // ì
  0x014D: (0x006F, 1), // ō
  0x00F3: (0x006F, 2), // ó
  0x01D2: (0x006F, 3), // ǒ
  0x00F2: (0x006F, 4), // ò
  0x016B: (0x0075, 1), // ū
  0x00FA: (0x0075, 2), // ú
  0x01D4: (0x0075, 3), // ǔ
  0x00F9: (0x0075, 4), // ù
  0x01D6: (0x00FC, 1), // ǖ -> ü
  0x01D8: (0x00FC, 2), // ǘ -> ü
  0x01DA: (0x00FC, 3), // ǚ -> ü
  0x01DC: (0x00FC, 4), // ǜ -> ü
  0x0144: (0x006E, 2), // ń
  0x0148: (0x006E, 3), // ň
  0x01F9: (0x006E, 4), // ǹ
  0x1E3F: (0x006D, 2), // ḿ
};

Future<void> _downloadToFile(Uri url, File outFile) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(url);
    request.headers.set(
      HttpHeaders.userAgentHeader,
      'mandarin_rhyme_tool/0.1.0',
    );
    final response = await request.close();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('HTTP ${response.statusCode}', uri: url);
    }
    await outFile.parent.create(recursive: true);
    final sink = outFile.openWrite();
    await response.pipe(sink);
  } finally {
    client.close(force: true);
  }
}
