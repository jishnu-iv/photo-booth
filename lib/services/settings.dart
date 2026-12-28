import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Booth settings, persisted so hardware tweaks (rotation/mirror/camera)
/// survive app restarts on the kiosk.
class BoothSettings extends ChangeNotifier {
  BoothSettings._();
  static final BoothSettings instance = BoothSettings._();

  late SharedPreferences _prefs;

  String eventName = 'TECH FEST 2026';
  String hashtag = '#TechFest2026';
  int countdownSeconds = 5;
  int idleSeconds = 60;

  /// Index into availableCameras(); -1 = auto (external > front > back).
  int cameraIndex = -1;
  bool highResolution = false;

  /// Hardware fix-ups. USB cameras on rotated signage screens often come out
  /// sideways or un-mirrored, so these are adjustable from the settings screen.
  int previewTurns = 0;
  bool previewMirror = false;
  int photoTurns = 0;
  bool photoMirror = false;

  /// AI image providers. Keys are typed in by staff on the hidden settings
  /// screen and stored only on this device (never compiled into the APK).
  /// [aiProvider] is tried first; the other one (if it has a key) is the
  /// automatic backup when the first fails.
  String aiProvider = 'gemini'; // 'gemini' | 'openai' | 'cloudflare'

  String geminiKey = '';
  String geminiModel = 'gemini-nano-banana-3';
  String geminiImageSize = '1K'; // '1K' | '2K'

  String openAiKey = '';
  String aiModel = 'gpt-image-2.6-flare';
  String aiQuality = 'medium';

  /// Cloudflare Workers AI (FLUX.2). Free daily allowance, then blocked
  /// until 00:00 UTC (never charged on the free plan).
  String cfAccountId = '';
  String cfToken = '';
  String cfModel = '@cf/black-forest-labs/flux-2-klein-4b';

  static const providers = ['gemini', 'openai', 'cloudflare'];

  String keyFor(String provider) => switch (provider) {
    'gemini' => geminiKey.trim(),
    'openai' => openAiKey.trim(),
    'cloudflare' =>
      cfAccountId.trim().isEmpty ? '' : cfToken.trim(),
    _ => '',
  };

  /// Providers to try, in order (main one first), that have a key.
  List<String> get providerOrder => [
    aiProvider,
    ...providers.where((p) => p != aiProvider),
  ].where((p) => keyFor(p).isNotEmpty).toList();

  bool get aiReady => providerOrder.isNotEmpty;

  /// Optional Claude quality check of every AI result (separate key).
  String anthropicKey = '';
  bool aiQualityCheck = true;
  bool get qcEnabled => aiQualityCheck && anthropicKey.trim().isNotEmpty;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    eventName = _prefs.getString('eventName') ?? eventName;
    hashtag = _prefs.getString('hashtag') ?? hashtag;
    countdownSeconds = _prefs.getInt('countdownSecs') ?? countdownSeconds;
    idleSeconds = _prefs.getInt('idleSeconds') ?? idleSeconds;
    cameraIndex = _prefs.getInt('cameraIndex') ?? cameraIndex;
    highResolution = _prefs.getBool('highResolution') ?? highResolution;
    previewTurns = _prefs.getInt('previewTurns') ?? previewTurns;
    previewMirror = _prefs.getBool('previewMirror') ?? previewMirror;
    photoTurns = _prefs.getInt('photoTurns') ?? photoTurns;
    photoMirror = _prefs.getBool('photoMirror') ?? photoMirror;
    aiProvider = _prefs.getString('aiProvider') ?? aiProvider;
    geminiKey = _prefs.getString('geminiKey') ?? geminiKey;
    geminiModel = _prefs.getString('geminiModel') ?? geminiModel;
    geminiImageSize = _prefs.getString('geminiImageSize') ?? geminiImageSize;
    cfAccountId = _prefs.getString('cfAccountId') ?? cfAccountId;
    cfToken = _prefs.getString('cfToken') ?? cfToken;
    cfModel = _prefs.getString('cfModel') ?? cfModel;
    openAiKey = _prefs.getString('openAiKey') ?? openAiKey;
    aiModel = _prefs.getString('aiModel') ?? aiModel;
    aiQuality = _prefs.getString('aiQuality') ?? aiQuality;
    anthropicKey = _prefs.getString('anthropicKey') ?? anthropicKey;
    aiQualityCheck = _prefs.getBool('aiQualityCheck') ?? aiQualityCheck;
  }

  Future<void> update(void Function(BoothSettings s) change) async {
    change(this);
    await _prefs.setString('eventName', eventName);
    await _prefs.setString('hashtag', hashtag);
    await _prefs.setInt('countdownSecs', countdownSeconds);
    await _prefs.setInt('idleSeconds', idleSeconds);
    await _prefs.setInt('cameraIndex', cameraIndex);
    await _prefs.setBool('highResolution', highResolution);
    await _prefs.setInt('previewTurns', previewTurns);
    await _prefs.setBool('previewMirror', previewMirror);
    await _prefs.setInt('photoTurns', photoTurns);
    await _prefs.setBool('photoMirror', photoMirror);
    await _prefs.setString('aiProvider', aiProvider);
    await _prefs.setString('geminiKey', geminiKey);
    await _prefs.setString('geminiModel', geminiModel);
    await _prefs.setString('geminiImageSize', geminiImageSize);
    await _prefs.setString('cfAccountId', cfAccountId);
    await _prefs.setString('cfToken', cfToken);
    await _prefs.setString('cfModel', cfModel);
    await _prefs.setString('openAiKey', openAiKey);
    await _prefs.setString('aiModel', aiModel);
    await _prefs.setString('aiQuality', aiQuality);
    await _prefs.setString('anthropicKey', anthropicKey);
    await _prefs.setBool('aiQualityCheck', aiQualityCheck);
    notifyListeners();
  }
}
