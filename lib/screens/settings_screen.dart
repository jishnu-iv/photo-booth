import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/ai_service.dart';
import '../services/camera_service.dart';
import '../services/claude_qc_service.dart';
import '../services/settings.dart';
import '../services/share_server.dart';
import '../styles/ai_styles.dart';
import '../styles/style_refs.dart';
import '../widgets.dart';
import 'staff_gate.dart';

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
  late final _subtitle = TextEditingController(text: s.eventSubtitle);
  late final _details = TextEditingController(text: s.eventDetails);
  late final _tagline = TextEditingController(text: s.tagline);
  ImageProvider? _testShot;
  final _aiKey = TextEditingController();
  late final _aiModel = TextEditingController(text: s.aiModel);
  final _gKey = TextEditingController();
  late final _cfAccount = TextEditingController(text: s.cfAccountId);
  final _cfToken = TextEditingController();
  late final _cfModel = TextEditingController(text: s.cfModel);
  bool _showCfToken = false;
  late final _gModel = TextEditingController(text: s.geminiModel);
  bool _showKey = false;
  bool _showGKey = false;
  final _aiTest = <String, String>{};
  String? _aiTesting;
  final _claudeKey = TextEditingController();
  bool _showClaudeKey = false;
  String? _claudeTest;
  bool _claudeTesting = false;

  Future<void> _testClaude() async {
    await _saveClaude();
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

  /// New value if typed, otherwise keep the saved one.
  static String _keep(TextEditingController c, String saved) =>
      c.text.trim().isEmpty ? saved : c.text.trim();

  Future<void> _saveClaude() async {
    await _set((s) => s.anthropicKey = _keep(_claudeKey, s.anthropicKey));
    _claudeKey.clear();
  }

  Future<void> _saveAi() async {
    await _set((s) {
      s.openAiKey = _keep(_aiKey, s.openAiKey);
      s.aiModel = _aiModel.text.trim().isEmpty
          ? 'gpt-image-2.6-flare'
          : _aiModel.text.trim();
      s.geminiKey = _keep(_gKey, s.geminiKey);
      s.geminiModel = _gModel.text.trim().isEmpty
          ? 'gemini-nano-banana-3'
          : _gModel.text.trim();
      s.cfAccountId = _cfAccount.text.trim();
      s.cfToken = _keep(_cfToken, s.cfToken);
      s.cfModel = _cfModel.text.trim().isEmpty
          ? '@cf/black-forest-labs/flux-2-klein-4b'
          : _cfModel.text.trim();
    });
    for (final c in [_aiKey, _gKey, _cfToken]) {
      c.clear();
    }
  }

  Future<void> _testAi(String provider) async {
    await _saveAi();
    setState(() {
      _aiTesting = provider;
      _aiTest.remove(provider);
    });
    final r = await AiService.instance.testConnection(provider);
    if (mounted) {
      setState(() {
        _aiTest[provider] = r;
        _aiTesting = null;
      });
    }
  }

  Widget _testResult(String provider) {
    final r = _aiTest[provider];
    if (r == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        r,
        style: TextStyle(
          color: r.startsWith('✔') ? Colors.greenAccent : Colors.redAccent,
        ),
      ),
    );
  }

  /// Key input. A saved key is never shown again: the field only says that
  /// a key is saved (last 4 characters) and accepts a replacement. The eye
  /// button only reveals what is being typed now.
  Widget _keyField(
    TextEditingController c,
    String label,
    String hint,
    bool show,
    VoidCallback toggle, {
    String saved = '',
    VoidCallback? onRemove,
    bool builtIn = false,
  }) {
    final has = saved.trim().isNotEmpty;
    final tail = has && saved.trim().length > 4
        ? saved.trim().substring(saved.trim().length - 4)
        : '';
    return TextField(
      controller: c,
      obscureText: !show,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: has
            ? '$label · ${builtIn ? 'built-in' : 'saved'} (ends in …$tail)'
            : label,
        hintText: has ? 'Type a new key to replace it' : hint,
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Show what I type',
              icon: Icon(show ? Icons.visibility_off : Icons.visibility),
              onPressed: toggle,
            ),
            if (has && onRemove != null)
              IconButton(
                tooltip: 'Remove saved key',
                icon: const Icon(Icons.delete_outline),
                onPressed: onRemove,
              ),
          ],
        ),
      ),
    );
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
    try {
      final x = await cam.takePicture();
      final img = BoothPhoto.provider(File(x.path), width: 800);
      if (!mounted) return;
      await precacheImage(img, context);
      setState(() => _testShot = img);
    } catch (e) {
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
            TextField(
              controller: _subtitle,
              decoration: const InputDecoration(
                labelText: 'Subtitle (e.g. BUSINESS TECH EXPO 2027)',
              ),
            ),
            TextField(
              controller: _details,
              decoration: const InputDecoration(
                labelText:
                    'Date & venue (e.g. Jan 9–10 · Calicut Trade Centre)',
              ),
            ),
            TextField(
              controller: _tagline,
              decoration: const InputDecoration(
                labelText: 'Tagline (last word gets the brand gradient)',
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: () => _set((s) {
                  s.eventName = _event.text;
                  s.hashtag = _tag.text;
                  s.eventSubtitle = _subtitle.text;
                  s.eventDetails = _details.text;
                  s.tagline = _tagline.text;
                }),
                child: const Text('Save text'),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Countdown: '),
                for (final n in [3, 5, 7])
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

            _section('AI image generation'),
            const Text(
              'Needs internet. The main provider is used first; if it fails, the '
              'booth automatically tries the others that have a key.',
            ),
            const SizedBox(height: 8),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              children: [
                const Text('Main provider: '),
                for (final (id, label) in [
                  ('gemini', 'Google Gemini'),
                  ('openai', 'OpenAI'),
                  ('cloudflare', 'Cloudflare FLUX'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: s.aiProvider == id,
                      onSelected: (_) => _set((s) => s.aiProvider = id),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              s.aiReady
                  ? 'Will use: ${s.providerOrder.join(' → then ')}'
                  : 'No key entered yet: the booth cannot start.',
              style: TextStyle(
                color: s.aiReady ? Colors.greenAccent : Colors.orangeAccent,
              ),
            ),

            const SizedBox(height: 16),
            const Text(
              'Google Gemini (Nano Banana)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            _keyField(
              _gKey,
              'Gemini API key (Google AI Studio)',
              'AIza...',
              _showGKey,
              () => setState(() => _showGKey = !_showGKey),
              saved: s.geminiKey,
              builtIn: s.isBuiltIn('geminiKey', s.geminiKey),
              onRemove: () => _set((s) => s.geminiKey = ''),
            ),
            TextField(
              controller: _gModel,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Gemini model'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in [
                  'gemini-nano-banana-3',
                  'gemini-3.1-flash-image',
                  'gemini-3-pro-image',
                ])
                  ActionChip(
                    label: Text(m),
                    onPressed: () => setState(() => _gModel.text = m),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Image size: '),
                for (final q in ['1K', '2K'])
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(q),
                      selected: s.geminiImageSize == q,
                      onSelected: (_) => _set((s) => s.geminiImageSize = q),
                    ),
                  ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: _aiTesting != null
                      ? null
                      : () => _testAi('gemini'),
                  child: Text(
                    _aiTesting == 'gemini' ? 'Testing…' : 'Test Gemini',
                  ),
                ),
              ],
            ),
            _testResult('gemini'),

            const SizedBox(height: 16),
            const Text(
              'OpenAI',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            _keyField(
              _aiKey,
              'OpenAI API key',
              'sk-...',
              _showKey,
              () => setState(() => _showKey = !_showKey),
              saved: s.openAiKey,
              builtIn: s.isBuiltIn('openAiKey', s.openAiKey),
              onRemove: () => _set((s) => s.openAiKey = ''),
            ),
            TextField(
              controller: _aiModel,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'OpenAI model'),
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
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: _aiTesting != null
                      ? null
                      : () => _testAi('openai'),
                  child: Text(
                    _aiTesting == 'openai' ? 'Testing…' : 'Test OpenAI',
                  ),
                ),
              ],
            ),
            _testResult('openai'),

            const SizedBox(height: 16),
            const Text(
              'Cloudflare Workers AI (FLUX.2)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            const Text(
              'Free plan: about 60 photos per day (10,000 Neurons), then paused until '
              '00:00 UTC, never charged. Token needs Workers AI Read + Edit.',
            ),
            TextField(
              controller: _cfAccount,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Account ID'),
            ),
            _keyField(
              _cfToken,
              'Workers AI API token',
              'cfut_...',
              _showCfToken,
              () => setState(() => _showCfToken = !_showCfToken),
              saved: s.cfToken,
              builtIn: s.isBuiltIn('cfToken', s.cfToken),
              onRemove: () => _set((s) => s.cfToken = ''),
            ),
            TextField(
              controller: _cfModel,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Model'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in [
                  '@cf/black-forest-labs/flux-2-klein-4b',
                  '@cf/black-forest-labs/flux-2-klein-9b',
                ])
                  ActionChip(
                    label: Text(m.split('/').last),
                    onPressed: () => setState(() => _cfModel.text = m),
                  ),
                OutlinedButton(
                  onPressed: _aiTesting != null
                      ? null
                      : () => _testAi('cloudflare'),
                  child: Text(
                    _aiTesting == 'cloudflare' ? 'Testing…' : 'Test Cloudflare',
                  ),
                ),
              ],
            ),
            _testResult('cloudflare'),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: _saveAi,
                child: const Text('Save AI settings'),
              ),
            ),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Face match pass (recommended)'),
              subtitle: const Text(
                'After the style is created, a second AI pass redraws the face to match '
                'the guest\'s real face (close-up found on the device). Doubles AI usage; '
                'skipped for group photos.',
              ),
              value: s.faceMatch,
              onChanged: (v) => _set((s) => s.faceMatch = v),
            ),

            _section('Template reference images'),
            ListenableBuilder(
              listenable: StyleRefs.instance,
              builder: (_, _) {
                final refs = StyleRefs.instance;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Optional but recommended: a picture per style showing the exact costume, '
                      'pose and backdrop. It is sent to the AI as image 2 next to the guest '
                      'photo, so results match the template much more closely.\n'
                      'Name each file after the style id (e.g. neon_samurai.jpg). Any other '
                      'picture becomes a new "Event Specials" style named after the file.',
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      'Device folder: ${refs.folder?.path ?? '-'}\n'
                      'Copy with: adb push <file> "${refs.folder?.path ?? '<folder>'}/"',
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${refs.count} reference image(s) found · '
                      '${refs.customStyles.length} event special(s)',
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final st in refs.allStyles)
                          Chip(
                            avatar: Icon(
                              refs.has(st.id)
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              size: 18,
                              color: refs.has(st.id)
                                  ? Colors.greenAccent
                                  : Colors.white38,
                            ),
                            label: Text(
                              st.category == StyleCategory.special
                                  ? '⭐ ${st.id}'
                                  : st.id,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => refs.rescan(),
                      child: const Text('Rescan folder'),
                    ),
                  ],
                );
              },
            ),

            _section('AI quality check (Claude)'),
            const Text(
              'Optional. Claude reviews every AI result (person still recognisable, '
              'no extra people, no warped faces or hands, matches the style, '
              'family-friendly) and triggers one automatic retry if it fails. '
              'Claude only checks; it does not edit images.',
            ),
            _keyField(
              _claudeKey,
              'Anthropic API key',
              'sk-ant-...',
              _showClaudeKey,
              () => setState(() => _showClaudeKey = !_showClaudeKey),
              saved: s.anthropicKey,
              builtIn: s.isBuiltIn('anthropicKey', s.anthropicKey),
              onRemove: () => _set((s) => s.anthropicKey = ''),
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
                  onPressed: _saveClaude,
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
                  onPressed: () async {
                    await StaffGate.change(context);
                    if (mounted) setState(() {});
                  },
                  child: Text(
                    s.hasStaffPin
                        ? 'Change staff PIN'
                        : 'Set staff PIN (optional)',
                  ),
                ),
                if (s.hasStaffPin)
                  OutlinedButton(
                    onPressed: () async {
                      await s.removeStaffPin();
                      if (mounted) setState(() {});
                    },
                    child: const Text('Remove staff PIN'),
                  ),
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
