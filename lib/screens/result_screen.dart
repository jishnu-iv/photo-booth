import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/share_server.dart';
import '../templates/templates.dart';
import '../ui/hud.dart';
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
      body: HudBackground(
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 32),
              Text('IMAGE READY', style: Hud.display(40, glowColor: Hud.cyan)),
              const SizedBox(height: 10),
              _saving
                  ? const HudTag('Rendering…', color: Hud.amber, blink: true)
                  : const HudTag('Render complete', color: Hud.green),
              Expanded(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: kCanvasSize.width / kCanvasSize.height,
                      child: Container(
                        decoration: ShapeDecoration(
                          color: Colors.black,
                          shape: Hud.shape(cut: 28),
                          shadows: [
                            BoxShadow(
                              color: Hud.cyan.withValues(alpha: 0.45),
                              blurRadius: 32,
                            ),
                          ],
                        ),
                        foregroundDecoration: ShapeDecoration(
                          shape: Hud.shape(
                            cut: 28,
                            side: Hud.cyan.withValues(alpha: 0.9),
                            width: 3,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: FittedBox(
                          child: RepaintBoundary(
                            key: _boundaryKey,
                            child: TemplateCanvas(
                              template: widget.template,
                              photo:
                                  widget.template.needsCutout &&
                                      widget.cutout != null
                                  ? BoothCutout(image: widget.cutout!)
                                  : BoothPhoto(image: widget.image),
                            ),
                          ),
                        ),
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
                      Expanded(child: OriginalPanel(image: widget.image)),
                      const SizedBox(width: 24),
                      Expanded(
                        child: HudPanel(
                          color: Hud.magenta,
                          padding: const EdgeInsets.all(14),
                          child: _shareBox(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 40),
                child: BigButton(
                  icon: Icons.done_all,
                  label: 'Done',
                  onTap: () => Navigator.of(context).popUntil((r) => r.isFirst),
                ),
              ),
            ],
          ),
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
        child: Text(_error!, style: Hud.label(18, color: Colors.redAccent)),
      );
    }
    if (_url == null) {
      return Center(
        child: Text(
          'Saved ✔\n(No network, so no QR code. Ask staff for your photo.)',
          textAlign: TextAlign.center,
          style: Hud.label(20),
        ),
      );
    }
    return QrPanelContent(
      url: _url!,
      title: 'SCAN TO DOWNLOAD',
      footer: 'Connect to the booth Wi-Fi first',
    );
  }
}

/// "ORIGINAL" panel showing the untouched photo.
class OriginalPanel extends StatelessWidget {
  const OriginalPanel({super.key, required this.image});
  final ImageProvider image;

  @override
  Widget build(BuildContext context) {
    return HudPanel(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Text(
            'ORIGINAL',
            style: Hud.label(
              20,
              color: Hud.cyan,
              weight: FontWeight.w700,
              spacing: 4,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 3 / 4,
                child: Hud.clip(BoothPhoto(image: image), cut: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// QR code with a title (and optional footer) for HUD panels.
class QrPanelContent extends StatelessWidget {
  const QrPanelContent({
    super.key,
    required this.url,
    required this.title,
    this.footer,
  });
  final String url;
  final String title;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: Hud.label(
            20,
            color: Hud.magenta,
            weight: FontWeight.w700,
            spacing: 3,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: ShapeDecoration(
                  color: Colors.white,
                  shape: Hud.shape(cut: 12),
                ),
                child: QrImageView(data: url, padding: EdgeInsets.zero),
              ),
            ),
          ),
        ),
        if (footer != null) ...[
          const SizedBox(height: 6),
          Text(
            footer!,
            textAlign: TextAlign.center,
            style: Hud.label(16, color: Hud.dim),
          ),
        ],
      ],
    );
  }
}
