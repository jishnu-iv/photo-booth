import 'dart:io';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'services/camera_service.dart';
import 'services/settings.dart';

/// The captured photo, with the rotation/mirror fixes from settings applied.
/// Fills (cover) whatever box it is placed in.
class BoothPhoto extends StatelessWidget {
  const BoothPhoto({super.key, required this.image});
  final ImageProvider image;

  static ImageProvider provider(File file, {int width = 1440}) =>
      ResizeImage(FileImage(file), width: width, policy: ResizeImagePolicy.fit);

  @override
  Widget build(BuildContext context) {
    final s = BoothSettings.instance;
    return SizedBox.expand(
      child: ClipRect(
        child: Transform.flip(
          flipX: s.photoMirror,
          child: RotatedBox(
            quarterTurns: s.photoTurns,
            child: Image(
              image: image,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              gaplessPlayback: true,
            ),
          ),
        ),
      ),
    );
  }
}

/// The person cut out of the photo (transparent background), with the same
/// rotation/mirror fixes as [BoothPhoto]. Fills (cover) its box.
class BoothCutout extends StatelessWidget {
  const BoothCutout({super.key, required this.image});
  final ui.Image image;

  @override
  Widget build(BuildContext context) {
    final s = BoothSettings.instance;
    return SizedBox.expand(
      child: ClipRect(
        child: Transform.flip(
          flipX: s.photoMirror,
          child: RotatedBox(
            quarterTurns: s.photoTurns,
            child: RawImage(
              image: image,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      ),
    );
  }
}

/// Live camera preview filling the box (cover), with rotation/mirror fixes.
class BoothCameraView extends StatelessWidget {
  const BoothCameraView({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        CameraService.instance,
        BoothSettings.instance,
      ]),
      builder: (context, _) {
        final cam = CameraService.instance;
        final s = BoothSettings.instance;
        final c = cam.controller;
        if (cam.error != null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                cam.error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, color: Colors.redAccent),
              ),
            ),
          );
        }
        if (c == null || !c.value.isInitialized) {
          return const Center(child: CircularProgressIndicator());
        }
        // In portrait, CameraPreview lays itself out at 1/aspectRatio.
        final ar = c.value.aspectRatio;
        return ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: Transform.flip(
              flipX: s.previewMirror,
              child: RotatedBox(
                quarterTurns: s.previewTurns,
                child: SizedBox(
                  width: 1000,
                  height: 1000 * ar,
                  child: CameraPreview(c),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Big rounded gradient button for touch kiosks.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.secondary = false,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: secondary ? Colors.white12 : null,
              gradient: secondary
                  ? null
                  : const LinearGradient(
                      colors: [Color(0xFF7C3AED), Color(0xFF06B6D4)],
                    ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 34, color: Colors.white),
                  const SizedBox(width: 14),
                ],
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
