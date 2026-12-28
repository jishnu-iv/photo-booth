import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/ai_service.dart';
import '../services/camera_service.dart';
import '../services/claude_qc_service.dart';
import '../services/gesture_service.dart';
import '../services/settings.dart';
import '../services/share_server.dart';
import '../widgets.dart';

/// Hidden staff screen (long-press top-right corner of the start screen).
/// Use it on the real hardware to check camera, orientation and network.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final s = BoothSettings.instance;
  final cam = CameraService.instance;
  late final _event = TextEditingController(text: s.eventName);
  late final _tag = TextEditingController(text: s.hashtag);
  ImageProvider? _testShot;
  late final _aiKey = TextEditingController(text: s.openAiKey);
  late final _aiModel = TextEditingController(text: s.aiModel);
  bool _showKey = false;
  String? _aiTest;
  bool _aiTesting = false;
  late final _claudeKey = TextEditingController(text: s.anthropicKey);
  bool _showClaudeKey = false;
  String? _claudeTest;
  bool _claudeTesting = false;

  Future<void> _testClaude() async {
    await _set((s) => s.anthropicKey = _claudeKey.text.trim());
    setState(() {
      _claudeTesting = true;
      _claudeTest = null;
    });
    final r = await ClaudeQcService.instance.testConnection();
    if (mounted) {
      setState(() {
        _claudeTest = r;
        _claudeTesting = false;
      });
    }
  }

  Future<void> _saveAi() => _set((s) {
    s.openAiKey = _aiKey.text.trim();
    s.aiModel = _aiModel.text.trim().isEmpty
        ? 'gpt-image-2.6-flare'
        : _aiModel.text.trim();
  });

  Future<void> _testAi() async {
    await _saveAi();
    setState(() {
      _aiTesting = true;
      _aiTest = null;
    });
    final r = await AiService.instance.testConnection();
    if (mounted) {
      setState(() {
        _aiTest = r;
        _aiTesting = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    ShareServer.instance.refreshIp().then(
      (_) => mounted ? setState(() {}) : null,
    );
  }

  Future<void> _set(
    void Function(BoothSettings s) f, {
    bool restartCamera = false,
  }) async {
    await s.update(f);
    if (restartCamera) await cam.init(force: true);
    if (mounted) setState(() {});
  }

  Future<void> _takeTest() async {
    await GestureService.instance.pause();
    try {
      final x = await cam.takePicture();
      GestureService.instance.resume();
      final img = BoothPhoto.provider(File(x.path), width: 800);
      if (!mounted) return;
      await precacheImage(img, context);
      setState(() => _testShot = img);
    } catch (e) {
      GestureService.instance.resume();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final server = ShareServer.instance;
    final screen = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Booth settings / hardware test')),
      body: ListenableBuilder(
        listenable: cam,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _section('Device'),
            Text(
              'Screen: ${screen.width.toInt()}x${screen.height.toInt()} dp '
              '(${(screen.width * dpr).toInt()}x${(screen.height * dpr).toInt()} px), '
              '${screen.height > screen.width ? 'PORTRAIT ✔' : 'LANDSCAPE ✖ (rotate display in Android settings)'}',
            ),

            _section('Camera'),
            if (cam.error != null)
              Text(cam.error!, style: const TextStyle(color: Colors.redAccent)),
            Text(
              'Found ${cam.cameras.length} camera(s). In use: '
              '${cam.current?.name ?? '-'} (${cam.current?.lensDirection.name ?? '-'})'
              '${cam.isReady ? ', ${cam.controller!.value.previewSize?.width.toInt()}x${cam.controller!.value.previewSize?.height.toInt()}' : ''}',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Auto'),
                  selected: s.cameraIndex == -1,
                  onSelected: (_) =>
                      _set((s) => s.cameraIndex = -1, restartCamera: true),
                ),
                for (var i = 0; i < cam.cameras.length; i++)
                  ChoiceChip(
                    label: Text('#$i ${cam.cameras[i].lensDirection.name}'),
                    selected: s.cameraIndex == i,
                    onSelected: (_) =>
                        _set((s) => s.cameraIndex = i, restartCamera: true),
                  ),
                FilterChip(
                  label: const Text('High resolution'),
                  selected: s.highResolution,
                  onSelected: (v) =>
                      _set((s) => s.highResolution = v, restartCamera: true),
                ),
                ActionChip(
                  label: const Text('Restart camera'),
                  onPressed: () => cam.init(force: true),
                ),
              ],
            ),

            _section('Orientation fix'),
            const Text(
              'Live preview should look like a mirror. Take a test shot: it should be upright.',
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 420,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        const Text('Live preview'),
                        const Expanded(
                          child: AspectRatio(
                            aspectRatio: 3 / 4,
                            child: BoothCameraView(),
                          ),
                        ),
                        _rotateRow(
                          s.previewTurns,
                          s.previewMirror,
                          (t) => _set((s) => s.previewTurns = t),
                          (m) => _set((s) => s.previewMirror = m),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        const Text('Test shot'),
                        Expanded(
                          child: AspectRatio(
                            aspectRatio: 3 / 4,
                            child: _testShot == null
                                ? Center(
                                    child: FilledButton(
                                      onPressed: cam.isReady ? _takeTest : null,
                                      child: const Text('Take test shot'),
                                    ),
                                  )
                                : GestureDetector(
                                    onTap: _takeTest,
                                    child: BoothPhoto(image: _testShot!),
                                  ),
                          ),
                        ),
                        _rotateRow(
                          s.photoTurns,
                          s.photoMirror,
                          (t) => _set((s) => s.photoTurns = t),
                          (m) => _set((s) => s.photoMirror = m),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            _section('Hand gestures'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Wave to start, raise hand to take photo'),
              subtitle: const Text('Turn off if the TV box is too slow'),
              value: s.gesturesEnabled,
              onChanged: (v) => _set((s) => s.gesturesEnabled = v),
            ),
            ListenableBuilder(
              listenable: GestureService.instance,
              builder: (_, _) {
                final g = GestureService.instance;
                final t = g.tracker;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: _SkeletonView(g)),
                    const SizedBox(height: 8),
                    Text(
                      'Frame: ${g.frameInfo} · people found: ${g.lastPoseCount}',
                    ),
                    Text(
                      'Status: ${g.status} · ${g.fps.toStringAsFixed(1)} fps\n'
                      'Person in front: ${t.personPresent ? 'YES' : 'no'} · '
                      'Hand raised: ${t.handRaised ? 'YES (${(t.raiseProgress * 100).round()}%)' : 'no'}\n'
                      'Thumbs-up model: ${g.handModel}\n'
                      'Test: stand ~1–2 m away, raise a hand above your shoulder. '
                      'If "Hand raised" never shows YES, fix the test-shot rotation above.',
                    ),
                  ],
                );
              },
            ),

            _section('Event text'),
            TextField(
              controller: _event,
              decoration: const InputDecoration(labelText: 'Event name'),
              onSubmitted: (v) => _set((s) => s.eventName = v),
            ),
            TextField(
              controller: _tag,
              decoration: const InputDecoration(labelText: 'Hashtag'),
              onSubmitted: (v) => _set((s) => s.hashtag = v),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: () => _set((s) {
                  s.eventName = _event.text;
                  s.hashtag = _tag.text;
                }),
                child: const Text('Save text'),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Countdown: '),
                for (final n in [3, 5])
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text('${n}s'),
                      selected: s.countdownSeconds == n,
                      onSelected: (_) => _set((s) => s.countdownSeconds = n),
                    ),
                  ),
                const SizedBox(width: 24),
                const Text('Idle reset: '),
                for (final n in [30, 60, 120])
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text('${n}s'),
                      selected: s.idleSeconds == n,
                      onSelected: (_) => _set((s) => s.idleSeconds = n),
                    ),
                  ),
              ],
            ),

            _section('AI image generation (OpenAI)'),
            const Text(
              'Leave the key empty to hide the AI styles. Needs internet.',
            ),
            TextField(
              controller: _aiKey,
              obscureText: !_showKey,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'OpenAI API key',
                hintText: 'sk-...',
                suffixIcon: IconButton(
                  icon: Icon(
                    _showKey ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () => setState(() => _showKey = !_showKey),
                ),
              ),
            ),
            TextField(
              controller: _aiModel,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Model'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in [
                  'gpt-image-2.6-flare',
                  'gpt-image-2.6-sunburst',
                ])
                  ActionChip(
                    label: Text(m),
                    onPressed: () => setState(() => _aiModel.text = m),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Quality: '),
                for (final q in ['low', 'medium', 'high'])
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(q),
                      selected: s.aiQuality == q,
                      onSelected: (_) => _set((s) => s.aiQuality = q),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  onPressed: _saveAi,
                  child: const Text('Save AI settings'),
                ),
                OutlinedButton(
                  onPressed: _aiTesting ? null : _testAi,
                  child: Text(_aiTesting ? 'Testing…' : 'Test connection'),
                ),
              ],
            ),
            if (_aiTest != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _aiTest!,
                  style: TextStyle(
                    color: _aiTest!.startsWith('✔')
                        ? Colors.greenAccent
                        : Colors.redAccent,
                  ),
                ),
              ),

            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Keep person 100% original (identity lock)'),
              subtitle: const Text(
                'Pastes the real person back over the AI result; AI only changes background + colours',
              ),
              value: s.aiIdentityLock,
              onChanged: (v) => _set((s) => s.aiIdentityLock = v),
            ),

            _section('AI quality check (Claude)'),
            const Text(
              'Optional. Claude reviews every AI result against the rules '
              '(same face, nothing added, no artefacts) and triggers one automatic retry '
              'if it fails. Claude only checks; it does not edit images.',
            ),
            TextField(
              controller: _claudeKey,
              obscureText: !_showClaudeKey,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Anthropic API key',
                hintText: 'sk-ant-...',
                suffixIcon: IconButton(
                  icon: Icon(
                    _showClaudeKey ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () =>
                      setState(() => _showClaudeKey = !_showClaudeKey),
                ),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Run quality check'),
              value: s.aiQualityCheck,
              onChanged: (v) => _set((s) => s.aiQualityCheck = v),
            ),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: () =>
                      _set((s) => s.anthropicKey = _claudeKey.text.trim()),
                  child: const Text('Save Claude key'),
                ),
                OutlinedButton(
                  onPressed: _claudeTesting ? null : _testClaude,
                  child: Text(_claudeTesting ? 'Testing…' : 'Test Claude'),
                ),
              ],
            ),
            if (_claudeTest != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _claudeTest!,
                  style: TextStyle(
                    color: _claudeTest!.startsWith('✔')
                        ? Colors.greenAccent
                        : Colors.redAccent,
                  ),
                ),
              ),

            _section('Sharing (local Wi-Fi)'),
            Text(
              'Server: ${server.running ? 'running on port ${ShareServer.port}' : 'NOT running'}\n'
              'IP: ${server.ip ?? 'no network'}\n'
              'Photos folder: ${server.photosDir.path}',
            ),
            if (server.galleryUrl != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(8),
                    child: QrImageView(
                      data: server.galleryUrl!,
                      size: 160,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      'Scan with a phone on the same Wi-Fi to test.\n'
                      'Gallery of all photos: ${server.galleryUrl}',
                    ),
                  ),
                ],
              ),
            ],

            _section('App'),
            Wrap(
              spacing: 12,
              children: [
                OutlinedButton(
                  onPressed: () => SystemNavigator.pop(),
                  child: const Text('Exit app'),
                ),
              ],
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _section(String t) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 8),
    child: Text(
      t,
      style: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: Color(0xFF06B6D4),
      ),
    ),
  );

  Widget _rotateRow(
    int turns,
    bool mirror,
    ValueChanged<int> onTurns,
    ValueChanged<bool> onMirror,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Rotate',
          onPressed: () => onTurns((turns + 1) % 4),
          icon: const Icon(Icons.rotate_right),
        ),
        Text('${turns * 90}°'),
        const SizedBox(width: 12),
        FilterChip(
          label: const Text('Mirror'),
          selected: mirror,
          onSelected: onMirror,
        ),
      ],
    );
  }
}

/// What the gesture detector sees: shoulders (cyan), wrists (pink), the
/// "hand raised" line (dashed) and the minimum-size zone.
class _SkeletonView extends StatelessWidget {
  const _SkeletonView(this.g);
  final GestureService g;

  @override
  Widget build(BuildContext context) {
    final size = g.uprightSize.isEmpty ? const Size(720, 1280) : g.uprightSize;
    return Container(
      width: 220,
      height: 220 * size.height / size.width,
      decoration: BoxDecoration(
        color: Colors.black,
        border: Border.all(color: Colors.white24),
      ),
      child: CustomPaint(
        painter: _SkeletonPainter(g.lastBody, size, g.tracker),
      ),
    );
  }
}

class _SkeletonPainter extends CustomPainter {
  _SkeletonPainter(this.b, this.frame, this.t);
  final BodyPoints? b;
  final Size frame;
  final GestureTracker t;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / frame.width, sy = size.height / frame.height;
    Offset m(Offset p) => Offset(p.dx * sx, p.dy * sy);
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: b == null ? 'no person' : (t.handRaised ? 'HAND UP ✋' : 'person'),
        style: const TextStyle(color: Colors.white70, fontSize: 14),
      ),
    )..layout();
    tp.paint(canvas, const Offset(6, 6));
    final body = b;
    if (body == null) return;
    final ls = m(body.leftShoulder), rs = m(body.rightShoulder);
    final line = Paint()
      ..color = const Color(0xFF22D3EE)
      ..strokeWidth = 4;
    canvas.drawLine(ls, rs, line);
    for (final p in [ls, rs]) {
      canvas.drawCircle(p, 7, Paint()..color = const Color(0xFF22D3EE));
    }
    // Hand must go above this line to count as raised.
    final sw = (body.leftShoulder - body.rightShoulder).distance;
    final y = m(
      Offset(0, (body.leftShoulder.dy + body.rightShoulder.dy) / 2 - 0.5 * sw),
    ).dy;
    for (var x = 0.0; x < size.width; x += 12) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x + 6, y),
        Paint()
          ..color = Colors.white38
          ..strokeWidth = 2,
      );
    }
    for (final (w, sh) in [(body.leftWrist, ls), (body.rightWrist, rs)]) {
      if (w == null) continue;
      final p = m(w);
      canvas.drawLine(
        sh,
        p,
        Paint()
          ..color = const Color(0x88FF2BD6)
          ..strokeWidth = 3,
      );
      canvas.drawCircle(p, 9, Paint()..color = const Color(0xFFFF2BD6));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
