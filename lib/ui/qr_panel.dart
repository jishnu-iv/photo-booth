import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'hud.dart';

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
