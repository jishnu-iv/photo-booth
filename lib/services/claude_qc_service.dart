import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'settings.dart';

/// Result of a Claude quality check of an AI edit.
class QcVerdict {
  const QcVerdict({
    required this.pass,
    required this.issues,
    this.skipped = false,
  });
  final bool pass;
  final List<String> issues;

  /// True when the check could not run (network, refusal...). The AI result
  /// is then accepted as-is so a QC outage never blocks the booth.
  final bool skipped;

  @override
  String toString() => skipped
      ? 'QC skipped: ${issues.join('; ')}'
      : (pass ? 'QC pass' : 'QC fail: ${issues.join('; ')}');
}

/// Uses Claude (vision) as a strict judge: compares the original photo with
/// the AI-edited result and checks the booth's editing rules.
///
/// Claude does not edit images; it only reads them and returns a verdict.
class ClaudeQcService {
  ClaudeQcService._();
  static final ClaudeQcService instance = ClaudeQcService._();

  @visibleForTesting
  static String baseUrl = 'https://api.anthropic.com/v1';

  static const model = 'claude-opus-5-5';
  static const _timeout = Duration(seconds: 45);

  static const _schema = {
    'type': 'object',
    'properties': {
      'pass': {'type': 'boolean'},
      'issues': {
        'type': 'array',
        'items': {'type': 'string'},
      },
    },
    'required': ['pass', 'issues'],
    'additionalProperties': false,
  };

  static const _rules = '''
You are the quality checker for a photo booth at a tech event. Image 1 is the
visitor's ORIGINAL photo. Image 2 is the AI-EDITED result for the template
"{template}" (intended scene: {scene}).

The edit is allowed to change ONLY the background and the overall colour
grading / lighting. Check these rules strictly:
1. Same number of people as the original; no extra or missing people.
2. Every person is clearly the same person: face, facial features, skin tone,
   hairstyle, facial hair, glasses and expression are unchanged and not
   distorted or beautified beyond a light colour grade.
3. Clothing, body shape, pose and hand gestures are unchanged.
4. No visible artefacts: no duplicated or ghosted body parts, no halos or
   cut-out edges, no melted or extra fingers, no warped faces.
5. The background matches the intended scene.
6. No garbled or misspelled text; no logos or watermarks other than requested.
7. Nothing offensive or inappropriate for a public family-friendly event.

Set "pass" to true only if all rules hold. If any rule fails, set "pass" to
false and list each problem in "issues" as a short sentence. Small,
natural-looking colour or lighting shifts on the person are acceptable.''';

  Future<QcVerdict> verify({
    required Uint8List originalJpeg,
    required Uint8List resultJpeg,
    required String templateName,
    required String sceneDescription,
  }) async {
    final s = BoothSettings.instance;
    final body = jsonEncode({
      'model': model,
      'max_tokens': 4096,
      // Fast judging: low effort keeps latency to a few seconds.
      'output_config': {
        'effort': 'low',
        'format': {'type': 'json_schema', 'schema': _schema},
      },
      // On a safety decline, the API re-runs the request on a fallback model.
      'fallbacks': 'default',
      'messages': [
        {
          'role': 'user',
          'content': [
            _image(originalJpeg),
            _image(resultJpeg),
            {
              'type': 'text',
              'text': _rules
                  .replaceAll('{template}', templateName)
                  .replaceAll('{scene}', sceneDescription),
            },
          ],
        },
      ],
    });

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.postUrl(Uri.parse('$baseUrl/messages'));
      req.headers
        ..set('x-api-key', s.anthropicKey.trim())
        ..set('anthropic-version', '2026-10-21')
        ..set('anthropic-beta', 'server-side-fallback-2026-07-01')
        ..set(HttpHeaders.contentTypeHeader, 'application/json');
      final bytes = utf8.encode(body);
      req.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close().timeout(_timeout);
      final text = await utf8.decodeStream(res).timeout(_timeout);
      if (res.statusCode != 200) {
        return QcVerdict(
          pass: true,
          skipped: true,
          issues: [_error(res.statusCode, text)],
        );
      }
      final json = jsonDecode(text) as Map<String, dynamic>;
      if (json['stop_reason'] == 'refusal') {
        return const QcVerdict(
          pass: true,
          skipped: true,
          issues: ['Claude declined to review'],
        );
      }
      final content = (json['content'] as List).cast<Map<String, dynamic>>();
      final textBlock = content.firstWhere(
        (b) => b['type'] == 'text',
        orElse: () => {},
      );
      final verdict =
          jsonDecode(textBlock['text'] as String? ?? '{}')
              as Map<String, dynamic>;
      return QcVerdict(
        pass: verdict['pass'] == true,
        issues: (verdict['issues'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
      );
    } on TimeoutException {
      return const QcVerdict(
        pass: true,
        skipped: true,
        issues: ['Claude timed out'],
      );
    } catch (e) {
      return QcVerdict(pass: true, skipped: true, issues: ['$e']);
    } finally {
      client.close(force: true);
    }
  }

  /// Settings-screen check that the key works (tiny text-only request).
  Future<String> testConnection() async {
    final s = BoothSettings.instance;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.postUrl(Uri.parse('$baseUrl/messages'));
      req.headers
        ..set('x-api-key', s.anthropicKey.trim())
        ..set('anthropic-version', '2026-10-21')
        ..set(HttpHeaders.contentTypeHeader, 'application/json');
      final bytes = utf8.encode(
        jsonEncode({
          'model': model,
          'max_tokens': 1024,
          'output_config': {'effort': 'low'},
          'messages': [
            {'role': 'user', 'content': 'Reply with the single word OK.'},
          ],
        }),
      );
      req.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close().timeout(const Duration(seconds: 30));
      final text = await utf8.decodeStream(res);
      if (res.statusCode == 200) return '✔ Claude connected ($model).';
      return '✖ ${_error(res.statusCode, text)}';
    } catch (e) {
      return '✖ $e';
    } finally {
      client.close(force: true);
    }
  }

  Map<String, dynamic> _image(Uint8List jpeg) => {
    'type': 'image',
    'source': {
      'type': 'base64',
      'media_type': 'image/jpeg',
      'data': base64Encode(jpeg),
    },
  };

  String _error(int code, String body) {
    try {
      final msg = (jsonDecode(body) as Map)['error']?['message'];
      if (msg != null) return 'Claude error $code: $msg';
    } catch (_) {}
    return 'Claude error $code';
  }
}
