import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:mandarin_rhyme_tool/mandarin_rhyme_tool.dart';
import 'package:mandarin_rhyme_tool/src/dict_init.dart';
import 'package:mandarin_rhyme_tool/src/mcp_server.dart';

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption('dict', help: '拼音字典 JSON 檔路徑（選填）')
    ..addFlag('help', abbr: 'h', negatable: false);

  parser.addCommand('key')
    ..addOption('text', help: '要取押韻鍵的文字', mandatory: true)
    ..addFlag('tone', help: '包含聲調（更嚴格）', defaultsTo: false)
    ..addFlag('broad', help: '寬式押韻（十三轍）', defaultsTo: false)
    ..addFlag('json', help: '輸出 JSON', defaultsTo: false);

  parser.addCommand('rhyme')
    ..addOption('text', help: '從文字最後一字取押韻鍵')
    ..addOption('key', help: '直接指定押韻鍵')
    ..addFlag('tone', help: '包含聲調（更嚴格）', defaultsTo: false)
    ..addFlag('broad', help: '寬式押韻（十三轍）', defaultsTo: false)
    ..addOption('limit', help: '最多回傳幾筆', defaultsTo: '50')
    ..addFlag('json', help: '輸出 JSON', defaultsTo: false);

  parser.addCommand('check')
    ..addOption('a', help: '文字 A', mandatory: true)
    ..addOption('b', help: '文字 B', mandatory: true)
    ..addFlag('tone', help: '包含聲調（更嚴格）', defaultsTo: false)
    ..addFlag('broad', help: '寬式押韻（十三轍）', defaultsTo: false)
    ..addFlag('json', help: '輸出 JSON', defaultsTo: false);

  parser.addCommand('mcp');

  final dictCmd = parser.addCommand('dict');
  dictCmd
      .addCommand('init')
      .addOption(
        'out',
        help: '輸出 JSON 字典路徑',
        defaultsTo: 'data\\pinyin_dict.json',
      );

  final argResults = parser.parse(arguments);
  final cmd = argResults.command;

  if (argResults['help'] == true || cmd == null) {
    _printUsage(parser);
    exitCode = 0;
    return;
  }

  final dictPath = argResults['dict'] as String?;
  final dict = await _loadDictionary(dictPath);
  final engine = RhymeEngine(dictionary: dict);

  switch (cmd.name) {
    case 'key':
      await _cmdKey(engine, cmd);
      return;
    case 'rhyme':
      await _cmdRhyme(engine, cmd);
      return;
    case 'check':
      await _cmdCheck(engine, cmd);
      return;
    case 'mcp':
      await runMcpServer(engine: engine);
      return;
    case 'dict':
      await _cmdDict(cmd);
      return;
    default:
      _printUsage(parser);
      exitCode = 64;
      return;
  }
}

Future<void> _cmdDict(ArgResults cmd) async {
  final sub = cmd.command;
  if (sub == null) {
    stderr.writeln('請使用：dict init');
    exitCode = 64;
    return;
  }

  switch (sub.name) {
    case 'init':
      final out = sub['out'] as String? ?? 'data\\pinyin_dict.json';
      stderr.writeln('正在下載並生成字典…');
      await initDictionary(outPath: out);
      stderr.writeln('完成：$out');
      exitCode = 0;
      return;
    default:
      stderr.writeln('未知子命令：${sub.name}');
      exitCode = 64;
      return;
  }
}

Future<PinyinDictionary> _loadDictionary(String? path) async {
  final envPath =
      Platform.environment['MANDARIN_RHYME_DICT'] ??
      Platform.environment['MANDARIN_RHYME_DICT_PATH'];
  final requested = (path == null || path.trim().isEmpty) ? null : path.trim();
  final fromEnv = (envPath == null || envPath.trim().isEmpty)
      ? null
      : envPath.trim();

  final candidatePaths = <String>[
    if (requested != null) requested,
    if (fromEnv != null) fromEnv,
    ..._defaultDictCandidates(),
  ];

  for (final p in candidatePaths) {
    try {
      if (!await File(p).exists()) continue;
      final commonPath = await _findCommonCharsPath();
      if (commonPath != null) {
        stderr.writeln('載入常用字表：$commonPath');
      }
      return await PinyinDictionary.fromJsonFile(
        p,
        commonCharsPath: commonPath,
      );
    } catch (e) {
      stderr.writeln('讀取字典失敗（$p），改用下一個候選：$e');
    }
  }

  if (requested != null || fromEnv != null) {
    stderr.writeln('找不到指定字典，改用內建最小字典');
  }
  return PinyinDictionary.builtInMinimal();
}

Future<String?> _findCommonCharsPath() async {
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  final cwd = Directory.current.path;
  final candidates = [
    '$cwd\\data\\common_chars.txt',
    '$cwd\\common_chars.txt',
    '$exeDir\\data\\common_chars.txt',
    '$exeDir\\common_chars.txt',
  ];
  for (final p in candidates) {
    if (await File(p).exists()) return p;
  }
  return null;
}

List<String> _defaultDictCandidates() {
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  final cwd = Directory.current.path;

  return [
    '$cwd\\data\\pinyin_dict.json',
    '$cwd\\pinyin_dict.json',
    '$exeDir\\data\\pinyin_dict.json',
    '$exeDir\\pinyin_dict.json',
  ];
}

RhymeOptions _options({required bool includeTone, bool broad = false}) {
  var g = RhymeGranularity.finalOnly;
  if (broad) {
    g = RhymeGranularity.broad;
  } else if (includeTone) {
    g = RhymeGranularity.finalAndTone;
  }
  return RhymeOptions(granularity: g);
}

Future<void> _cmdKey(RhymeEngine engine, ArgResults cmd) async {
  final text = cmd['text'] as String;
  final includeTone = cmd['tone'] == true;
  final broad = cmd['broad'] == true;
  final jsonOut = cmd['json'] == true;

  final analysis = engine.analyzeText(
    text,
    options: _options(includeTone: includeTone, broad: broad),
  );
  if (analysis == null) {
    stderr.writeln('找不到可分析的漢字（目前只看最後一個漢字）');
    exitCode = 2;
    return;
  }

  final payload = {
    'hanChar': analysis.hanChar,
    'pinyin': analysis.pinyin.toString(),
    'rhymeKey': analysis.rhymeKey,
  };

  if (jsonOut) {
    stdout.writeln(jsonEncode(payload));
    return;
  }

  stdout.writeln('字：${payload['hanChar']}');
  stdout.writeln('拼音：${payload['pinyin']}');
  stdout.writeln('押韻鍵：${payload['rhymeKey']}');
}

Future<void> _cmdRhyme(RhymeEngine engine, ArgResults cmd) async {
  final text = cmd['text'] as String?;
  final key = cmd['key'] as String?;
  final includeTone = cmd['tone'] == true;
  final broad = cmd['broad'] == true;
  final jsonOut = cmd['json'] == true;
  final limit = int.tryParse(cmd['limit'] as String? ?? '') ?? 50;
  final options = _options(includeTone: includeTone, broad: broad);

  // 如果指定了 text 且長度 > 1，進入矩陣模式
  if (key == null && text != null && text.trim().length > 1) {
    final matrix = engine.getRhymeMatrix(text, options: options, limit: limit);
    if (matrix.isEmpty) {
       stderr.writeln('找不到可分析的漢字');
       exitCode = 2;
       return;
    }
    
    // 分析原始字元以取得顯示用的資訊
    final analysisList = engine.analyzeString(text, options: options);
    
    if (jsonOut) {
      final result = <Map<String, dynamic>>[];
      for (var i = 0; i < matrix.length; i++) {
        final origin = i < analysisList.length ? analysisList[i] : null;
        result.add({
          'index': i,
          'origin': origin != null ? {
            'hanChar': origin.hanChar,
            'pinyin': origin.pinyin.toString(),
            'rhymeKey': origin.rhymeKey,
          } : null,
          'candidates': matrix[i].map((c) => {
            'hanChar': c.hanChar,
            'pinyin': c.pinyin.toString(),
          }).toList(growable: false),
        });
      }
      stdout.writeln(jsonEncode(result));
    } else {
      stdout.writeln('檢測到多字輸入，輸出押韻矩陣：');
      for (var i = 0; i < matrix.length; i++) {
        final origin = i < analysisList.length ? analysisList[i] : null;
        final charInfo = origin != null ? '${origin.hanChar} (${origin.rhymeKey})' : '第 ${i+1} 字';
        stdout.writeln('\n[$charInfo] 的押韻候選：');
        
        final cands = matrix[i];
        if (cands.isEmpty) {
          stdout.writeln('  (無)');
        } else {
          // 簡單排版
          final buffer = StringBuffer();
          for (final c in cands) {
             if (buffer.length > 60) {
               stdout.writeln('  $buffer');
               buffer.clear();
             }
             buffer.write('${c.hanChar} ');
          }
          if (buffer.isNotEmpty) stdout.writeln('  $buffer');
        }
      }
    }
    return;
  }

  String? rhymeKey = key?.trim();
  RhymeAnalysis? analysis;

  if (rhymeKey == null || rhymeKey.isEmpty) {
    if (text == null || text.trim().isEmpty) {
      stderr.writeln('請提供 --text 或 --key');
      exitCode = 64;
      return;
    }
    analysis = engine.analyzeText(
      text,
      options: options,
    );
    if (analysis == null) {
      stderr.writeln('找不到可分析的漢字（目前只看最後一個漢字）');
      exitCode = 2;
      return;
    }
    rhymeKey = analysis.rhymeKey;
  }

  final candidates = engine.candidatesForRhymeKey(
    rhymeKey,
    options: options,
    limit: limit.clamp(1, 500),
  );

  final payload = {
    if (analysis != null)
      'fromText': {
        'hanChar': analysis.hanChar,
        'pinyin': analysis.pinyin.toString(),
      },
    'rhymeKey': rhymeKey,
    'count': candidates.length,
    'candidates': candidates
        .map((c) => {'hanChar': c.hanChar, 'pinyin': c.pinyin.toString()})
        .toList(growable: false),
  };

  if (jsonOut) {
    stdout.writeln(jsonEncode(payload));
    return;
  }

  if (analysis != null) {
    stdout.writeln('來源：${analysis.hanChar}（${analysis.pinyin}）');
  }
  stdout.writeln('押韻鍵：$rhymeKey');
  for (final c in candidates) {
    stdout.writeln('${c.hanChar}\t${c.pinyin}');
  }
}

Future<void> _cmdCheck(RhymeEngine engine, ArgResults cmd) async {
  final a = cmd['a'] as String;
  final b = cmd['b'] as String;
  final includeTone = cmd['tone'] == true;
  final broad = cmd['broad'] == true;
  final jsonOut = cmd['json'] == true;

  final options = _options(includeTone: includeTone, broad: broad);
  
  // 使用 analyzeString 支援多字比較
  final listA = engine.analyzeString(a, options: options);
  final listB = engine.analyzeString(b, options: options);

  if (listA.isEmpty || listB.isEmpty) {
    stderr.writeln('找不到可分析的漢字');
    exitCode = 2;
    return;
  }

  // 從後面往前比
  final minLen = listA.length < listB.length ? listA.length : listB.length;
  final matches = <Map<String, dynamic>>[];
  var allMatch = true;

  for (var i = 0; i < minLen; i++) {
    final charA = listA[listA.length - 1 - i];
    final charB = listB[listB.length - 1 - i];
    final isMatch = charA.rhymeKey == charB.rhymeKey;
    if (!isMatch) allMatch = false;
    
    matches.add({
      'position': -(i + 1),
      'match': isMatch,
      'a': {'char': charA.hanChar, 'key': charA.rhymeKey},
      'b': {'char': charB.hanChar, 'key': charB.rhymeKey},
    });
  }

  if (jsonOut) {
    stdout.writeln(jsonEncode({
      'allMatch': allMatch,
      'checkCount': minLen,
      'details': matches,
    }));
    return;
  }

  if (minLen > 1) {
    stdout.writeln(allMatch ? '雙押/多押成功！' : '部分押韻或不押韻');
    stdout.writeln('比較最後 $minLen 個字：');
    for (final m in matches) {
      final pos = m['position'];
      final isM = m['match'] as bool;
      final aa = m['a'];
      final bb = m['b'];
      final icon = isM ? '✅' : '❌';
      stdout.writeln('$icon 倒數第${-pos}字：${aa['char']}(${aa['key']}) vs ${bb['char']}(${bb['key']})');
    }
  } else {
    // 單字相容輸出
    final aa = listA.last;
    final bb = listB.last;
    final rhymes = aa.rhymeKey == bb.rhymeKey;
    stdout.writeln(rhymes ? '有押韻' : '不押韻');
    stdout.writeln('A：${aa.hanChar}（${aa.pinyin}）=> ${aa.rhymeKey}');
    stdout.writeln('B：${bb.hanChar}（${bb.pinyin}）=> ${bb.rhymeKey}');
  }
}

void _printUsage(ArgParser parser) {
  stderr.writeln('國語押韻工具（離線 CLI + MCP）');
  stderr.writeln('');
  stderr.writeln('用法：');
  stderr.writeln('  mandarin_rhyme_tool <command> [options]');
  stderr.writeln('');
  stderr.writeln('全域選項：');
  stderr.writeln(parser.usage);
  stderr.writeln('');
  stderr.writeln('命令：');
  stderr.writeln('  key    取押韻鍵（最後一字）');
  stderr.writeln('  rhyme  找押韻候選字');
  stderr.writeln('  check  檢查兩句是否押韻');
  stderr.writeln('  dict   下載並生成離線拼音字典');
  stderr.writeln('  mcp    以 MCP stdio 伺服器模式執行');
}
