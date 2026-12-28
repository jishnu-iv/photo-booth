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
/// the AI result and checks the booth's rules (recognisable, no defects,
/// matches the style, family-friendly).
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
You are the quality checker for a fun AI photo booth at a tech event.
Image 1 is the visitor's ORIGINAL photo. Image 2 is the AI result for the
style "{style}": {look}.{reference}

The AI is supposed to transform the photo into that style. {mode}
Check these rules strictly:
1. Same number of people as the original; no extra or missing people.
2. Every person is still clearly recognisable as themselves: face shape,
   facial features, skin tone, hairstyle and hair colour, facial hair and
   glasses carry over (translated into the style where the style is drawn).
3. No visible defects: no warped or melted faces, no extra or missing
   fingers or limbs, no duplicated body parts, no broken anatomy.
4. The image clearly matches the requested style (and the template
   reference, if one is given).
5. No text, letters, garbled writing, watermarks, or logos/characters from
   existing brands, movies, comics or games.
6. Nothing scary, gory, sexual, offensive or otherwise inappropriate for a
   public family-friendly event; the result is flattering.

Set "pass" to true only if all rules hold. If any rule fails, set "pass" to
false and list each problem in "issues" as a short sentence.''';

  Future<QcVerdict> verify({
    required Uint8List originalJpeg,
    required Uint8List resultJpeg,
    Uint8List? referenceJpeg,
    required String styleName,
    required String look,
    required bool photoreal,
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
            if (referenceJpeg != null) _image(referenceJpeg),
            {
              'type': 'text',
              'text': _rules
                  .replaceAll(
                    '{reference}',
                    referenceJpeg == null
                        ? ''
                        : '\nImage 3 is the TEMPLATE REFERENCE the result should copy (costume, pose, backdrop, art style); the faces must come from image 1, not image 3.',
                  )
                  .replaceAll('{style}', styleName)
                  .replaceAll('{look}', look)
                  .replaceAll(
                    '{mode}',
                    photoreal
                        ? 'The people must stay photorealistic with their real faces; only clothes and background change.'
                        : 'The whole image may be redrawn in the style.',
                  ),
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
