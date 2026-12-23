import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import 'claude_qc_service.dart';
import 'settings.dart';
import 'share_server.dart';

// ---------------------------------------------------------------------------
// AI scene templates
// ---------------------------------------------------------------------------

/// An AI template: the person stays original, only the background and the
/// colour grading change.
class AiScene {
  const AiScene({
    required this.id,
    required this.name,
    required this.icon,
    required this.colors,
    required this.scene,
    required this.grade,
    required this.tint,
    this.tintStrength = 0.12,
  });
  final String id;
  final String name;
  final IconData icon;
  final List<Color> colors;

  /// New background ({event} / {hashtag} are replaced).
  final String scene;

  /// Colour grading / lighting for the whole picture.
  final String grade;

  /// Local colour grade applied to the original person when identity lock
  /// pastes them back, so they match the scene's colours.
  final Color tint;
  final double tintStrength;
}

const kAiScenes = <AiScene>[
  AiScene(
    id: 'spacestation',
    name: 'Space Station',
    icon: Icons.public,
    colors: [Color(0xFF1E3A8A), Color(0xFF0EA5E9)],
    scene:
        'inside a futuristic space station, standing in front of a huge panoramic window '
        'showing planet Earth from orbit with a thin blue atmosphere and stars',
    grade:
        'cool blue rim light from the window, soft white key light on the face, crisp contrast',
    tint: Color(0xFF7DD3FC),
  ),
  AiScene(
    id: 'mars',
    name: 'Mars Colony',
    icon: Icons.landscape,
    colors: [Color(0xFF9A3412), Color(0xFFF59E0B)],
    scene:
        'on the surface of Mars at a modern research colony, red dunes and domed habitats in '
        'the distance under a dusty orange sky',
    grade:
        'warm orange and amber tones, golden sunlight from one side, slight dusty haze',
    tint: Color(0xFFFDBA74),
  ),
  AiScene(
    id: 'neoncity',
    name: 'Neon City',
    icon: Icons.location_city,
    colors: [Color(0xFFFF2BD6), Color(0xFF22D3EE)],
    scene:
        'on a rainy futuristic city street at night with glowing pink and cyan neon signs, '
        'reflections on wet pavement and bokeh lights behind',
    grade:
        'cinematic night look, magenta and cyan colour accents on the edges of the people',
    tint: Color(0xFFF0ABFC),
  ),
  AiScene(
    id: 'keynote',
    name: 'Keynote Stage',
    icon: Icons.mic_external_on,
    colors: [Color(0xFF7C3AED), Color(0xFF2563EB)],
    scene:
        'on stage at a large technology conference keynote, a giant LED screen behind showing '
        'the words "{event}" in clean bold letters, an audience silhouette and stage lights',
    grade:
        'professional stage lighting, spotlight on the people, purple and blue stage glow',
    tint: Color(0xFFC4B5FD),
  ),
  AiScene(
    id: 'techlab',
    name: 'Future Lab',
    icon: Icons.biotech,
    colors: [Color(0xFF0F766E), Color(0xFF22D3EE)],
    scene:
        'in a bright futuristic technology lab with holographic screens, robot arms and glowing '
        'data visualisations floating in the air',
    grade:
        'clean high-key light with teal and cyan highlights, modern sci-fi look',
    tint: Color(0xFF99F6E4),
  ),
  AiScene(
    id: 'rooftop',
    name: 'Golden Hour',
    icon: Icons.wb_twilight,
    colors: [Color(0xFFEA580C), Color(0xFFFBBF24)],
    scene:
        'on a modern rooftop terrace overlooking a city skyline with glass skyscrapers at sunset',
    grade:
        'warm golden-hour sunlight, soft glow, gentle lens flare, rich warm colours',
    tint: Color(0xFFFCD34D),
  ),
];

/// The booth's editing rules, sent with every request.
String buildEditPrompt(AiScene scene, BoothSettings s) =>
    '''
Edit this photo for a photo booth at a technology event.

TASK
- Replace ONLY the background with: ${scene.scene}.
- Colour grading for the whole image: ${scene.grade}.

STRICT RULES - THE PEOPLE MUST STAY ORIGINAL
- Keep every person exactly as they are in the photo: same face and identity, facial features,
  skin tone, expression, hairstyle, facial hair, glasses, clothing, body shape, pose, hands,
  size and position in the frame.
- Do not beautify, stylise, cartoonise, age, slim or otherwise alter anyone.
- Keep the people photorealistic. Do not add or remove people.
- Do not add props, accessories, logos or text other than what the background description asks for.
- Only adjust light and colour on the people subtly so they blend naturally into the new
  background; keep clean, natural edges, including hair.
- The final image must look like a real, professional photograph.'''
        .replaceAll('{event}', s.eventName)
        .replaceAll('{hashtag}', s.hashtag);

// ---------------------------------------------------------------------------
// Jobs
// ---------------------------------------------------------------------------

enum AiStatus { queued, uploading, generating, checking, done, failed }

/// One AI generation. Lives in [AiService] independently of any screen, so the
/// visitor can leave and the result still lands on their QR page.
class AiJob extends ChangeNotifier {
  AiJob(this.id, this.scene, this.photo, this.cutout);
  final String id;
  final AiScene scene;
  final File photo;

  /// Person mask from on-device segmentation (null if it failed).
  final ui.Image? cutout;
  final DateTime started = DateTime.now();

  AiStatus status = AiStatus.queued;
  ui.Image? preview; // latest partial or final image
  String? error;
  int partials = 0;
  int attempts = 0;

  /// Last quality-check outcome, for the staff log / UI.
  QcVerdict? qc;

  void _set(AiStatus s, {String? err}) {
    status = s;
    error = err;
    notifyListeners();
  }

  Future<void> _setPreview(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    codec.dispose();
    final old = preview;
    preview = frame.image;
    notifyListeners();
    old?.dispose();
  }
}

class AiService {
  AiService._();
  static final AiService instance = AiService._();

  /// Overridable for tests (mock server).
  @visibleForTesting
  static String baseUrl = 'https://api.openai.com/v1';

  static const _maxConcurrent = 3;
  static const _timeout = Duration(seconds: 180);

  final _jobs = <String, AiJob>{};
  final _queue = <AiJob>[];
  int _running = 0;

  AiJob? job(String id) => _jobs[id];

  AiJob start(String id, File photo, AiScene scene, {ui.Image? cutout}) {
    final job = AiJob(id, scene, photo, cutout);
    _jobs[id] = job;
    // Marker file so the phone page knows the image is on its way.
    ShareServer.instance.aiPendingFile(id).writeAsStringSync(scene.name);
    _queue.add(job);
    _pump();
    return job;
  }

  void _pump() {
    while (_running < _maxConcurrent && _queue.isNotEmpty) {
      final job = _queue.removeAt(0);
      _running++;
      _run(job).whenComplete(() {
        _running--;
        _pump();
      });
    }
    // Forget old finished jobs to free memory.
    if (_jobs.length > 30) {
      final old = _jobs.values
          .where(
            (j) => j.status == AiStatus.done || j.status == AiStatus.failed,
          )
          .take(_jobs.length - 30)
          .toList();
      for (final j in old) {
        _jobs.remove(j.id);
        j.preview?.dispose();
        j.preview = null;
      }
    }
  }

  Future<void> _run(AiJob job) async {
    final server = ShareServer.instance;
    final s = BoothSettings.instance;
    try {
      job._set(AiStatus.uploading);

      // Person alpha from the on-device cut-out -> mask for OpenAI.
      Uint8List? maskRgba;
      var maskW = 0, maskH = 0;
      if (job.cutout != null) {
        final data = await job.cutout!.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (data != null) {
          maskRgba = data.buffer.asUint8List();
          maskW = job.cutout!.width;
          maskH = job.cutout!.height;
        }
      }
      final prep = await compute(
        _prepareUpload,
        _PrepJob(
          await job.photo.readAsBytes(),
          s.photoTurns,
          s.photoMirror,
          maskRgba,
          maskW,
          maskH,
        ),
      );

      final useQc = s.qcEnabled;
      final maxRounds = useQc ? 2 : 1;
      Uint8List? finalJpeg;
      for (var round = 0; round < maxRounds; round++) {
        job.attempts = round + 1;
        if (round > 0) job._set(AiStatus.generating);
        final aiJpeg = await _requestWithRetry(job, prep, s);

        // Identity lock: paste the original person back over the AI result.
        final out = (s.aiIdentityLock && prep.maskPng != null)
            ? await compute(
                _composite,
                _CompositeJob(
                  aiJpeg,
                  prep.photoJpeg,
                  prep.maskPng!,
                  job.scene.tint.toARGB32(),
                  job.scene.tintStrength,
                ),
              )
            : aiJpeg;
        finalJpeg = out;
        await job._setPreview(out);

        if (!useQc) break;
        job._set(AiStatus.checking);
        final small = await compute(_smallJpegs, [prep.photoJpeg, out]);
        final verdict = await ClaudeQcService.instance.verify(
          originalJpeg: small[0],
          resultJpeg: small[1],
          templateName: job.scene.name,
          sceneDescription: job.scene.scene.replaceAll('{event}', s.eventName),
        );
        job.qc = verdict;
        debugPrint('AI job ${job.id} round ${round + 1}: $verdict');
        if (verdict.pass) break;
        // Failed check: regenerate once; if the retry also fails, keep it
        // anyway (the booth must always give the visitor a picture).
      }

      final branded = await _brand(job.preview!, s);
      await server.framedFile(job.id).writeAsBytes(branded);
      if (finalJpeg != null) {
        await File(
          '${server.photosDir.path}/${job.id}_ai.jpg',
        ).writeAsBytes(finalJpeg);
      }
      job._set(AiStatus.done);
    } catch (e) {
      final msg = e is _RetryableError ? e.message : e.toString();
      debugPrint('AI job ${job.id} failed: $msg');
      server.aiErrorFile(job.id).writeAsStringSync(msg);
      job._set(AiStatus.failed, err: msg);
    } finally {
      final pending = server.aiPendingFile(job.id);
      if (pending.existsSync()) pending.deleteSync();
    }
  }

  /// One generation with one automatic retry on network/server errors.
  Future<Uint8List> _requestWithRetry(
    AiJob job,
    _PrepResult prep,
    BoothSettings s,
  ) async {
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (attempt > 0) await Future<void>.delayed(const Duration(seconds: 2));
      try {
        return await _request(job, prep, s);
      } on _RetryableError catch (e) {
        lastError = e;
      }
    }
    throw lastError ?? 'No image returned';
  }

  /// POST /v1/images/edits with streaming partial images.
  Future<Uint8List> _request(
    AiJob job,
    _PrepResult prep,
    BoothSettings s,
  ) async {
    final fields = <String, String>{
      'model': s.aiModel,
      'prompt': buildEditPrompt(job.scene, s),
      'n': '1',
      'size': '1024x1536', // portrait; supported by every GPT Image model
      'quality': s.aiQuality,
      'output_format': 'jpeg',
      'output_compression': '92',
      'moderation': 'auto',
      'stream': 'true',
      'partial_images': '2',
    };

    final boundary = '----booth${DateTime.now().microsecondsSinceEpoch}';
    final body = BytesBuilder(copy: false);
    void add(String v) => body.add(utf8.encode(v));
    fields.forEach((k, v) {
      add(
        '--$boundary\r\nContent-Disposition: form-data; name="$k"\r\n\r\n$v\r\n',
      );
    });
    void file(String name, String filename, String type, Uint8List data) {
      add(
        '--$boundary\r\nContent-Disposition: form-data; name="$name"; filename="$filename"\r\n'
        'Content-Type: $type\r\n\r\n',
      );
      body.add(data);
      add('\r\n');
    }

    file('image', 'photo.jpg', 'image/jpeg', prep.photoJpeg);
    // Transparent = may be edited (background); opaque = keep (the people).
    if (prep.maskPng != null) {
      file('mask', 'mask.png', 'image/png', prep.maskPng!);
    }
    add('--$boundary--\r\n');

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(Uri.parse('$baseUrl/images/edits'));
      req.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer ${s.openAiKey.trim()}')
        ..set(
          HttpHeaders.contentTypeHeader,
          'multipart/form-data; boundary=$boundary',
        );
      final bytes = body.takeBytes();
      req.contentLength = bytes.length;
      req.add(bytes);
      final res = await req.close().timeout(_timeout);
      job._set(AiStatus.generating);

      if (res.statusCode != 200) {
        final text = await utf8.decodeStream(res).timeout(_timeout);
        final msg = _apiError(res.statusCode, text);
        if (res.statusCode == 429 || res.statusCode >= 500) {
          throw _RetryableError(msg);
        }
        throw msg;
      }

      final isStream = res.headers.contentType?.mimeType == 'text/event-stream';
      if (!isStream) {
        final text = await utf8.decodeStream(res).timeout(_timeout);
        return _b64FromJson(jsonDecode(text) as Map<String, dynamic>);
      }

      // Server-sent events: partial images first, then the final image.
      Uint8List? finalImage;
      final data = StringBuffer();
      await for (final line
          in res
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .timeout(_timeout)) {
        if (line.startsWith('data:')) {
          data.write(line.substring(5).trimLeft());
          continue;
        }
        if (line.isNotEmpty || data.isEmpty) continue;
        final payload = data.toString();
        data.clear();
        if (payload == '[DONE]') break;
        final event = jsonDecode(payload) as Map<String, dynamic>;
        final type = event['type'] as String? ?? '';
        if (event['error'] != null || type.endsWith('error')) {
          throw _RetryableError(_apiError(500, payload));
        }
        final b64 = event['b64_json'] as String?;
        if (b64 == null) continue;
        final imgBytes = base64Decode(b64);
        if (type.contains('partial')) {
          job.partials++;
          await job._setPreview(imgBytes);
        } else {
          finalImage = imgBytes;
        }
      }
      if (finalImage == null) {
        throw _RetryableError('Stream ended without an image');
      }
      return finalImage;
    } on TimeoutException {
      throw _RetryableError('AI took too long (timeout)');
    } on SocketException catch (e) {
      throw _RetryableError('No internet connection (${e.message})');
    } finally {
      client.close(force: true);
    }
  }

  Uint8List _b64FromJson(Map<String, dynamic> json) {
    final data = json['data'] as List?;
    final b64 = data != null && data.isNotEmpty
        ? data.first['b64_json'] as String?
        : null;
    if (b64 == null) throw 'No image in response';
    return base64Decode(b64);
  }

  String _apiError(int code, String body) {
    try {
      final msg = (jsonDecode(body) as Map)['error']?['message'];
      if (msg != null) return 'OpenAI error $code: $msg';
    } catch (_) {}
    return 'OpenAI error $code';
  }

  /// Quick check used by the settings screen: is the key valid and does it
  /// have access to the selected model?
  Future<String> testConnection() async {
    final s = BoothSettings.instance;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(
        Uri.parse('$baseUrl/models/${Uri.encodeComponent(s.aiModel)}'),
      );
      req.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${s.openAiKey.trim()}',
      );
      final res = await req.close().timeout(const Duration(seconds: 15));
      final text = await utf8.decodeStream(res);
      if (res.statusCode == 200) {
        return '✔ Connected. Model "${s.aiModel}" is available.';
      }
      return '✖ ${_apiError(res.statusCode, text)}';
    } catch (e) {
      return '✖ $e';
    } finally {
      client.close(force: true);
    }
  }

  /// Adds the event name/hashtag strip to the AI image (drawn with dart:ui,
  /// so it works even after the visitor has left the screen).
  Future<Uint8List> _brand(ui.Image ai, BoothSettings s) async {
    final w = ai.width.toDouble(), h = ai.height.toDouble();
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawImage(ai, Offset.zero, Paint()..filterQuality = FilterQuality.high);
    final band = h * 0.14;
    c.drawRect(
      Rect.fromLTWH(0, h - band, w, band),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, h - band), Offset(0, h), [
          const Color(0x00000000),
          const Color(0xD9000000),
        ]),
    );
    final pad = w * 0.045;
    ui.Paragraph para(
      String text,
      double size,
      FontWeight weight,
      Color color,
      double maxW, {
      TextAlign align = TextAlign.left,
    }) {
      final b =
          ui.ParagraphBuilder(
              ui.ParagraphStyle(textAlign: align, maxLines: 1, ellipsis: '…'),
            )
            ..pushStyle(
              ui.TextStyle(color: color, fontSize: size, fontWeight: weight),
            )
            ..addText(text);
      return b.build()..layout(ui.ParagraphConstraints(width: maxW));
    }

    final title = para(
      s.eventName,
      w * 0.052,
      FontWeight.w900,
      Colors.white,
      w * 0.6,
    );
    final tag = para(
      s.hashtag,
      w * 0.034,
      FontWeight.w600,
      Colors.white70,
      w * 0.36,
      align: TextAlign.right,
    );
    final badge = para(
      '✨ AI PHOTO BOOTH',
      w * 0.026,
      FontWeight.w700,
      const Color(0xFF67E8F9),
      w * 0.6,
    );
    c.drawParagraph(badge, Offset(pad, h - pad - title.height - badge.height));
    c.drawParagraph(title, Offset(pad, h - pad - title.height));
    c.drawParagraph(
      tag,
      Offset(w - pad - w * 0.36, h - pad - tag.height * 1.1),
    );

    final out = await rec.endRecording().toImage(ai.width, ai.height);
    final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
    out.dispose();
    return bytes!.buffer.asUint8List();
  }
}

class _RetryableError implements Exception {
  _RetryableError(this.message);
  final String message;
  @override
  String toString() => message;
}

// ---------------------------------------------------------------------------
// Background-isolate image work
// ---------------------------------------------------------------------------

class _PrepJob {
  _PrepJob(
    this.jpeg,
    this.turns,
    this.mirror,
    this.maskRgba,
    this.maskW,
    this.maskH,
  );
  final Uint8List jpeg;
  final int turns;
  final bool mirror;
  final Uint8List? maskRgba;
  final int maskW, maskH;
}

class _PrepResult {
  _PrepResult(this.photoJpeg, this.maskPng);
  final Uint8List photoJpeg;

  /// Same size as the photo. Opaque = person (keep), transparent = edit.
  final Uint8List? maskPng;
}

/// Upright + same rotate/mirror as on screen, crop to the 2:3 output aspect,
/// downscale to max 1024x1536 and re-encode. The person mask gets exactly the
/// same transforms so it lines up with the photo.
_PrepResult _prepareUpload(_PrepJob job) {
  var photo = img.bakeOrientation(img.decodeImage(job.jpeg)!);
  img.Image? mask;
  if (job.maskRgba != null && job.maskW > 0) {
    // The cut-out was made from the upright photo, downscaled; match it.
    photo = img.copyResize(photo, width: job.maskW, height: job.maskH);
    mask = img.Image(width: job.maskW, height: job.maskH, numChannels: 4);
    final src = job.maskRgba!;
    var i = 0;
    for (final p in mask) {
      p
        ..r = 0
        ..g = 0
        ..b = 0
        ..a = src[i + 3];
      i += 4;
    }
  }

  img.Image transform(img.Image im) {
    if (job.turns % 4 != 0) {
      im = img.copyRotate(im, angle: 90 * (job.turns % 4));
    }
    if (job.mirror) im = img.flipHorizontal(im);
    const targetAspect = 1024 / 1536;
    final aspect = im.width / im.height;
    if (aspect > targetAspect) {
      final cw = (im.height * targetAspect).round();
      im = img.copyCrop(
        im,
        x: (im.width - cw) ~/ 2,
        y: 0,
        width: cw,
        height: im.height,
      );
    } else if (aspect < targetAspect) {
      final ch = (im.width / targetAspect).round();
      im = img.copyCrop(
        im,
        x: 0,
        y: (im.height - ch) ~/ 2,
        width: im.width,
        height: ch,
      );
    }
    if (im.height > 1536) {
      im = img.copyResize(
        im,
        height: 1536,
        interpolation: img.Interpolation.cubic,
      );
    }
    return im;
  }

  photo = transform(photo);
  final maskOut = mask == null ? null : transform(mask);
  return _PrepResult(
    img.encodeJpg(photo, quality: 90),
    maskOut == null ? null : img.encodePng(maskOut),
  );
}

class _CompositeJob {
  _CompositeJob(
    this.aiJpeg,
    this.photoJpeg,
    this.maskPng,
    this.tintArgb,
    this.strength,
  );
  final Uint8List aiJpeg, photoJpeg, maskPng;
  final int tintArgb;
  final double strength;
}

/// Identity lock: AI background + the ORIGINAL person pixels on top (soft
/// mask edges), with a light colour grade so the person matches the scene.
Uint8List _composite(_CompositeJob job) {
  final ai = img.decodeJpg(job.aiJpeg)!;
  final w = ai.width, h = ai.height;
  final photo = img.copyResize(
    img.decodeJpg(job.photoJpeg)!,
    width: w,
    height: h,
    interpolation: img.Interpolation.cubic,
  );
  final mask = img.copyResize(
    img.decodePng(job.maskPng)!,
    width: w,
    height: h,
    interpolation: img.Interpolation.linear,
  );
  final tr = (job.tintArgb >> 16) & 0xFF,
      tg = (job.tintArgb >> 8) & 0xFF,
      tb = job.tintArgb & 0xFF;
  final k = job.strength;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final a = mask.getPixel(x, y).a / 255.0;
      if (a <= 0.01) continue;
      final o = photo.getPixel(x, y);
      // Soft-light-ish grade: blend towards (original * tint).
      final r = o.r * (1 - k) + (o.r * tr / 255) * k;
      final g = o.g * (1 - k) + (o.g * tg / 255) * k;
      final b = o.b * (1 - k) + (o.b * tb / 255) * k;
      final p = ai.getPixel(x, y);
      p
        ..r = p.r * (1 - a) + r * a
        ..g = p.g * (1 - a) + g * a
        ..b = p.b * (1 - a) + b * a;
    }
  }
  return img.encodeJpg(ai, quality: 92);
}

/// Downscaled copies (max 768 px) for the Claude check: faster, cheaper.
List<Uint8List> _smallJpegs(List<Uint8List> jpegs) => [
  for (final j in jpegs)
    () {
      var im = img.decodeJpg(j)!;
      if (im.height > 768) im = img.copyResize(im, height: 768);
      return img.encodeJpg(im, quality: 85);
    }(),
];
