import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:merge_ai/services/ai_service.dart';
import 'package:merge_ai/services/claude_qc_service.dart';
import 'package:merge_ai/services/settings.dart';
import 'package:merge_ai/services/share_server.dart';

/// Full AI pipeline against local mocks of OpenAI images/edits and the
/// Claude Messages API: upload + mask, streamed partials, identity lock,
/// quality check with regeneration, branding, files on disk.
void main() {
  late HttpServer openai;
  late HttpServer claude;
  late Directory tmp;
  final openaiRequests = <Map<String, String>>[];
  final claudeRequests = <Map<String, dynamic>>[];
  var openaiMode = 'stream';
  var claudeVerdicts = <bool>[]; // consumed in order; empty = 500 error

  // AI "result": solid blue everywhere (the mock AI repaints the person too).
  String aiB64() => base64Encode(
    img.encodeJpg(
      img.Image(width: 1024, height: 1536)..clear(img.ColorRgb8(0, 0, 255)),
    ),
  );

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('booth_test');
    ShareServer.instance.photosDir = tmp;
    BoothSettings.instance
      ..openAiKey = 'sk-test'
      ..aiModel = 'gpt-image-2.6-flare'
      ..aiQuality = 'medium'
      ..aiIdentityLock = true;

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
        fields[name] = (name == 'image' || name == 'mask')
            ? '<${end - start} bytes>'
            : text.substring(start, end);
        if (name == 'mask') {
          final png = img.decodePng(
            Uint8List.fromList(latin1.encode(text.substring(start, end))),
          )!;
          fields['mask_size'] = '${png.width}x${png.height}';
          fields['mask_center_alpha'] =
              '${png.getPixel(png.width ~/ 2, png.height ~/ 2).a}';
          fields['mask_corner_alpha'] = '${png.getPixel(2, 2).a}';
        }
      }
      fields['auth'] = req.headers.value('authorization') ?? '';
      openaiRequests.add(fields);

      final res = req.response;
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
              {'b64_json': aiB64()},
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
            'event: $type\ndata: ${jsonEncode({'type': type, 'b64_json': aiB64()})}\n\n',
          );
          await res.flush();
        }
      }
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
                  'issues': pass ? [] : ['Face looks different'],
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
    await openai.close(force: true);
    await claude.close(force: true);
    await tmp.delete(recursive: true);
  });

  /// Original photo: solid red, 1024x1536 so no cropping happens.
  Future<File> photo() async {
    final f = File(
      '${tmp.path}/in_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await f.writeAsBytes(
      img.encodeJpg(
        img.Image(width: 1024, height: 1536)..clear(img.ColorRgb8(255, 0, 0)),
      ),
    );
    return f;
  }

  /// Person cut-out: opaque rectangle in the middle, transparent elsewhere.
  Future<ui.Image> cutout() async {
    const w = 512, h = 768;
    final px = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final inside = x > w * 0.3 && x < w * 0.7 && y > h * 0.3 && y < h * 0.9;
        px[(y * w + x) * 4 + 3] = inside ? 255 : 0;
      }
    }
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, w, h, ui.PixelFormat.rgba8888, c.complete);
    return c.future;
  }

  Future<AiJob> runJob(
    WidgetTester tester,
    String id, {
    bool withMask = false,
  }) async {
    late AiJob job;
    // flutter_test fakes HttpClient (always 400); use real sockets here.
    await tester.runAsync(
      () => HttpOverrides.runWithHttpOverrides(() async {
        job = AiService.instance.start(
          id,
          await photo(),
          kAiScenes.first,
          cutout: withMask ? await cutout() : null,
        );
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

  testWidgets('streamed result is saved; prompt carries the editing rules', (
    tester,
  ) async {
    openaiMode = 'stream';
    openaiRequests.clear();
    BoothSettings.instance.anthropicKey = '';
    final job = await runJob(tester, 'stream1');

    expect(job.error, isNull);
    expect(job.status, AiStatus.done);
    expect(job.partials, 2);
    final req = openaiRequests.single;
    expect(req['auth'], 'Bearer sk-test');
    expect(req['model'], 'gpt-image-2.6-flare');
    expect(req['size'], '1024x1536');
    expect(req['stream'], 'true');
    expect(req.containsKey('input_fidelity'), isFalse);
    expect(req.containsKey('mask'), isFalse, reason: 'no cut-out -> no mask');
    expect(req['prompt'], contains('Replace ONLY the background'));
    expect(req['prompt'], contains('MUST STAY ORIGINAL'));

    final decoded = img.decodePng(
      ShareServer.instance.framedFile('stream1').readAsBytesSync(),
    )!;
    expect([decoded.width, decoded.height], [1024, 1536]);
    expect(ShareServer.instance.aiPendingFile('stream1').existsSync(), isFalse);
  });

  testWidgets(
    'mask is sent and identity lock keeps the original person pixels',
    (tester) async {
      openaiMode = 'json';
      openaiRequests.clear();
      BoothSettings.instance.anthropicKey = '';
      final job = await runJob(tester, 'mask1', withMask: true);
      expect(job.error, isNull);

      final req = openaiRequests.single;
      expect(req['mask'], startsWith('<'));
      expect(
        req['mask_size'],
        '512x768',
        reason: 'mask must match the uploaded photo size',
      );
      expect(req['mask_center_alpha'], '255', reason: 'person = opaque = keep');
      expect(
        req['mask_corner_alpha'],
        '0',
        reason: 'background = transparent = edit',
      );

      final out = img.decodeJpg(
        File('${tmp.path}/mask1_ai.jpg').readAsBytesSync(),
      )!;
      final center = out.getPixel(512, 900); // inside the person
      final corner = out.getPixel(40, 40); // background
      expect(
        center.r,
        greaterThan(180),
        reason: 'person keeps the original red',
      );
      expect(center.b, lessThan(80));
      expect(
        corner.b,
        greaterThan(180),
        reason: 'background comes from the AI (blue)',
      );
      expect(corner.r, lessThan(80));
    },
  );

  testWidgets('failed Claude check regenerates once, then passes', (
    tester,
  ) async {
    openaiMode = 'json';
    openaiRequests.clear();
    claudeRequests.clear();
    BoothSettings.instance
      ..anthropicKey = 'sk-ant-test'
      ..aiQualityCheck = true;
    claudeVerdicts = [false, true];
    final job = await runJob(tester, 'qc1', withMask: true);

    expect(job.status, AiStatus.done);
    expect(
      openaiRequests.length,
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
    expect((c['_headers'] as Map)['x-api-key'], 'sk-ant-test');
    final content = (c['messages'] as List).first['content'] as List;
    expect(content.where((b) => b['type'] == 'image').length, 2);
  });

  testWidgets('Claude outage does not block the booth', (tester) async {
    openaiMode = 'json';
    openaiRequests.clear();
    BoothSettings.instance.anthropicKey = 'sk-ant-test';
    claudeVerdicts = []; // mock returns 500
    final job = await runJob(tester, 'qc2');
    expect(job.status, AiStatus.done);
    expect(job.qc!.skipped, isTrue);
    expect(
      openaiRequests.length,
      1,
      reason: 'skipped check must not regenerate',
    );
    expect(ShareServer.instance.framedFile('qc2').existsSync(), isTrue);
  });

  testWidgets('OpenAI error is reported and not retried', (tester) async {
    openaiMode = 'error';
    openaiRequests.clear();
    BoothSettings.instance.anthropicKey = '';
    final job = await runJob(tester, 'err1');
    expect(job.status, AiStatus.failed);
    expect(job.error, contains('Invalid model'));
    expect(openaiRequests.length, 1, reason: '4xx errors must not be retried');
    expect(ShareServer.instance.aiErrorFile('err1').existsSync(), isTrue);
    expect(ShareServer.instance.framedFile('err1').existsSync(), isFalse);
  });
}

class _RealHttp extends HttpOverrides {}
