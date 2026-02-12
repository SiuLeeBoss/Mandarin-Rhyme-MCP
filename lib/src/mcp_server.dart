import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'rhyme_engine.dart';
import 'rhyme_options.dart';

Future<void> runMcpServer({required RhymeEngine engine}) async {
  final input = stdin.transform(utf8.decoder).transform(const LineSplitter());
  final output = stdout;

  Map<String, Object?> serverCapabilities() {
    return {'tools': {}};
  }

  Map<String, Object?> toolRhymeKey() {
    return {
      'name': 'rhyme_key',
      'description': '取得文字最後一個漢字的押韻鍵（韻母，選擇性包含聲調）',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'text': {'type': 'string'},
          'includeTone': {'type': 'boolean', 'default': false},
          'broad': {
            'type': 'boolean',
            'default': false,
            'description': '寬式押韻（十三轍）',
          },
        },
        'required': ['text'],
      },
    };
  }

  Map<String, Object?> toolRhymeCandidates() {
    return {
      'name': 'rhyme_candidates',
      'description': '用押韻鍵找可押韻的候選漢字（回傳含拼音）',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'rhymeKey': {'type': 'string'},
          'includeTone': {'type': 'boolean', 'default': false},
          'broad': {
            'type': 'boolean',
            'default': false,
            'description': '寬式押韻（十三轍）',
          },
          'limit': {
            'type': 'integer',
            'default': 50,
            'minimum': 1,
            'maximum': 500,
          },
        },
        'required': ['rhymeKey'],
      },
    };
  }

  Map<String, Object?> toolCheckRhyme() {
    return {
      'name': 'check_rhyme',
      'description': '檢查兩段文字是否押韻（支援多字雙押/多押）',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'a': {'type': 'string'},
          'b': {'type': 'string'},
          'includeTone': {'type': 'boolean', 'default': false},
          'broad': {
            'type': 'boolean',
            'default': false,
            'description': '寬式押韻（十三轍）',
          },
        },
        'required': ['a', 'b'],
      },
    };
  }

  Map<String, Object?> toolRhymeMatrix() {
    return {
      'name': 'rhyme_matrix',
      'description': '分析多字詞彙，回傳每一位置的押韻候選字（雙押/多押輔助）',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'text': {'type': 'string'},
          'includeTone': {'type': 'boolean', 'default': false},
          'broad': {
            'type': 'boolean',
            'default': false,
            'description': '寬式押韻（十三轍）',
          },
          'limit': {
            'type': 'integer',
            'default': 50,
            'minimum': 1,
            'maximum': 500,
          },
        },
        'required': ['text'],
      },
    };
  }

  RhymeOptions _getOptions(Map<String, Object?> args) {
    final includeTone = args['includeTone'] == true;
    final broad = args['broad'] == true;
    return RhymeOptions(
      granularity: broad
          ? RhymeGranularity.broad
          : includeTone
          ? RhymeGranularity.finalAndTone
          : RhymeGranularity.finalOnly,
    );
  }

  Future<Map<String, Object?>> handleToolsCall(
    Map<String, Object?> params,
  ) async {
    final name = params['name'];
    final args = params['arguments'];
    if (name is! String) {
      return _toolError('Missing tool name');
    }
    final arguments = args is Map<String, Object?> ? args : <String, Object?>{};

    switch (name) {
      case 'rhyme_key':
        final text = arguments['text'];
        if (text is! String) return _toolError('text must be a string');

        final analysis = engine.analyzeText(
          text,
          options: _getOptions(arguments),
        );
        if (analysis == null) {
          return _toolError('No analyzable Han character found');
        }
        return {
          'content': [
            {
              'type': 'text',
              'text': jsonEncode({
                'hanChar': analysis.hanChar,
                'pinyin': analysis.pinyin.toString(),
                'rhymeKey': analysis.rhymeKey,
              }),
            },
          ],
          'isError': false,
        };

      case 'rhyme_candidates':
        final rhymeKey = arguments['rhymeKey'];
        if (rhymeKey is! String || rhymeKey.trim().isEmpty) {
          return _toolError('rhymeKey must be a non-empty string');
        }
        final limit = (arguments['limit'] is num)
            ? (arguments['limit'] as num).toInt()
            : 50;
        final safeLimit = limit.clamp(1, 500);

        final candidates = engine.candidatesForRhymeKey(
          rhymeKey.trim(),
          options: _getOptions(arguments),
          limit: safeLimit,
        );
        final payload = candidates
            .map((c) => {'hanChar': c.hanChar, 'pinyin': c.pinyin.toString()})
            .toList(growable: false);
        return {
          'content': [
            {
              'type': 'text',
              'text': jsonEncode({
                'rhymeKey': rhymeKey.trim(),
                'count': payload.length,
                'candidates': payload,
              }),
            },
          ],
          'isError': false,
        };

      case 'rhyme_matrix':
        final text = arguments['text'];
        if (text is! String || text.trim().isEmpty) {
          return _toolError('text must be a non-empty string');
        }
        final limit = (arguments['limit'] is num)
            ? (arguments['limit'] as num).toInt()
            : 50;
        final safeLimit = limit.clamp(1, 500);
        final options = _getOptions(arguments);

        final matrix = engine.getRhymeMatrix(
          text,
          options: options,
          limit: safeLimit,
        );
        final analysisList = engine.analyzeString(text, options: options);

        final result = <Map<String, dynamic>>[];
        for (var i = 0; i < matrix.length; i++) {
          final origin = i < analysisList.length ? analysisList[i] : null;
          result.add({
            'index': i,
            'origin': origin != null
                ? {
                    'hanChar': origin.hanChar,
                    'pinyin': origin.pinyin.toString(),
                    'rhymeKey': origin.rhymeKey,
                  }
                : null,
            'candidates': matrix[i]
                .map(
                  (c) => {'hanChar': c.hanChar, 'pinyin': c.pinyin.toString()},
                )
                .toList(growable: false),
          });
        }

        return {
          'content': [
            {
              'type': 'text',
              'text': jsonEncode({'text': text, 'matrix': result}),
            },
          ],
          'isError': false,
        };

      case 'check_rhyme':
        final a = arguments['a'];
        final b = arguments['b'];
        if (a is! String || b is! String) {
          return _toolError('a and b must be strings');
        }

        final options = _getOptions(arguments);
        final listA = engine.analyzeString(a, options: options);
        final listB = engine.analyzeString(b, options: options);

        if (listA.isEmpty || listB.isEmpty) {
          return _toolError('No analyzable Han character found in a or b');
        }

        final minLen = listA.length < listB.length
            ? listA.length
            : listB.length;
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

        return {
          'content': [
            {
              'type': 'text',
              'text': jsonEncode({
                'allMatch': allMatch,
                'checkCount': minLen,
                'details': matches,
              }),
            },
          ],
          'isError': false,
        };
    }

    return _toolError('Tool not found: $name');
  }

  await for (final line in input) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;

    Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (e) {
      _writeJson(
        output,
        _jsonRpcError(null, -32700, 'Parse error', e.toString()),
      );
      continue;
    }

    if (decoded is! Map<String, Object?>) {
      _writeJson(
        output,
        _jsonRpcError(null, -32600, 'Invalid Request', 'Expected JSON object'),
      );
      continue;
    }

    final method = decoded['method'];
    final id = decoded['id'];

    if (method is! String) {
      if (id != null) {
        _writeJson(
          output,
          _jsonRpcError(id, -32600, 'Invalid Request', 'Missing method'),
        );
      }
      continue;
    }

    final params = decoded['params'];
    final p = params is Map<String, Object?> ? params : <String, Object?>{};

    FutureOr<Map<String, Object?>>? result;
    switch (method) {
      case 'initialize':
        result = {
          'protocolVersion': (p['protocolVersion'] is String)
              ? p['protocolVersion']
              : '2025-06-18',
          'serverInfo': {'name': 'mandarin-rhyme-tool', 'version': '0.1.0'},
          'capabilities': serverCapabilities(),
        };
        break;

      case 'initialized':
        continue;

      case 'shutdown':
        result = <String, Object?>{};
        break;

      case 'exit':
        exit(0);

      case 'tools/list':
        result = {
          'tools': [
            toolRhymeKey(),
            toolRhymeCandidates(),
            toolCheckRhyme(),
            toolRhymeMatrix(),
          ],
        };
        break;

      case 'tools/call':
        result = await handleToolsCall(p);
        break;

      default:
        if (id != null) {
          _writeJson(
            output,
            _jsonRpcError(id, -32601, 'Method not found', method),
          );
        }
        continue;
    }

    if (id == null) {
      continue;
    }
    _writeJson(output, {'jsonrpc': '2.0', 'id': id, 'result': result});
  }
}

Map<String, Object?> _toolError(String message) {
  return {
    'content': [
      {'type': 'text', 'text': message},
    ],
    'isError': true,
  };
}

Map<String, Object?> _jsonRpcError(
  Object? id,
  int code,
  String message,
  Object? data,
) {
  final m = <String, Object?>{
    'jsonrpc': '2.0',
    'error': {'code': code, 'message': message},
  };
  if (id != null) m['id'] = id;
  if (data != null) {
    (m['error'] as Map<String, Object?>)['data'] = data;
  }
  return m;
}

void _writeJson(IOSink output, Map<String, Object?> obj) {
  output.writeln(jsonEncode(obj));
}
