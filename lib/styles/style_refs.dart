import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'ai_styles.dart';

/// Template reference images ("Image 2" sent to the AI next to the guest's
/// photo, so costumes, poses and backdrops are copied faithfully).
///
/// Sources, later ones win:
/// 1. Bundled in the APK: `assets/styles/<style id>.jpg|png|webp`.
/// 2. On the device (no rebuild needed): the app's external files folder
///    `.../Android/data/<app id>/files/styles/`.
///
/// A picture whose name is not a built-in style id becomes a new
/// "Event Specials" style named after the file (e.g. `Company Mascot.jpg`).
class StyleRefs extends ChangeNotifier {
  StyleRefs._();
  static final StyleRefs instance = StyleRefs._();

  static const _exts = ['.jpg', '.jpeg', '.png', '.webp'];

  final _assets = <String, String>{}; // id -> asset key
  final _previews = <String, String>{}; // id -> sample image (display only)
  final _files = <String, File>{}; // id -> file on device
  final _custom = <AiStyle>[];
  final _cache = <String, Uint8List>{};

  /// Folder staff can copy reference images into (null off Android).
  Directory? folder;

  List<AiStyle> get customStyles => List.unmodifiable(_custom);
  List<AiStyle> get allStyles => [...kAiStyles, ..._custom];

  bool has(String id) => _assets.containsKey(id) || _files.containsKey(id);
  int get count => {..._assets.keys, ..._files.keys}.length;

  Future<void> init() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      for (final key in manifest.listAssets()) {
        final id = _idOf(key.split('/').last);
        if (id == null) continue;
        if (key.startsWith('assets/styles/')) _assets[id] = key;
        // Sample results shown on the style cards. Never sent to the AI, so
        // the sample person's face can't leak into a guest's picture.
        if (key.startsWith('assets/previews/')) _previews[id] = key;
      }
    } catch (_) {}
    try {
      if (Platform.isAndroid) {
        final ext = await getExternalStorageDirectory();
        if (ext != null) folder = Directory('${ext.path}/styles');
      }
    } catch (_) {}
    await rescan();
  }

  /// Re-reads the device folder (staff screen "Rescan" button).
  Future<void> rescan() async {
    final dir = folder;
    if (dir != null) {
      try {
        await dir.create(recursive: true);
      } catch (_) {}
      await scanDirectory(dir);
    } else {
      _rebuildCustom();
      notifyListeners();
    }
  }

  @visibleForTesting
  Future<void> scanDirectory(Directory dir) async {
    _files.clear();
    _cache.clear();
    try {
      final entries = dir.existsSync() ? dir.listSync() : <FileSystemEntity>[];
      for (final f in entries.whereType<File>()) {
        final id = _idOf(f.uri.pathSegments.last);
        if (id != null) _files[id] = f;
      }
    } catch (_) {}
    _rebuildCustom();
    notifyListeners();
  }

  void _rebuildCustom() {
    final builtIn = kAiStyles.map((s) => s.id).toSet();
    final ids = {
      ..._assets.keys,
      ..._files.keys,
    }.where((id) => !builtIn.contains(id)).toList()..sort();
    _custom
      ..clear()
      ..addAll(ids.map(_customStyle));
  }

  /// "company_mascot.jpg" -> id "company_mascot"; null if not an image.
  static String? _idOf(String name) {
    final lower = name.toLowerCase();
    final ext = _exts.where(lower.endsWith).firstOrNull;
    if (ext == null || name.startsWith('.')) return null;
    return name.substring(0, name.length - ext.length).trim();
  }

  static AiStyle _customStyle(String id) {
    final words = id
        .replaceAll(RegExp(r'[_\-]+'), ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1));
    final name = words.join(' ');
    const palettes = [
      [Color(0xFF7C3AED), Color(0xFF06B6D4)],
      [Color(0xFFDB2777), Color(0xFFF59E0B)],
      [Color(0xFF059669), Color(0xFF3B82F6)],
      [Color(0xFFEA580C), Color(0xFF9333EA)],
    ];
    return AiStyle(
      id: id,
      name: name.isEmpty ? 'Special' : name,
      category: StyleCategory.special,
      icon: Icons.star_rounded,
      colors: palettes[id.hashCode.abs() % palettes.length],
      tagline: 'Event special',
      look:
          'the exact template shown in the reference image: the same costume or outfit, '
          'pose, props, background, framing, colours and art style',
    );
  }

  /// Reference image bytes for a style, or null if it has none.
  Future<Uint8List?> bytesFor(AiStyle style) async {
    final cached = _cache[style.id];
    if (cached != null) return cached;
    Uint8List? bytes;
    try {
      final file = _files[style.id];
      if (file != null) {
        bytes = await file.readAsBytes();
      } else if (_assets[style.id] != null) {
        bytes = (await rootBundle.load(
          _assets[style.id]!,
        )).buffer.asUint8List();
      }
    } catch (_) {}
    if (bytes != null) _cache[style.id] = bytes;
    return bytes;
  }

  /// Card picture: the template reference if there is one, otherwise the
  /// bundled sample result, otherwise null (generated artwork is shown).
  ImageProvider? imageFor(AiStyle style, {int width = 480}) {
    final file = _files[style.id];
    final asset = _assets[style.id] ?? _previews[style.id];
    final ImageProvider? base = file != null
        ? FileImage(file)
        : asset != null
        ? AssetImage(asset)
        : null;
    return base == null ? null : ResizeImage(base, width: width);
  }

  /// Whether the style has a sample picture for its card.
  bool hasPreview(String id) => _previews.containsKey(id);
}
