import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Booth settings, persisted so hardware tweaks (rotation/mirror/camera)
/// survive app restarts on the kiosk.
class BoothSettings extends ChangeNotifier {
  BoothSettings._();
  static final BoothSettings instance = BoothSettings._();

  late SharedPreferences _prefs;

  /// Built-in defaults from the local, git-ignored `secrets.json`, compiled
  /// in with `--dart-define-from-file=secrets.json` (see tool/build_apk.sh).
  /// Values entered on the staff screen override them. Overridable in tests.
  @visibleForTesting
  static Map<String, String> builtIn = const {
    'geminiKey': String.fromEnvironment('GEMINI_KEY'),
    'openAiKey': String.fromEnvironment('OPENAI_KEY'),
    'cfAccountId': String.fromEnvironment('CF_ACCOUNT_ID'),
    'cfToken': String.fromEnvironment('CF_TOKEN'),
    'anthropicKey': String.fromEnvironment('ANTHROPIC_KEY'),
    'aiProvider': String.fromEnvironment('AI_PROVIDER'),
  };

  /// Whether [name] (e.g. 'geminiKey') currently uses the built-in value.
  bool isBuiltIn(String name, String value) =>
      (builtIn[name] ?? '').isNotEmpty && value == builtIn[name];

  /// Saved value, or the built-in default when nothing was saved.
  String _secret(String name) {
    final saved = _prefs.getString(name) ?? '';
    return saved.trim().isNotEmpty ? saved : (builtIn[name] ?? '');
  }

  /// Built-in values are not copied into storage, so a new build with new
  /// secrets always takes effect.
  Future<void> _saveSecret(String name, String value) =>
      _prefs.setString(name, isBuiltIn(name, value) ? '' : value);

  /// Staff PIN, stored only as a salted SHA-256 hash.
  String _pinHash = '';
  String _pinSalt = '';
  bool get hasStaffPin => _pinHash.isNotEmpty;

  bool checkStaffPin(String pin) =>
      hasStaffPin && _hash(_pinSalt, pin) == _pinHash;

  Future<void> setStaffPin(String pin) async {
    final rnd = Random.secure();
    _pinSalt = base64Encode(List.generate(16, (_) => rnd.nextInt(256)));
    _pinHash = _hash(_pinSalt, pin);
    await _prefs.setString('staffPinSalt', _pinSalt);
    await _prefs.setString('staffPinHash', _pinHash);
  }

  Future<void> removeStaffPin() async {
    _pinHash = _pinSalt = '';
    await _prefs.remove('staffPinSalt');
    await _prefs.remove('staffPinHash');
  }

  static String _hash(String salt, String pin) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  String eventName = 'MERGE FUTURE';
  String hashtag = '#MergeFuture';
  String eventSubtitle = 'BUSINESS TECH EXPO 2027';
  String eventDetails = 'Jan 9–10 · Calicut Trade Centre';

  /// Tagline; the last word is drawn in the brand gradient.
  String tagline = 'Chase the Change.';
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
    'cloudflare' => cfAccountId.trim().isEmpty ? '' : cfToken.trim(),
    _ => '',
  };

  /// Providers to try, in order (main one first), that have a key.
  List<String> get providerOrder => [
    aiProvider,
    ...providers.where((p) => p != aiProvider),
  ].where((p) => keyFor(p).isNotEmpty).toList();

  bool get aiReady => providerOrder.isNotEmpty;

  /// Second AI pass that redraws the face to match the guest's real face.
  bool faceMatch = true;

  /// Optional Claude quality check of every AI result (separate key).
  String anthropicKey = '';
  bool aiQualityCheck = true;
  bool get qcEnabled => aiQualityCheck && anthropicKey.trim().isNotEmpty;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    _pinSalt = _prefs.getString('staffPinSalt') ?? '';
    _pinHash = _prefs.getString('staffPinHash') ?? '';
    eventName = _prefs.getString('eventName') ?? eventName;
    hashtag = _prefs.getString('hashtag') ?? hashtag;
    // Kiosks that saved the old placeholder name get the new event name.
    if (eventName == 'TECH FEST 2026') eventName = 'MERGE FUTURE';
    if (hashtag == '#TechFest2026') hashtag = '#MergeFuture';
    eventSubtitle = _prefs.getString('eventSubtitle') ?? eventSubtitle;
    eventDetails = _prefs.getString('eventDetails') ?? eventDetails;
    tagline = _prefs.getString('tagline') ?? tagline;
    countdownSeconds = _prefs.getInt('countdownSecs') ?? countdownSeconds;
    idleSeconds = _prefs.getInt('idleSeconds') ?? idleSeconds;
    cameraIndex = _prefs.getInt('cameraIndex') ?? cameraIndex;
    highResolution = _prefs.getBool('highResolution') ?? highResolution;
    previewTurns = _prefs.getInt('previewTurns') ?? previewTurns;
    previewMirror = _prefs.getBool('previewMirror') ?? previewMirror;
    photoTurns = _prefs.getInt('photoTurns') ?? photoTurns;
    photoMirror = _prefs.getBool('photoMirror') ?? photoMirror;
    final provider = _secret('aiProvider');
    aiProvider = providers.contains(provider) ? provider : aiProvider;
    geminiKey = _secret('geminiKey');
    geminiModel = _prefs.getString('geminiModel') ?? geminiModel;
    geminiImageSize = _prefs.getString('geminiImageSize') ?? geminiImageSize;
    cfAccountId = _secret('cfAccountId');
    cfToken = _secret('cfToken');
    cfModel = _prefs.getString('cfModel') ?? cfModel;
    openAiKey = _secret('openAiKey');
    aiModel = _prefs.getString('aiModel') ?? aiModel;
    aiQuality = _prefs.getString('aiQuality') ?? aiQuality;
    anthropicKey = _secret('anthropicKey');
    aiQualityCheck = _prefs.getBool('aiQualityCheck') ?? aiQualityCheck;
    faceMatch = _prefs.getBool('faceMatch') ?? faceMatch;
  }

  Future<void> update(void Function(BoothSettings s) change) async {
    change(this);
    await _prefs.setString('eventName', eventName);
    await _prefs.setString('hashtag', hashtag);
    await _prefs.setString('eventSubtitle', eventSubtitle);
    await _prefs.setString('eventDetails', eventDetails);
    await _prefs.setString('tagline', tagline);
    await _prefs.setInt('countdownSecs', countdownSeconds);
    await _prefs.setInt('idleSeconds', idleSeconds);
    await _prefs.setInt('cameraIndex', cameraIndex);
    await _prefs.setBool('highResolution', highResolution);
    await _prefs.setInt('previewTurns', previewTurns);
    await _prefs.setBool('previewMirror', previewMirror);
    await _prefs.setInt('photoTurns', photoTurns);
    await _prefs.setBool('photoMirror', photoMirror);
    await _prefs.setString('aiProvider', aiProvider);
    await _saveSecret('geminiKey', geminiKey);
    await _prefs.setString('geminiModel', geminiModel);
    await _prefs.setString('geminiImageSize', geminiImageSize);
    await _saveSecret('cfAccountId', cfAccountId);
    await _saveSecret('cfToken', cfToken);
    await _prefs.setString('cfModel', cfModel);
    await _saveSecret('openAiKey', openAiKey);
    await _prefs.setString('aiModel', aiModel);
    await _prefs.setString('aiQuality', aiQuality);
    await _saveSecret('anthropicKey', anthropicKey);
    await _prefs.setBool('aiQualityCheck', aiQualityCheck);
    await _prefs.setBool('faceMatch', faceMatch);
    notifyListeners();
  }
}
