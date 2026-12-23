import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Tiny HTTP server running on the kiosk itself.
///
/// Works WITHOUT internet: visitors' phones only need to be on the same
/// Wi-Fi/hotspot as the screen. The QR code points to
/// `http://<screen-ip>:8080/p/<id>`.
///
///   /            gallery of all photos (handy for organisers)
///   `/p/<id>`   page for one visitor (framed + original, download buttons)
///   `/f/<file>` raw image file
class ShareServer {
  ShareServer._();
  static final ShareServer instance = ShareServer._();

  static const port = 8080;
  HttpServer? _server;
  late Directory photosDir;
  String? ip;

  Future<void> start() async {
    final docs = await getApplicationDocumentsDirectory();
    photosDir = Directory('${docs.path}/booth_photos');
    await photosDir.create(recursive: true);
    await refreshIp();
    try {
      _server = await HttpServer.bind(InternetAddress.anyIPv4, port);
      _server!.listen(_handle, onError: (_) {});
    } catch (_) {
      _server = null;
    }
  }

  bool get running => _server != null;

  Future<void> refreshIp() async {
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      // Prefer Wi-Fi / Ethernet / hotspot interfaces over mobile data etc.
      ifaces.sort((a, b) => _rank(a.name).compareTo(_rank(b.name)));
      ip = ifaces.isEmpty ? null : ifaces.first.addresses.first.address;
    } catch (_) {
      ip = null;
    }
  }

  int _rank(String name) {
    if (name.startsWith('wlan') || name.startsWith('ap')) return 0;
    if (name.startsWith('eth')) return 1;
    if (name.startsWith('swlan')) return 0; // Samsung hotspot
    return 5;
  }

  String? urlFor(String id) => ip == null ? null : 'http://$ip:$port/p/$id';
  String? get galleryUrl => ip == null ? null : 'http://$ip:$port/';

  File framedFile(String id) => File('${photosDir.path}/${id}_framed.png');
  File originalFile(String id) => File('${photosDir.path}/${id}_original.jpg');
  File aiPendingFile(String id) => File('${photosDir.path}/${id}_ai.pending');
  File aiErrorFile(String id) => File('${photosDir.path}/${id}_ai.error');

  Future<void> _handle(HttpRequest req) async {
    final res = req.response;
    try {
      final path = req.uri.path;
      if (path == '/' || path.isEmpty) {
        _html(res, _galleryPage());
      } else if (path.startsWith('/p/')) {
        final id = _safe(path.substring(3));
        if (framedFile(id).existsSync()) {
          _html(res, _photoPage(id));
        } else if (aiPendingFile(id).existsSync()) {
          _html(res, _aiPendingPage(id));
        } else if (aiErrorFile(id).existsSync()) {
          _html(res, _aiFailedPage(id));
        } else {
          res.statusCode = HttpStatus.notFound;
          _html(res, _page('Not found', '<p>Photo not found.</p>'));
        }
      } else if (path.startsWith('/f/')) {
        final name = _safe(path.substring(3));
        final file = File('${photosDir.path}/$name');
        if (!file.existsSync()) {
          res.statusCode = HttpStatus.notFound;
        } else {
          res.headers.contentType = name.endsWith('.png')
              ? ContentType('image', 'png')
              : ContentType('image', 'jpeg');
          if (req.uri.queryParameters.containsKey('dl')) {
            res.headers.set(
              'Content-Disposition',
              'attachment; filename="$name"',
            );
          }
          await res.addStream(file.openRead());
        }
      } else {
        res.statusCode = HttpStatus.notFound;
      }
    } catch (_) {
      res.statusCode = HttpStatus.internalServerError;
    }
    await res.close();
  }

  String _safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9_.\-]'), '');

  void _html(HttpResponse res, String body) {
    res.headers.contentType = ContentType.html;
    res.write(body);
  }

  String _photoPage(String id) => _page('Your photo', '''
<h1>Your Booth Photo 📸</h1>
<img src="/f/${id}_framed.png">
<a class="btn" href="/f/${id}_framed.png?dl=1">⬇ Download framed photo</a>
<h2>Original</h2>
<img src="/f/${id}_original.jpg">
<a class="btn alt" href="/f/${id}_original.jpg?dl=1">⬇ Download original</a>
<p class="hint">Tip: you can also long-press the image and choose “Save image”.</p>
''');

  /// Shown while the AI image is still generating. Refreshes itself, so the
  /// visitor can scan the QR immediately and walk away.
  String _aiPendingPage(String id) => _page('Creating your AI photo', '''
<h1>✨ Creating your AI photo…</h1>
<div class="spinner"></div>
<p class="hint">This usually takes 20–60 seconds. Keep this page open, it updates automatically.</p>
<h2>Original</h2>
<img src="/f/${id}_original.jpg">
<a class="btn alt" href="/f/${id}_original.jpg?dl=1">⬇ Download original</a>
<script>setTimeout(function(){location.reload()},3000)</script>
''');

  String _aiFailedPage(String id) => _page('Your photo', '''
<h1>Sorry, the AI image could not be created 😕</h1>
<p class="hint">Here is your original photo:</p>
<img src="/f/${id}_original.jpg">
<a class="btn" href="/f/${id}_original.jpg?dl=1">⬇ Download original</a>
''');

  String _galleryPage() {
    final files =
        photosDir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('_framed.png'))
            .toList()
          ..sort((a, b) => b.path.compareTo(a.path));
    final items = files.map((f) {
      final name = f.uri.pathSegments.last;
      final id = name.replaceAll('_framed.png', '');
      return '<a href="/p/$id"><img src="/f/$name" loading="lazy"></a>';
    }).join();
    return _page(
      'Gallery',
      '<h1>Booth Gallery (${files.length})</h1><div class="grid">$items</div>',
    );
  }

  String _page(String title, String body) =>
      '''
<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>$title</title>
<style>
body{margin:0;padding:16px;font-family:system-ui,sans-serif;background:#0b0f1a;color:#fff;text-align:center}
img{width:100%;max-width:600px;border-radius:12px;display:block;margin:12px auto}
.btn{display:inline-block;padding:14px 22px;margin:4px 0 24px;border-radius:999px;background:linear-gradient(90deg,#7c3aed,#06b6d4);color:#fff;text-decoration:none;font-weight:700}
.alt{background:#334155}.hint{color:#94a3b8;font-size:14px}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(140px,1fr));gap:8px}
.grid img{margin:0}\n.spinner{width:56px;height:56px;margin:24px auto;border:6px solid #334155;border-top-color:#06b6d4;border-radius:50%;animation:s 1s linear infinite}@keyframes s{to{transform:rotate(360deg)}}
</style></head><body>$body</body></html>''';
}
