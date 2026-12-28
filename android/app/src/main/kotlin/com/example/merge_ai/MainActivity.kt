package com.example.merge_ai

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var hands: HandGestureRecognizer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val recognizer = HandGestureRecognizer(applicationContext)
        hands = recognizer
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "booth/hands")
            .setMethodCallHandler(recognizer)
    }

    override fun onDestroy() {
        hands?.close()
        hands = null
        super.onDestroy()
    }
}
