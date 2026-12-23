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
  int countdownSeconds = 3;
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

  /// OpenAI image generation. Key is typed in by staff on the hidden settings
  /// screen and stored only on this device (never compiled into the APK).
  /// Touchless control: wave to start, raise hand to take the photo.
  bool gesturesEnabled = true;

  String openAiKey = '';
  String aiModel = 'gpt-image-2.6-flare';
  String aiQuality = 'medium';

  bool get aiEnabled => openAiKey.trim().isNotEmpty;

  /// Paste the original person back over the AI result, so the person is
  /// guaranteed unchanged and only background/colours come from the AI.
  bool aiIdentityLock = true;

  /// Optional Claude quality check of every AI result (separate key).
  String anthropicKey = '';
  bool aiQualityCheck = true;
  bool get qcEnabled => aiQualityCheck && anthropicKey.trim().isNotEmpty;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    eventName = _prefs.getString('eventName') ?? eventName;
    hashtag = _prefs.getString('hashtag') ?? hashtag;
    countdownSeconds = _prefs.getInt('countdownSeconds') ?? countdownSeconds;
    idleSeconds = _prefs.getInt('idleSeconds') ?? idleSeconds;
    cameraIndex = _prefs.getInt('cameraIndex') ?? cameraIndex;
    highResolution = _prefs.getBool('highResolution') ?? highResolution;
    previewTurns = _prefs.getInt('previewTurns') ?? previewTurns;
    previewMirror = _prefs.getBool('previewMirror') ?? previewMirror;
    photoTurns = _prefs.getInt('photoTurns') ?? photoTurns;
    photoMirror = _prefs.getBool('photoMirror') ?? photoMirror;
    gesturesEnabled = _prefs.getBool('gesturesEnabled') ?? gesturesEnabled;
    openAiKey = _prefs.getString('openAiKey') ?? openAiKey;
    aiModel = _prefs.getString('aiModel') ?? aiModel;
    aiQuality = _prefs.getString('aiQuality') ?? aiQuality;
    aiIdentityLock = _prefs.getBool('aiIdentityLock') ?? aiIdentityLock;
    anthropicKey = _prefs.getString('anthropicKey') ?? anthropicKey;
    aiQualityCheck = _prefs.getBool('aiQualityCheck') ?? aiQualityCheck;
  }

  Future<void> update(void Function(BoothSettings s) change) async {
    change(this);
    await _prefs.setString('eventName', eventName);
    await _prefs.setString('hashtag', hashtag);
    await _prefs.setInt('countdownSeconds', countdownSeconds);
    await _prefs.setInt('idleSeconds', idleSeconds);
    await _prefs.setInt('cameraIndex', cameraIndex);
    await _prefs.setBool('highResolution', highResolution);
    await _prefs.setInt('previewTurns', previewTurns);
    await _prefs.setBool('previewMirror', previewMirror);
    await _prefs.setInt('photoTurns', photoTurns);
    await _prefs.setBool('photoMirror', photoMirror);
    await _prefs.setBool('gesturesEnabled', gesturesEnabled);
    await _prefs.setString('openAiKey', openAiKey);
    await _prefs.setString('aiModel', aiModel);
    await _prefs.setString('aiQuality', aiQuality);
    await _prefs.setBool('aiIdentityLock', aiIdentityLock);
    await _prefs.setString('anthropicKey', anthropicKey);
    await _prefs.setBool('aiQualityCheck', aiQualityCheck);
    notifyListeners();
  }
}
