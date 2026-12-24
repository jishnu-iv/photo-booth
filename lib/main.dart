import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'screens/attract_screen.dart';
import 'services/camera_service.dart';
import 'services/gesture_service.dart';
import 'services/idle.dart';
import 'services/settings.dart';
import 'services/share_server.dart';
import 'ui/hud.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Kiosk basics: portrait, fullscreen, screen never sleeps.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  WakelockPlus.enable();

  await BoothSettings.instance.load();
  await ShareServer.instance.start();
  GestureService.instance.attach();

  runApp(const PhotoBoothApp());
}

class PhotoBoothApp extends StatefulWidget {
  const PhotoBoothApp({super.key});

  @override
  State<PhotoBoothApp> createState() => _PhotoBoothAppState();
}

class _PhotoBoothAppState extends State<PhotoBoothApp>
    with WidgetsBindingObserver {
  Timer? _idle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resetIdle();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idle?.cancel();
    super.dispose();
  }

  /// If nobody touches the screen for a while, go back to the start screen
  /// so the next visitor never sees someone else's photo.
  void _resetIdle() {
    _idle?.cancel();
    _idle = Timer(Duration(seconds: BoothSettings.instance.idleSeconds), () {
      if (idleHolds > 0) return _resetIdle();
      navigatorKey.currentState?.popUntil((r) => r.isFirst);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Release the camera when backgrounded, grab it again when back.
    if (state == AppLifecycleState.paused) {
      CameraService.instance.release();
    } else if (state == AppLifecycleState.resumed) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      CameraService.instance.init();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Photo Booth',
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Rajdhani',
        colorScheme: ColorScheme.fromSeed(
          seedColor: Hud.cyan,
          brightness: Brightness.dark,
          primary: Hud.cyan,
          secondary: Hud.magenta,
          surface: const Color(0xFF0A1020),
        ),
        scaffoldBackgroundColor: Hud.bg,
      ),
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _resetIdle(),
        child: _DesignScale(child: child!),
      ),
      home: const AttractScreen(),
    );
  }
}

/// Lays the whole UI out on a fixed-width design canvas and scales it to the
/// real screen, so it looks identical on a phone, an emulator or a big TV.
class _DesignScale extends StatelessWidget {
  const _DesignScale({required this.child});
  final Widget child;

  /// UI sizes in this app are designed for a ~720 dp wide portrait screen.
  static const designWidth = 720.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.isEmpty) return child;
    final scale = mq.size.width / designWidth;
    final size = mq.size / scale;
    return FittedBox(
      fit: BoxFit.contain,
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(
        size: size,
        child: MediaQuery(
          data: mq.copyWith(
            size: size,
            padding: mq.padding / scale,
            viewPadding: mq.viewPadding / scale,
            viewInsets: mq.viewInsets / scale,
            devicePixelRatio: mq.devicePixelRatio * scale,
          ),
          child: child,
        ),
      ),
    );
  }
}
