import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../styles/ai_styles.dart';
import '../styles/style_refs.dart';
import 'claude_qc_service.dart';
import 'face_crop.dart';
import 'settings.dart';
import 'share_server.dart';

enum AiStatus { queued, uploading, generating, checking, done, failed }

/// One AI transformation. Lives in [AiService] independently of any screen,
/// so the visitor can leave and the result still lands on their QR page.
class AiJob extends ChangeNotifier {
  AiJob(this.id, this.style, this.photo);
  final String id;
  final AiStyle style;
  final File photo;
  final DateTime started = DateTime.now();

  AiStatus status = AiStatus.queued;
  ui.Image? preview; // latest partial or final image (unframed)
  ui.Image? framed; // final image with the event frame
  String? error;
  int partials = 0;
  int attempts = 0;

  /// Which provider produced the result ('gemini' / 'openai' / 'cloudflare').
  String? provider;

  /// The photo had nobody in it (the guest is asked to retake).
  bool noPerson = false;

  /// Face-match pass running / done (UI status).
  bool faceMatching = false;
  bool faceMatched = false;

  /// Last quality-check outcome, for the staff log / UI.
  QcVerdict? qc;

  void _set(AiStatus s, {String? err}) {
    status = s;
    error = err;
    notifyListeners();
  }

  Future<void> _setPreview(Uint8List bytes) async {
    final old = preview;
    preview = await _decode(bytes);
    notifyListeners();
    old?.dispose();
  }
}

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

class AiService {
  AiService._();
  static final AiService instance = AiService._();

  /// Overridable for tests (mock servers).
  @visibleForTesting
  static String baseUrl = 'https://api.openai.com/v1';
  @visibleForTesting
  static String cloudflareBaseUrl = 'https://api.cloudflare.com/client/v4';
  @visibleForTesting
  static String geminiBaseUrl =
      'https://generativelanguage.googleapis.com/v1beta';

  /// Finds faces in the guest photo (no face = ask to retake; one face =
  /// close-up for the face-match pass). Overridable for tests.
  @visibleForTesting
  static Future<FaceResult> Function(Uint8List uprightJpeg) faceDetector =
      FaceCrop.detect;

  /// Gemini Interactions API revision the request format was written for.
  static const geminiApiRevision = '2026-05-20';

  static const _maxConcurrent = 3;
  static const _timeout = Duration(seconds: 180);

  final _jobs = <String, AiJob>{};
  final _queue = <AiJob>[];
  int _running = 0;

  AiJob? job(String id) => _jobs[id];

  AiJob start(String id, File photo, AiStyle style) {
    final job = AiJob(id, style, photo);
    _jobs[id] = job;
    // Marker file so the phone page knows the image is on its way.
    ShareServer.instance.aiPendingFile(id).writeAsStringSync(style.name);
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
        j.framed?.dispose();
        j.preview = j.framed = null;
      }
    }
  }

  Future<void> _run(AiJob job) async {
    final server = ShareServer.instance;
    final s = BoothSettings.instance;
    try {
      job._set(AiStatus.uploading);
      final providers = s.providerOrder;
      if (providers.isEmpty) throw 'AI is not set up (no API key)';
      final photo = await job.photo.readAsBytes();
      // Template reference image ("image 2"), downscaled, if the style has one.
      final refRaw = await StyleRefs.instance.bytesFor(job.style);
      final ref = refRaw == null ? null : await compute(_prepareRef, refRaw);
      // Upright full photo (same rotate/mirror as on screen). Faces are
      // found on this, so nothing is cropped away before detection.
      final upright = await compute(
        _prepareUpright,
        _PrepJob(photo, s.photoTurns, s.photoMirror),
      );
      final found = await faceDetector(upright);
      final uploads = <String, Uint8List>{};
      // Crop to the provider's aspect AROUND THE FACE (not the centre), so
      // the AI always sees the whole face (mouth, chin, beard).
      Future<Uint8List> upload(String p) async => uploads[p] ??= await compute(
        _cropUpload,
        _CropJob(upright, _aspect(p), found.box),
      );

      // Nobody in the photo: don't pay for an AI picture of a stranger.
      if (found.faces == 0) {
        job.noPerson = true;
        throw 'No person found in the photo';
      }
      final face = s.faceMatch ? found.closeUp : null;
      // Keep the face close-up next to the photo so staff can check which
      // face was used for the face-match pass (not linked from any page).
      if (face != null) {
        await File(
          '${server.photosDir.path}/${job.id}_face.jpg',
        ).writeAsBytes(face);
      }
      final stylePrompt = buildStylePrompt(
        job.style,
        s,
        hasReference: ref != null,
      );

      final useQc = s.qcEnabled;
      final maxRounds = useQc ? 2 : 1;
      Uint8List? result;
      for (var round = 0; round < maxRounds; round++) {
        job.attempts = round + 1;
        if (round > 0) job._set(AiStatus.generating);
        result = await _generate(
          job,
          providers,
          (p) async => (stylePrompt, [await upload(p), ?ref]),
          s,
        );
        await job._setPreview(result);

        // Face-match pass: redraw the face to match the real guest while
        // keeping the style. If it fails, the first result is kept.
        if (face != null) {
          final styled = result;
          final first = job.provider!;
          try {
            job.faceMatching = true;
            job._set(AiStatus.generating);
            result = await _generate(
              job,
              [first, ...providers.where((p) => p != first)],
              (p) async => (buildFaceMatchPrompt(job.style), [styled, face]),
              s,
            );
            job.faceMatched = true;
            await job._setPreview(result);
          } catch (e) {
            debugPrint('AI job ${job.id}: face-match pass skipped: $e');
            result = styled;
            job.provider = first;
          } finally {
            job.faceMatching = false;
          }
        }

        if (!useQc) break;
        job._set(AiStatus.checking);
        final small = await compute(_smallJpegs, [
          await upload(job.provider!),
          result,
          ?ref,
        ]);
        final verdict = await ClaudeQcService.instance.verify(
          originalJpeg: small[0],
          resultJpeg: small[1],
          referenceJpeg: ref == null ? null : small[2],
          styleName: job.style.name,
          look: job.style.look,
          photoreal: job.style.photoreal,
        );
        job.qc = verdict;
        debugPrint('AI job ${job.id} round ${round + 1}: $verdict');
        if (verdict.pass) break;
        // Failed check: regenerate once; if the retry also fails, keep it
        // anyway (the booth must always give the visitor a picture).
      }

      final framed = await _brand(job.preview!, job.style, s);
      await server.framedFile(job.id).writeAsBytes(framed);
      await File(
        '${server.photosDir.path}/${job.id}_ai.jpg',
      ).writeAsBytes(result!);
      job.framed = await _decode(framed);
      debugPrint(
        'AI job ${job.id} done via ${job.provider}'
        '${job.faceMatched ? ' + face match' : ''} in '
        '${DateTime.now().difference(job.started).inSeconds}s',
      );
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

  static double _aspect(String provider) =>
      provider == 'openai' ? 2 / 3 : 3 / 4;

  /// Tries each provider in order (each with one automatic retry on
  /// network/server errors); the first image wins.
  Future<Uint8List> _generate(
    AiJob job,
    List<String> providers,
    Future<(String, List<Uint8List>)> Function(String provider) request,
    BoothSettings s,
  ) async {
    final errors = <String>[];
    for (final p in providers) {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (attempt > 0) await Future<void>.delayed(const Duration(seconds: 2));
        try {
          final (prompt, images) = await request(p);
          final out = switch (p) {
            'gemini' => await _gemini(job, prompt, images, s),
            'cloudflare' => await _cloudflare(job, prompt, images, s),
            _ => await _openai(job, prompt, images, s),
          };
          job.provider = p;
          return out;
        } on _RetryableError catch (e) {
          if (attempt == 1) errors.add(e.message);
        } catch (e) {
          errors.add('$e');
          break; // not retryable with this provider; try the next one
        }
      }
    }
    throw errors.length == 1 ? errors.first : errors.join(' | ');
  }

  // ------------------------------------------------------------------ Gemini

  /// Gemini (Nano Banana) image editing via the Interactions API.
  Future<Uint8List> _gemini(
    AiJob job,
    String prompt,
    List<Uint8List> images,
    BoothSettings s,
  ) async {
    final body = jsonEncode({
      'model': s.geminiModel,
      'input': [
        {'type': 'text', 'text': prompt},
        for (final im in images)
          {
            'type': 'image',
            'mime_type': 'image/jpeg',
            'data': base64Encode(im),
          },
      ],
      'response_format': {
        'type': 'image',
        'mime_type': 'image/jpeg',
        'aspect_ratio': '3:4',
        'image_size': s.geminiImageSize,
      },
    });
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(
        Uri.parse('$geminiBaseUrl/interactions'),
      );
      req.headers
        ..set('x-goog-api-key', s.geminiKey.trim())
        ..set('Api-Revision', geminiApiRevision)
        ..contentType = ContentType.json;
      final bytes = utf8.encode(body);
      req.contentLength = bytes.length;
      req.add(bytes);
      job._set(AiStatus.generating);
      final res = await req.close().timeout(_timeout);
      final text = await utf8.decodeStream(res).timeout(_timeout);
      if (res.statusCode != 200) {
        final msg = _apiError('Gemini', res.statusCode, text);
        // A free-tier key has zero image quota: retrying can't help.
        if (res.statusCode == 429 && text.contains('Free Tier')) {
          throw 'Gemini key has no image quota (free tier). '
              'Enable billing for this key in Google AI Studio.';
        }
        if (res.statusCode == 429 || res.statusCode >= 500) {
          throw _RetryableError(msg);
        }
        throw msg;
      }
      final image = geminiImageFrom(jsonDecode(text));
      if (image == null) {
        final said = geminiTextFrom(jsonDecode(text));
        throw 'The AI could not create this picture'
            '${said.isEmpty ? ' (it may have been blocked by safety filters)' : ': $said'}';
      }
      return image;
    } on TimeoutException {
      throw _RetryableError('AI took too long (timeout)');
    } on SocketException catch (e) {
      throw _RetryableError('No internet connection (${e.message})');
    } finally {
      client.close(force: true);
    }
  }

  /// Finds the output image in a Gemini response. Tolerant of both the
  /// Interactions format (`{"type":"image","data":...}` blocks inside
  /// `model_output` steps) and the older generateContent format
  /// (`inlineData.data`). Images inside "thought" steps are interim drafts
  /// and only used if nothing else is found.
  @visibleForTesting
  static Uint8List? geminiImageFrom(Object? json) {
    final found = <(String, bool)>[];
    void walk(Object? node, bool thought) {
      if (node is List) {
        for (final n in node) {
          walk(n, thought);
        }
      } else if (node is Map) {
        final t =
            thought || node['type'] == 'thought' || node['thought'] == true;
        final type = node['type'];
        final data = node['data'];
        if (type == 'image' && data is String && data.isNotEmpty) {
          found.add((data, t));
        }
        for (final k in ['inlineData', 'inline_data']) {
          final inline = node[k];
          if (inline is Map && inline['data'] is String) {
            found.add((inline['data'] as String, t));
          }
        }
        for (final v in node.values) {
          if (v is Map || v is List) walk(v, t);
        }
      }
    }

    walk(json, false);
    if (found.isEmpty) return null;
    final finals = found.where((f) => !f.$2).toList();
    return base64Decode((finals.isNotEmpty ? finals : found).last.$1);
  }

  /// Text the model returned (e.g. why it refused), outside thought steps.
  @visibleForTesting
  static String geminiTextFrom(Object? json) {
    final out = <String>[];
    void walk(Object? node, bool thought) {
      if (node is List) {
        for (final n in node) {
          walk(n, thought);
        }
      } else if (node is Map) {
        final t =
            thought || node['type'] == 'thought' || node['thought'] == true;
        if (!t && node['text'] is String) out.add(node['text'] as String);
        for (final v in node.values) {
          if (v is Map || v is List) walk(v, t);
        }
      }
    }

    walk(json, false);
    final text = out.join(' ').trim();
    return text.length > 200 ? '${text.substring(0, 200)}…' : text;
  }

  // -------------------------------------------------------------- Cloudflare

  /// Cloudflare Workers AI, FLUX.2 [klein]: multipart with the guest photo as
  /// input_image_0 and the template as input_image_1. Output 768x1024.
  Future<Uint8List> _cloudflare(
    AiJob job,
    String prompt,
    List<Uint8List> images,
    BoothSettings s,
  ) async {
    final fields = <String, String>{
      'prompt': prompt,
      'width': '768',
      'height': '1024',
    };
    final boundary = '----booth${DateTime.now().microsecondsSinceEpoch}';
    final body = BytesBuilder(copy: false);
    void add(String v) => body.add(utf8.encode(v));
    fields.forEach((k, v) {
      add(
        '--$boundary\r\nContent-Disposition: form-data; name="$k"\r\n\r\n$v\r\n',
      );
    });
    for (var k = 0; k < images.length; k++) {
      add(
        '--$boundary\r\nContent-Disposition: form-data; name="input_image_$k"; '
        'filename="image$k.jpg"\r\nContent-Type: image/jpeg\r\n\r\n',
      );
      body.add(images[k]);
      add('\r\n');
    }
    add('--$boundary--\r\n');

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.postUrl(
        Uri.parse(
          '$cloudflareBaseUrl/accounts/${s.cfAccountId.trim()}/ai/run/${s.cfModel.trim()}',
        ),
      );
      req.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer ${s.cfToken.trim()}')
        ..set(
          HttpHeaders.contentTypeHeader,
          'multipart/form-data; boundary=$boundary',
        );
      final bytes = body.takeBytes();
      req.contentLength = bytes.length;
      req.add(bytes);
      job._set(AiStatus.generating);
      final res = await req.close().timeout(_timeout);
      final text = await utf8.decodeStream(res).timeout(_timeout);
      if (res.statusCode != 200) {
        final msg = _apiError('Cloudflare', res.statusCode, text);
        // Free daily allowance used up: blocked until 00:00 UTC.
        if (text.toLowerCase().contains('neuron')) {
          throw 'Cloudflare free daily limit reached (resets 00:00 UTC). $msg';
        }
        // Cloudflare occasionally answers a valid request with a bare 400;
        // the same request succeeds on retry.
        if (res.statusCode == 400 ||
            res.statusCode == 429 ||
            res.statusCode >= 500) {
          throw _RetryableError(msg);
        }
        throw msg;
      }
      final json = jsonDecode(text);
      final b64 = json is Map
          ? ((json['result'] is Map ? json['result']['image'] : null) ??
                json['image'])
          : null;
      if (b64 is! String || b64.isEmpty) {
        throw 'The AI could not create this picture (no image returned)';
      }
      return base64Decode(b64);
    } on TimeoutException {
      throw _RetryableError('AI took too long (timeout)');
    } on SocketException catch (e) {
      throw _RetryableError('No internet connection (${e.message})');
    } finally {
      client.close(force: true);
    }
  }

  // ------------------------------------------------------------------ OpenAI

  /// POST /v1/images/edits with streaming partial images.
  Future<Uint8List> _openai(
    AiJob job,
    String prompt,
    List<Uint8List> images,
    BoothSettings s,
  ) async {
    final fields = <String, String>{
      'model': s.aiModel,
      'prompt': prompt,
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
    // Several input images (guest photo + template) use the image[] field.
    for (var k = 0; k < images.length; k++) {
      add(
        '--$boundary\r\nContent-Disposition: form-data; '
        'name="${images.length > 1 ? 'image[]' : 'image'}"; filename="image${k + 1}.jpg"\r\n'
        'Content-Type: image/jpeg\r\n\r\n',
      );
      body.add(images[k]);
      add('\r\n');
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
        final msg = _apiError('OpenAI', res.statusCode, text);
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
          throw _RetryableError(_apiError('OpenAI', 500, payload));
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

  String _apiError(String who, int code, String body) {
    // Find the first "message" anywhere (Google sometimes wraps errors in a
    // list, OpenAI uses {"error":{"message":...}}).
    String? find(Object? n) {
      if (n is Map) {
        final e = n['error'];
        if (e is Map && e['message'] is String) return e['message'] as String;
        if (n['message'] is String) return n['message'] as String;
        for (final v in n.values) {
          final m = find(v);
          if (m != null) return m;
        }
      } else if (n is List) {
        for (final v in n) {
          final m = find(v);
          if (m != null) return m;
        }
      }
      return null;
    }

    try {
      final msg = find(jsonDecode(body));
      if (msg != null) return '$who error $code: $msg';
    } catch (_) {}
    final snippet = body.trim();
    return snippet.isEmpty
        ? '$who error $code'
        : '$who error $code: ${snippet.length > 160 ? '${snippet.substring(0, 160)}…' : snippet}';
  }

  /// Quick check used by the settings screen: is the key valid and does it
  /// have access to the selected model?
  Future<String> testConnection(String provider) async {
    final s = BoothSettings.instance;
    if (provider == 'cloudflare') return _testCloudflare(s);
    final gemini = provider == 'gemini';
    final model = gemini ? s.geminiModel : s.aiModel;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(
        Uri.parse(
          '${gemini ? geminiBaseUrl : baseUrl}/models/${Uri.encodeComponent(model)}',
        ),
      );
      if (gemini) {
        req.headers.set('x-goog-api-key', s.geminiKey.trim());
      } else {
        req.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${s.openAiKey.trim()}',
        );
      }
      final res = await req.close().timeout(const Duration(seconds: 15));
      final text = await utf8.decodeStream(res);
      if (res.statusCode == 200) {
        return gemini
            ? '✔ Key valid, model "$model" available. Note: image generation '
                  'also needs billing enabled on this key (free-tier keys get '
                  '0 image quota).'
            : '✔ Connected. Model "$model" is available.';
      }
      return '✖ ${_apiError(gemini ? 'Gemini' : 'OpenAI', res.statusCode, text)}';
    } catch (e) {
      return '✖ $e';
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _testCloudflare(BoothSettings s) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(
        Uri.parse(
          '$cloudflareBaseUrl/accounts/${s.cfAccountId.trim()}/ai/models/search'
          '?search=${Uri.encodeComponent(s.cfModel.split('/').last)}',
        ),
      );
      req.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${s.cfToken.trim()}',
      );
      final res = await req.close().timeout(const Duration(seconds: 15));
      final text = await utf8.decodeStream(res);
      if (res.statusCode == 200) {
        final found = text.contains(s.cfModel.trim());
        return found
            ? '✔ Connected. Model "${s.cfModel}" is available. '
                  'Free plan: about 60 photos per day, then paused until 00:00 UTC.'
            : '✔ Token and account OK, but model "${s.cfModel}" was not found.';
      }
      return '✖ ${_apiError('Cloudflare', res.statusCode, text)} '
          '(token needs Workers AI Read + Edit on this account)';
    } catch (e) {
      return '✖ $e';
    } finally {
      client.close(force: true);
    }
  }

  /// Puts the AI image into the booth's event frame (drawn with dart:ui, so
  /// it works even after the visitor has left the screen).
  Future<Uint8List> _brand(ui.Image ai, AiStyle style, BoothSettings s) async {
    // Output canvas: 1080 wide, the AI image's aspect plus a bottom banner.
    const w = 1080.0;
    final border = w * 0.035;
    final innerW = w - border * 2;
    final innerH = innerW * ai.height / ai.width;
    final banner = w * 0.25;
    final h = border + innerH + banner;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final c2 = style.colors.last;

    // Frame background: MERGE FUTURE brand gradient (deep purple -> pink),
    // with a hint of the style colour at the top.
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(w * 0.6, h),
          [
            Color.lerp(c2, const Color(0xFF1E0A3C), 0.7)!,
            const Color(0xFF2E1065),
            const Color(0xFF6D28D9),
            const Color(0xFFDB2777),
          ],
          const [0, 0.45, 0.78, 1],
        ),
    );
    // Photo with rounded corners and a white keyline.
    final photoRect = Rect.fromLTWH(border, border, innerW, innerH);
    final rr = RRect.fromRectAndRadius(photoRect, Radius.circular(w * 0.03));
    c.save();
    c.clipRRect(rr);
    c.drawImageRect(
      ai,
      Rect.fromLTWH(0, 0, ai.width.toDouble(), ai.height.toDouble()),
      photoRect,
      Paint()..filterQuality = FilterQuality.high,
    );
    c.restore();
    c.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.006
        ..color = Colors.white,
    );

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
              ui.TextStyle(
                color: color,
                fontSize: size,
                fontWeight: weight,
                fontFamily: 'Outfit',
                fontVariations: [
                  ui.FontVariation('wght', weight.value.toDouble()),
                ],
                shadows: const [
                  Shadow(color: Color(0x88000000), blurRadius: 8),
                ],
              ),
            )
            ..addText(text);
      return b.build()..layout(ui.ParagraphConstraints(width: maxW));
    }

    // Style badge on the photo (top-left pill).
    final badge = para(
      'AI · ${style.name.toUpperCase()}',
      w * 0.03,
      FontWeight.w700,
      Colors.white,
      innerW * 0.8,
    );
    final bw = badge.longestLine + w * 0.05;
    final bh = badge.height + w * 0.025;
    final bRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(border + w * 0.03, border + w * 0.03, bw, bh),
      Radius.circular(bh / 2),
    );
    c.drawRRect(bRect, Paint()..color = const Color(0xAA000000));
    c.drawParagraph(
      badge,
      Offset(bRect.left + w * 0.025, bRect.top + w * 0.0125),
    );

    // Bottom banner: event name, hashtag, booth label.
    final top = border + innerH;
    final title = para(
      s.eventName,
      w * 0.07,
      FontWeight.w800,
      Colors.white,
      w - border * 2 - w * 0.05,
    );
    final sub = para(
      '${s.eventSubtitle}  ·  ${s.eventDetails}',
      w * 0.032,
      FontWeight.w600,
      Colors.white.withValues(alpha: 0.9),
      w - border * 2,
    );
    final tag = para(
      '${s.hashtag}  ·  AI PHOTO BOOTH',
      w * 0.027,
      FontWeight.w500,
      Colors.white.withValues(alpha: 0.7),
      w - border * 2,
    );
    final gap = w * 0.012;
    final block = title.height + sub.height + tag.height + gap * 2;
    final y0 = top + (banner - block) / 2;
    c.drawParagraph(title, Offset(border, y0));
    // Brand yellow dot after the event name.
    c.drawCircle(
      Offset(border + title.longestLine + w * 0.018, y0 + title.height * 0.72),
      w * 0.011,
      Paint()..color = const Color(0xFFFACC15),
    );
    c.drawParagraph(sub, Offset(border, y0 + title.height + gap));
    c.drawParagraph(
      tag,
      Offset(border, y0 + title.height + gap + sub.height + gap),
    );

    final out = await rec.endRecording().toImage(w.round(), h.round());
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
  _PrepJob(this.jpeg, this.turns, this.mirror);
  final Uint8List jpeg;
  final int turns;
  final bool mirror;
}

/// Upright + same rotate/mirror as on screen, long side max 1600 px.
Uint8List _prepareUpright(_PrepJob job) {
  var im = img.bakeOrientation(img.decodeImage(job.jpeg)!);
  if (job.turns % 4 != 0) {
    im = img.copyRotate(im, angle: 90 * (job.turns % 4));
  }
  if (job.mirror) im = img.flipHorizontal(im);
  final long = im.width > im.height ? im.width : im.height;
  if (long > 1600) {
    im = im.width > im.height
        ? img.copyResize(
            im,
            width: 1600,
            interpolation: img.Interpolation.cubic,
          )
        : img.copyResize(
            im,
            height: 1600,
            interpolation: img.Interpolation.cubic,
          );
  }
  return img.encodeJpg(im, quality: 92);
}

class _CropJob {
  _CropJob(this.jpeg, this.aspect, this.face);
  final Uint8List jpeg;
  final double aspect;

  /// Main face box, normalised 0..1 (null = centre crop).
  final Rect? face;
}

/// Crops to [aspect] with the face horizontally centred and at about 40%
/// of the height (classic portrait framing), max 1536 px tall.
Uint8List _cropUpload(_CropJob job) {
  var im = img.decodeImage(job.jpeg)!;
  final w = im.width, h = im.height;
  final f = job.face;
  final fx = f == null ? 0.5 : f.center.dx;
  final fy = f == null ? 0.5 : f.center.dy;
  if (w / h > job.aspect) {
    final cw = (h * job.aspect).round();
    final x = (fx * w - cw / 2).round().clamp(0, w - cw);
    im = img.copyCrop(im, x: x, y: 0, width: cw, height: h);
  } else if (w / h < job.aspect) {
    final ch = (w / job.aspect).round();
    final target = f == null ? (h - ch) / 2 : fy * h - ch * 0.4;
    final y = target.round().clamp(0, h - ch);
    im = img.copyCrop(im, x: 0, y: y, width: w, height: ch);
  }
  if (im.height > 1536) {
    im = img.copyResize(
      im,
      height: 1536,
      interpolation: img.Interpolation.cubic,
    );
  }
  return img.encodeJpg(im, quality: 90);
}

/// Template reference: decode any format, max 1024 px, JPEG.
Uint8List _prepareRef(Uint8List bytes) {
  var im = img.decodeImage(bytes);
  if (im == null) return bytes;
  im = img.bakeOrientation(im);
  final longSide = im.width > im.height ? im.width : im.height;
  if (longSide > 1024) {
    im = im.width > im.height
        ? img.copyResize(
            im,
            width: 1024,
            interpolation: img.Interpolation.cubic,
          )
        : img.copyResize(
            im,
            height: 1024,
            interpolation: img.Interpolation.cubic,
          );
  }
  return img.encodeJpg(im, quality: 90);
}

/// Downscaled copies (max 768 px) for the Claude check: faster, cheaper.
List<Uint8List> _smallJpegs(List<Uint8List> jpegs) => [
  for (final j in jpegs)
    () {
      var im = img.decodeImage(j)!;
      if (im.height > 768) im = img.copyResize(im, height: 768);
      return img.encodeJpg(im, quality: 85);
    }(),
];
