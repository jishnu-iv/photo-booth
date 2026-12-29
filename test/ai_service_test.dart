import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart' show Rect;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:merge_ai/services/ai_service.dart';
import 'package:merge_ai/services/claude_qc_service.dart';
import 'package:merge_ai/services/face_crop.dart';
import 'package:merge_ai/services/settings.dart';
import 'package:merge_ai/services/share_server.dart';
import 'package:merge_ai/styles/ai_styles.dart';
import 'package:merge_ai/styles/style_refs.dart';

/// Full AI pipeline against local mocks of Gemini (Interactions API), OpenAI
/// images/edits and the Claude Messages API: request format, response
/// parsing, provider fallback, quality check with regeneration, framing,
/// files on disk.
void main() {
  late HttpServer gemini;
  late HttpServer openai;
  late HttpServer claude;
  late HttpServer cloudflare;
  final cfRequests = <Map<String, String>>[];
  final cfImages = <List<List<int>>>[]; // raw input images per request
  final cfOutputs = <List<int>>[]; // image bytes returned per request
  var cfFailFirst = false;
  late Directory tmp;
  final geminiRequests = <Map<String, dynamic>>[];
  final openaiRequests = <Map<String, String>>[];
  final claudeRequests = <Map<String, dynamic>>[];
  var geminiMode = 'ok'; // ok | text | 500
  String? geminiSecondMode; // overrides the mode for the 2nd request
  var openaiMode = 'stream'; // stream | json | error
  var claudeVerdicts = <bool>[]; // consumed in order; empty = 500 error

  String jpegB64(int r, int g, int b, {int w = 768, int h = 1024}) =>
      base64Encode(
        img.encodeJpg(
          img.Image(width: w, height: h)..clear(img.ColorRgb8(r, g, b)),
        ),
      );

  final kStyle = kAiStyles.firstWhere((s) => s.id == 'animated_feature');
  final kOutfit = kAiStyles.firstWhere((s) => s.photoreal);

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('booth_test');
    ShareServer.instance.photosDir = tmp;
    BoothSettings.instance
      ..geminiModel = 'gemini-nano-banana-3'
      ..geminiImageSize = '1K'
      ..aiModel = 'gpt-image-2.6-flare'
      ..aiQuality = 'medium';

    gemini = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    AiService.geminiBaseUrl = 'http://127.0.0.1:${gemini.port}/v1beta';
    gemini.listen((req) async {
      final body =
          jsonDecode(await utf8.decodeStream(req)) as Map<String, dynamic>;
      body['_path'] = req.uri.path;
      body['_headers'] = {
        'x-goog-api-key': req.headers.value('x-goog-api-key'),
        'api-revision': req.headers.value('api-revision'),
      };
      geminiRequests.add(body);
      final res = req.response..headers.contentType = ContentType.json;
      final mode = geminiRequests.length == 2 && geminiSecondMode != null
          ? geminiSecondMode!
          : geminiMode;
      if (mode == 'free') {
        res.statusCode = 429;
        res.write(
          jsonEncode({
            'error': {
              'message':
                  'Rate limit exceeded for model gemini-nano-banana-3 (limit: 0 input tokens per minute on Free Tier).',
              'code': 'too_many_requests',
            },
          }),
        );
      } else if (mode == '500') {
        res.statusCode = 500;
        res.write(
          jsonEncode({
            'error': {
              'code': 500,
              'message': 'Internal error',
              'status': 'INTERNAL',
            },
          }),
        );
      } else if (mode == 'text') {
        res.write(
          jsonEncode({
            'steps': [
              {
                'type': 'model_output',
                'content': [
                  {'type': 'text', 'text': 'I can not edit this image.'},
                ],
              },
            ],
          }),
        );
      } else {
        // A draft image in a thought step (red) and the final one (blue).
        res.write(
          jsonEncode({
            'id': 'int_123',
            'steps': [
              {
                'type': 'thought',
                'summary': [
                  {
                    'type': 'image',
                    'mime_type': 'image/jpeg',
                    'data': jpegB64(255, 0, 0),
                  },
                ],
              },
              {
                'type': 'model_output',
                'content': [
                  {'type': 'text', 'text': 'Here you go!'},
                  {
                    'type': 'image',
                    'mime_type': 'image/jpeg',
                    'data': jpegB64(0, 0, 255),
                  },
                ],
              },
            ],
          }),
        );
      }
      await res.close();
    });

    openai = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    AiService.baseUrl = 'http://127.0.0.1:${openai.port}/v1';
    openai.listen((req) async {
      final body = await req.fold<List<int>>([], (a, b) => a..addAll(b));
      final text = latin1.decode(body);
      final fields = <String, String>{};
      for (final m in RegExp(
        r'name="([^"]+)"(?:; filename="[^"]*")?\r\n(?:Content-Type: [^\r]+\r\n)?\r\n',
      ).allMatches(text)) {
        final start = m.end;
        final end = text.indexOf('\r\n--', start);
        final name = m.group(1)!;
        fields[name] = name.startsWith('image')
            ? '<${end - start} bytes>'
            : utf8.decode(latin1.encode(text.substring(start, end)));
      }
      fields['image_count'] =
          '${RegExp(r'name="image(\[\])?"').allMatches(text).length}';
      fields['auth'] = req.headers.value('authorization') ?? '';
      openaiRequests.add(fields);

      final res = req.response;
      final b64 = jpegB64(0, 255, 0, w: 1024, h: 1536);
      if (openaiMode == 'error') {
        res.statusCode = 400;
        res.write(
          jsonEncode({
            'error': {'message': 'Invalid model'},
          }),
        );
      } else if (openaiMode == 'json') {
        res.headers.contentType = ContentType.json;
        res.write(
          jsonEncode({
            'data': [
              {'b64_json': b64},
            ],
          }),
        );
      } else {
        res.headers.contentType = ContentType('text', 'event-stream');
        for (final type in [
          'image_edit.partial_image',
          'image_edit.partial_image',
          'image_edit.completed',
        ]) {
          res.write(
            'event: $type\ndata: ${jsonEncode({'type': type, 'b64_json': b64})}\n\n',
          );
          await res.flush();
        }
      }
      await res.close();
    });

    cloudflare = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    AiService.cloudflareBaseUrl =
        'http://127.0.0.1:${cloudflare.port}/client/v4';
    cloudflare.listen((req) async {
      final body = await req.fold<List<int>>([], (a, b) => a..addAll(b));
      final text = latin1.decode(body);
      final fields = <String, String>{'_path': req.uri.path};
      final images = <List<int>>[];
      for (final m in RegExp(
        r'name="([^"]+)"(?:; filename="[^"]*")?\r\n(?:Content-Type: [^\r]+\r\n)?\r\n',
      ).allMatches(text)) {
        final start = m.end;
        final end = text.indexOf('\r\n--', start);
        final name = m.group(1)!;
        if (name.startsWith('input_image')) {
          images.add(latin1.encode(text.substring(start, end)));
        }
        fields[name] = name.startsWith('input_image')
            ? '<${end - start} bytes>'
            : utf8.decode(latin1.encode(text.substring(start, end)));
      }
      fields['auth'] = req.headers.value('authorization') ?? '';
      cfRequests.add(fields);
      cfImages.add(images);
      final res = req.response..headers.contentType = ContentType.json;
      if (cfFailFirst && cfRequests.length == 1) {
        res.statusCode = 400; // Cloudflare's occasional bare 400
        await res.close();
        return;
      }
      final out = jpegB64(255, 0, 255 - cfRequests.length);
      cfOutputs.add(base64Decode(out));
      res.write(
        jsonEncode({
          'result': {'image': out},
          'success': true,
          'errors': [],
        }),
      );
      await res.close();
    });

    claude = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    ClaudeQcService.baseUrl = 'http://127.0.0.1:${claude.port}/v1';
    claude.listen((req) async {
      final body =
          jsonDecode(await utf8.decodeStream(req)) as Map<String, dynamic>;
      body['_headers'] = {
        'x-api-key': req.headers.value('x-api-key'),
        'anthropic-version': req.headers.value('anthropic-version'),
      };
      claudeRequests.add(body);
      final res = req.response..headers.contentType = ContentType.json;
      if (claudeVerdicts.isEmpty) {
        res.statusCode = 500;
        res.write(
          jsonEncode({
            'error': {'message': 'overloaded'},
          }),
        );
      } else {
        final pass = claudeVerdicts.removeAt(0);
        res.write(
          jsonEncode({
            'stop_reason': 'end_turn',
            'content': [
              {'type': 'thinking', 'thinking': ''},
              {
                'type': 'text',
                'text': jsonEncode({
                  'pass': pass,
                  'issues': pass ? [] : ['Face is not recognisable'],
                }),
              },
            ],
          }),
        );
      }
      await res.close();
    });
  });

  tearDownAll(() async {
    await gemini.close(force: true);
    await openai.close(force: true);
    await claude.close(force: true);
    await cloudflare.close(force: true);
    await tmp.delete(recursive: true);
  });

  setUp(() {
    geminiRequests.clear();
    openaiRequests.clear();
    claudeRequests.clear();
    cfRequests.clear();
    cfImages.clear();
    cfOutputs.clear();
    cfFailFirst = false;
    geminiMode = 'ok';
    geminiSecondMode = null;
    AiService.faceDetector = (_) async => FaceResult.unknown;
    openaiMode = 'stream';
    claudeVerdicts = [];
    BoothSettings.instance
      ..aiProvider = 'gemini'
      ..geminiKey = 'g-test'
      ..openAiKey = ''
      ..cfAccountId = ''
      ..cfToken = ''
      ..anthropicKey = ''
      ..aiQualityCheck = true;
  });

  /// Original photo: solid grey, 1080x1440 (3:4).
  Future<File> photo() async {
    final f = File(
      '${tmp.path}/in_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await f.writeAsBytes(
      img.encodeJpg(
        img.Image(width: 1080, height: 1440)
          ..clear(img.ColorRgb8(128, 128, 128)),
      ),
    );
    return f;
  }

  Future<AiJob> runJob(WidgetTester tester, String id, {AiStyle? style}) async {
    late AiJob job;
    // flutter_test fakes HttpClient (always 400); use real sockets here.
    await tester.runAsync(
      () => HttpOverrides.runWithHttpOverrides(() async {
        job = AiService.instance.start(id, await photo(), style ?? kStyle);
        final done = Completer<void>();
        void check() {
          if (job.status == AiStatus.done || job.status == AiStatus.failed) {
            if (!done.isCompleted) done.complete();
          }
        }

        job.addListener(check);
        check();
        await done.future.timeout(const Duration(seconds: 60));
      }, _RealHttp()),
    );
    return job;
  }

  testWidgets(
    'Gemini: request format, final image (not the draft), framed file',
    (tester) async {
      final job = await runJob(tester, 'gem1');
      expect(job.error, isNull);
      expect(job.status, AiStatus.done);
      expect(job.provider, 'gemini');

      final req = geminiRequests.single;
      expect(req['_path'], '/v1beta/interactions');
      expect((req['_headers'] as Map)['x-goog-api-key'], 'g-test');
      expect(
        (req['_headers'] as Map)['api-revision'],
        AiService.geminiApiRevision,
      );
      expect(req['model'], 'gemini-nano-banana-3');
      final input = req['input'] as List;
      expect(input[0]['type'], 'text');
      expect(input[0]['text'], contains('STYLE: Animated Feature'));
      expect(input[0]['text'], contains('RECOGNISABLE'));
      expect(input[1]['type'], 'image');
      expect(input[1]['mime_type'], 'image/jpeg');
      final sent = img.decodeJpg(base64Decode(input[1]['data'] as String))!;
      expect(sent.width / sent.height, closeTo(3 / 4, 0.01));
      expect(req['response_format'], {
        'type': 'image',
        'mime_type': 'image/jpeg',
        'aspect_ratio': '3:4',
        'image_size': '1K',
      });

      // The saved AI image is the final (blue) one, not the thought draft.
      final ai = img.decodeJpg(
        File('${tmp.path}/gem1_ai.jpg').readAsBytesSync(),
      )!;
      final p = ai.getPixel(100, 100);
      expect(p.b, greaterThan(180));
      expect(p.r, lessThan(80));

      final framed = img.decodePng(
        ShareServer.instance.framedFile('gem1').readAsBytesSync(),
      )!;
      expect(framed.width, 1080);
      expect(
        framed.height,
        greaterThan(1080 * 4 / 3),
        reason: 'photo + banner',
      );
      expect(ShareServer.instance.aiPendingFile('gem1').existsSync(), isFalse);
    },
  );

  testWidgets('Gemini refusal (no image) fails with the reason', (
    tester,
  ) async {
    geminiMode = 'text';
    final job = await runJob(tester, 'gem2');
    expect(job.status, AiStatus.failed);
    expect(job.error, contains('can not edit this image'));
    expect(geminiRequests.length, 1, reason: 'a refusal is not retried');
    expect(ShareServer.instance.aiErrorFile('gem2').existsSync(), isTrue);
  });

  testWidgets('free-tier Gemini key: clear error, no pointless retry', (
    tester,
  ) async {
    geminiMode = 'free';
    final job = await runJob(tester, 'free1');
    expect(job.status, AiStatus.failed);
    expect(job.error, contains('Enable billing'));
    expect(geminiRequests.length, 1);
  });

  testWidgets('Gemini server error: retried once, then OpenAI backup is used', (
    tester,
  ) async {
    geminiMode = '500';
    openaiMode = 'json';
    BoothSettings.instance.openAiKey = 'sk-test';
    final job = await runJob(tester, 'fb1');
    expect(job.status, AiStatus.done);
    expect(job.provider, 'openai');
    expect(geminiRequests.length, 2);
    expect(openaiRequests.length, 1);
  });

  testWidgets('OpenAI: streamed partials; outfit styles keep real faces', (
    tester,
  ) async {
    BoothSettings.instance
      ..aiProvider = 'openai'
      ..openAiKey = 'sk-test';
    final job = await runJob(tester, 'oa1', style: kOutfit);
    expect(job.error, isNull);
    expect(job.status, AiStatus.done);
    expect(job.provider, 'openai');
    expect(job.partials, 2);
    expect(geminiRequests, isEmpty);
    final req = openaiRequests.single;
    expect(req['auth'], 'Bearer sk-test');
    expect(req['size'], '1024x1536');
    expect(req['stream'], 'true');
    expect(req.containsKey('mask'), isFalse);
    expect(req['prompt'], contains('KEEP EVERY PERSON REAL'));
    expect(req['prompt'], contains(kOutfit.name));
  });

  testWidgets('Cloudflare FLUX: multipart request, image from result', (
    tester,
  ) async {
    BoothSettings.instance
      ..aiProvider = 'cloudflare'
      ..cfAccountId = 'acc123'
      ..cfToken = 'cf-test';
    final job = await runJob(tester, 'cf1');
    expect(job.status, AiStatus.done, reason: job.error);
    expect(job.provider, 'cloudflare');
    final req = cfRequests.single;
    expect(
      req['_path'],
      '/client/v4/accounts/acc123/ai/run/@cf/black-forest-labs/flux-2-klein-4b',
    );
    expect(req['auth'], 'Bearer cf-test');
    expect(req['width'], '768');
    expect(req['height'], '1024');
    expect(req['input_image_0'], startsWith('<'));
    expect(req.containsKey('input_image_1'), isFalse, reason: 'no template');
    expect(req['prompt'], contains('STYLE: Animated Feature'));
    final ai = img.decodeJpg(File('${tmp.path}/cf1_ai.jpg').readAsBytesSync())!;
    expect(ai.getPixel(10, 10).g, lessThan(60), reason: 'magenta mock image');
  });

  testWidgets('a bare Cloudflare 400 is retried once', (tester) async {
    BoothSettings.instance
      ..aiProvider = 'cloudflare'
      ..cfAccountId = 'acc123'
      ..cfToken = 'cf-test';
    cfFailFirst = true;
    final job = await runJob(tester, 'cf3');
    expect(job.status, AiStatus.done, reason: job.error);
    expect(cfRequests.length, 2);
  });

  testWidgets('Gemini free tier falls back to Cloudflare', (tester) async {
    geminiMode = 'free';
    BoothSettings.instance
      ..cfAccountId = 'acc123'
      ..cfToken = 'cf-test';
    expect(BoothSettings.instance.providerOrder, ['gemini', 'cloudflare']);
    final job = await runJob(tester, 'cf2');
    expect(job.status, AiStatus.done, reason: job.error);
    expect(job.provider, 'cloudflare');
  });

  testWidgets('OpenAI 4xx error is reported and not retried', (tester) async {
    BoothSettings.instance
      ..aiProvider = 'openai'
      ..openAiKey = 'sk-test'
      ..geminiKey = '';
    openaiMode = 'error';
    final job = await runJob(tester, 'err1');
    expect(job.status, AiStatus.failed);
    expect(job.error, contains('Invalid model'));
    expect(openaiRequests.length, 1);
    expect(ShareServer.instance.framedFile('err1').existsSync(), isFalse);
  });

  testWidgets('failed Claude check regenerates once, then passes', (
    tester,
  ) async {
    BoothSettings.instance.anthropicKey = 'sk-ant-test';
    claudeVerdicts = [false, true];
    final job = await runJob(tester, 'qc1');
    expect(job.status, AiStatus.done);
    expect(
      geminiRequests.length,
      2,
      reason: 'one regeneration after a failed check',
    );
    expect(claudeRequests.length, 2);
    expect(job.qc!.pass, isTrue);
    final c = claudeRequests.first;
    expect(c['model'], 'claude-opus-5-5');
    expect(c['output_config']['format']['type'], 'json_schema');
    expect(c['fallbacks'], 'default');
    expect((c['_headers'] as Map)['anthropic-version'], '2026-10-21');
    final content = (c['messages'] as List).first['content'] as List;
    expect(content.where((b) => b['type'] == 'image').length, 2);
    expect(content.last['text'], contains('Animated Feature'));
    expect(content.last['text'], contains('recognisable'));
  });

  testWidgets('Claude outage does not block the booth', (tester) async {
    BoothSettings.instance.anthropicKey = 'sk-ant-test';
    claudeVerdicts = []; // mock returns 500
    final job = await runJob(tester, 'qc2');
    expect(job.status, AiStatus.done);
    expect(job.qc!.skipped, isTrue);
    expect(
      geminiRequests.length,
      1,
      reason: 'skipped check must not regenerate',
    );
  });

  group('template reference images', () {
    late Directory refs;
    setUp(() async {
      refs = await Directory.systemTemp.createTemp('booth_refs');
      // Big landscape reference for a built-in style + one custom template.
      File('${refs.path}/animated_feature.jpg').writeAsBytesSync(
        img.encodeJpg(
          img.Image(width: 2000, height: 1500)
            ..clear(img.ColorRgb8(255, 255, 0)),
        ),
      );
      File('${refs.path}/company_mascot.png').writeAsBytesSync(
        img.encodePng(
          img.Image(width: 600, height: 800)..clear(img.ColorRgb8(0, 255, 255)),
        ),
      );
      File('${refs.path}/notes.txt').writeAsStringSync('ignored');
      await StyleRefs.instance.scanDirectory(refs);
    });
    tearDown(() async {
      await StyleRefs.instance.scanDirectory(Directory('${refs.path}/none'));
      await refs.delete(recursive: true);
    });

    test('folder pictures: built-in references + new event specials', () {
      final r = StyleRefs.instance;
      expect(r.has('animated_feature'), isTrue);
      expect(r.has('viking'), isFalse);
      expect(r.customStyles.map((s) => s.name), ['Company Mascot']);
      expect(r.customStyles.single.category, StyleCategory.special);
      expect(r.allStyles.length, kAiStyles.length + 1);
    });

    testWidgets('Cloudflare gets the template as input_image_1', (
      tester,
    ) async {
      BoothSettings.instance
        ..aiProvider = 'cloudflare'
        ..cfAccountId = 'acc123'
        ..cfToken = 'cf-test';
      final job = await runJob(tester, 'ref4');
      expect(job.status, AiStatus.done, reason: job.error);
      final req = cfRequests.single;
      expect(req['input_image_0'], startsWith('<'));
      expect(req['input_image_1'], startsWith('<'));
      expect(req['prompt'], contains('Image 2 is the TEMPLATE REFERENCE'));
    });

    testWidgets('Gemini gets guest photo + template as image 1 and 2', (
      tester,
    ) async {
      final job = await runJob(tester, 'ref1');
      expect(job.status, AiStatus.done, reason: job.error);
      final input = geminiRequests.single['input'] as List;
      expect(input.length, 3);
      expect(input[0]['text'], contains('Image 2 is the TEMPLATE REFERENCE'));
      final guest = img.decodeJpg(base64Decode(input[1]['data'] as String))!;
      final ref = img.decodeJpg(base64Decode(input[2]['data'] as String))!;
      expect(
        guest.getPixel(10, 10).r,
        closeTo(128, 10),
        reason: 'image 1 = guest',
      );
      expect(
        ref.getPixel(10, 10).b,
        lessThan(60),
        reason: 'image 2 = yellow template',
      );
      expect(
        [ref.width, ref.height],
        [1024, 768],
        reason: 'downscaled, aspect kept',
      );
    });

    testWidgets('event special works on OpenAI with two image[] parts', (
      tester,
    ) async {
      BoothSettings.instance
        ..aiProvider = 'openai'
        ..openAiKey = 'sk-test';
      openaiMode = 'json';
      final special = StyleRefs.instance.customStyles.single;
      final job = await runJob(tester, 'ref2', style: special);
      expect(job.status, AiStatus.done, reason: job.error);
      final req = openaiRequests.single;
      expect(req['image_count'], '2');
      expect(req.containsKey('image[]'), isTrue);
      expect(req['prompt'], contains('STYLE: Company Mascot'));
      expect(req['prompt'], contains('TEMPLATE REFERENCE'));
    });

    testWidgets('Claude also sees the template (3 images)', (tester) async {
      BoothSettings.instance.anthropicKey = 'sk-ant-test';
      claudeVerdicts = [true];
      final job = await runJob(tester, 'ref3');
      expect(job.status, AiStatus.done);
      final content =
          (claudeRequests.single['messages'] as List).first['content'] as List;
      expect(content.where((b) => b['type'] == 'image').length, 3);
      expect(
        content.last['text'],
        contains('Image 3 is the TEMPLATE REFERENCE'),
      );
    });
  });

  group('face-match pass', () {
    final faceJpeg = base64Decode(jpegB64(10, 200, 10, w: 768, h: 768));

    testWidgets('second request gets the styled result + face close-up', (
      tester,
    ) async {
      AiService.faceDetector = (_) async => FaceResult(1, faceJpeg);
      final job = await runJob(tester, 'fm1');
      expect(job.status, AiStatus.done, reason: job.error);
      expect(job.faceMatched, isTrue);
      expect(geminiRequests.length, 2);
      final input = geminiRequests[1]['input'] as List;
      expect(input.length, 3);
      expect(input[0]['text'], contains('close-up'));
      expect(input[0]['text'], contains('Animated Feature'));
      expect(input[0]['text'], contains('same art style'), reason: 'stylised');
      final styled = img.decodeJpg(base64Decode(input[1]['data'] as String))!;
      final face = img.decodeJpg(base64Decode(input[2]['data'] as String))!;
      expect(
        styled.getPixel(5, 5).b,
        greaterThan(180),
        reason: 'pass-1 result',
      );
      expect(face.getPixel(5, 5).g, greaterThan(150), reason: 'face close-up');
    });

    testWidgets('Cloudflare face match: input_image_0 = styled, 1 = face', (
      tester,
    ) async {
      AiService.faceDetector = (_) async => FaceResult(1, faceJpeg);
      BoothSettings.instance
        ..aiProvider = 'cloudflare'
        ..geminiKey = ''
        ..cfAccountId = 'acc123'
        ..cfToken = 'cf-test';
      final job = await runJob(tester, 'fm4');
      expect(job.status, AiStatus.done, reason: job.error);
      expect(job.faceMatched, isTrue);
      expect(cfRequests.length, 2);
      final pass2 = cfRequests[1];
      expect(pass2['prompt'], startsWith('Image 1 is a styled portrait'));
      expect(pass2['prompt'], contains('Image 2 is a close-up'));
      expect(pass2.containsKey('input_image_2'), isFalse);
      expect(cfImages[1][0], cfOutputs[0], reason: 'image 1 = pass-1 result');
      expect(cfImages[1][1], faceJpeg, reason: 'image 2 = face close-up');
      expect(File('${tmp.path}/fm4_face.jpg').readAsBytesSync(), faceJpeg);
    });

    testWidgets('if the face-match pass fails, the first result is kept', (
      tester,
    ) async {
      AiService.faceDetector = (_) async => FaceResult(1, faceJpeg);
      geminiSecondMode = 'text'; // no image on the 2nd request
      final job = await runJob(tester, 'fm2');
      expect(job.status, AiStatus.done, reason: job.error);
      expect(job.faceMatched, isFalse);
      expect(File('${tmp.path}/fm2_ai.jpg').existsSync(), isTrue);
    });

    testWidgets('no face found (or face match off) = single pass', (
      tester,
    ) async {
      AiService.faceDetector = (_) async => const FaceResult(2, null);
      final job = await runJob(tester, 'fm3');
      expect(job.status, AiStatus.done);
      expect(geminiRequests.length, 1);
    });
  });

  testWidgets('photo is cropped around the face, not the centre', (
    tester,
  ) async {
    // Tall photo, grey, with the "face" (red) low in the frame: a centre
    // 3:4 crop (rows 160..1120) would cut it off.
    final tall = File('${tmp.path}/tall.jpg');
    final im = img.Image(width: 720, height: 1280)
      ..clear(img.ColorRgb8(128, 128, 128));
    img.fillRect(
      im,
      x1: 220,
      y1: 1150,
      x2: 500,
      y2: 1270,
      color: img.ColorRgb8(255, 0, 0),
    );
    tall.writeAsBytesSync(img.encodeJpg(im));
    AiService.faceDetector = (_) async =>
        const FaceResult(1, null, box: Rect.fromLTRB(0.3, 0.9, 0.7, 0.99));
    late AiJob job;
    await tester.runAsync(
      () => HttpOverrides.runWithHttpOverrides(() async {
        job = AiService.instance.start('crop1', tall, kStyle);
        while (job.status != AiStatus.done && job.status != AiStatus.failed) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }, _RealHttp()),
    );
    expect(job.status, AiStatus.done, reason: job.error);
    final input = geminiRequests.single['input'] as List;
    final sent = img.decodeJpg(base64Decode(input[1]['data'] as String))!;
    expect(sent.width / sent.height, closeTo(3 / 4, 0.01));
    final p = sent.getPixel(sent.width ~/ 2, (sent.height * 0.95).round());
    expect(p.r, greaterThan(180), reason: 'the face (red) is inside the crop');
    expect(p.g, lessThan(90));
  });

  test('Desk Figurine uses its own product-shot prompt', () {
    final fig = kAiStyles.firstWhere((s) => s.id == 'desk_figurine');
    final p = buildStylePrompt(fig, BoothSettings.instance);
    expect(p, contains('commercial product photograph'));
    expect(p, contains('Eye-level close-up'));
    expect(
      p,
      isNot(contains('upper body visible')),
      reason: 'no conflicting rule',
    );
    expect(p, contains('no logos'));
    expect(buildFaceMatchPrompt(fig), contains('collectible-figure face'));
  });

  testWidgets('nobody in the photo: no AI call, guest asked to retake', (
    tester,
  ) async {
    AiService.faceDetector = (_) async => const FaceResult(0, null);
    final job = await runJob(tester, 'np1');
    expect(job.status, AiStatus.failed);
    expect(job.noPerson, isTrue);
    expect(
      geminiRequests,
      isEmpty,
      reason: 'no paid AI call for an empty photo',
    );
  });

  test('geminiImageFrom also understands the generateContent format', () {
    final b64 = base64Encode([1, 2, 3]);
    expect(
      AiService.geminiImageFrom({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'ok'},
                {
                  'inlineData': {'mimeType': 'image/png', 'data': b64},
                },
              ],
            },
          },
        ],
      }),
      [1, 2, 3],
    );
    expect(AiService.geminiImageFrom({'steps': []}), isNull);
  });

  test('every style has a unique id and a complete prompt', () {
    final ids = kAiStyles.map((s) => s.id).toSet();
    expect(ids.length, kAiStyles.length);
    for (final c in StyleCategory.values.where(
      (c) => c != StyleCategory.special,
    )) {
      expect(
        kAiStyles.where((s) => s.category == c),
        isNotEmpty,
        reason: c.label,
      );
    }
    for (final s in kAiStyles) {
      final p = buildStylePrompt(s, BoothSettings.instance);
      if (s.fullPrompt != null) {
        expect(p, startsWith(s.fullPrompt!), reason: s.id);
        expect(p, contains('no logos'), reason: s.id);
        continue;
      }
      expect(p, contains('STYLE: ${s.name}'));
      expect(p, contains(BoothSettings.instance.eventName));
      expect(p, contains('No text'));
    }
  });
}

class _RealHttp extends HttpOverrides {}
