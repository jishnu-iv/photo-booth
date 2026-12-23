import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/share_server.dart';
import '../templates/templates.dart';
import '../widgets.dart';

/// Renders the final framed image, saves it (plus the original) and shows a
/// QR code so the visitor can download both to their phone.
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.template,
    required this.photo,
    required this.image,
    this.cutout,
  });
  final BoothTemplate template;
  final File photo;
  final ImageProvider image;

  /// Person with background removed (for background-removal scenes).
  final ui.Image? cutout;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  final _boundaryKey = GlobalKey();
  String? _url;
  String? _error;
  bool _saving = true;

  @override
  void initState() {
    super.initState();
    // Wait for the frame to be laid out and painted before capturing it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _save());
  }

  Future<void> _save() async {
    try {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final boundary =
          _boundaryKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      // Boundary is laid out at canvas size, so pixelRatio 1 => 1080x1440 px.
      final image = await boundary.toImage(pixelRatio: 1.0);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();

      final server = ShareServer.instance;
      final id = DateTime.now().millisecondsSinceEpoch.toString();
      await server.framedFile(id).writeAsBytes(bytes!.buffer.asUint8List());
      await widget.photo.copy(server.originalFile(id).path);
      await server.refreshIp();
      if (!mounted) return;
      setState(() {
        _url = server.urlFor(id);
        _saving = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Saving failed: $e';
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 24),
            const Text(
              'Looking great! 🎉',
              style: TextStyle(fontSize: 48, fontWeight: FontWeight.w900),
            ),
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: FittedBox(
                  child: RepaintBoundary(
                    key: _boundaryKey,
                    child: TemplateCanvas(
                      template: widget.template,
                      photo:
                          widget.template.needsCutout && widget.cutout != null
                          ? BoothCutout(image: widget.cutout!)
                          : BoothPhoto(image: widget.image),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Row(
                  children: [
                    // Original photo
                    Expanded(
                      child: Column(
                        children: [
                          const Text(
                            'Original',
                            style: TextStyle(
                              fontSize: 22,
                              color: Colors.white70,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: AspectRatio(
                              aspectRatio: 3 / 4,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: BoothPhoto(image: widget.image),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    // QR / status
                    Expanded(child: _shareBox()),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
              child: BigButton(
                icon: Icons.done_all,
                label: 'Done',
                onTap: () => Navigator.of(context).popUntil((r) => r.isFirst),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _shareBox() {
    if (_saving) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
      );
    }
    if (_url == null) {
      return const Center(
        child: Text(
          'Saved ✔\n(No network, so no QR code. Ask staff for your photo.)',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20),
        ),
      );
    }
    return Column(
      children: [
        const Text(
          'Scan to download',
          style: TextStyle(fontSize: 22, color: Colors.white70),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: AspectRatio(
            aspectRatio: 1,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: QrImageView(data: _url!, padding: EdgeInsets.zero),
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Connect to the booth Wi-Fi first',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: Colors.white54),
        ),
      ],
    );
  }
}
