package com.tabloom.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        TabloomAudioPlugin(AudioEngine(applicationContext))
            .register(flutterEngine.dartExecutor.binaryMessenger)
        PdfPlugin(applicationContext).register(flutterEngine.dartExecutor.binaryMessenger)
    }
}
