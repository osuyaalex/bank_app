package com.alexosuya.bankal

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // The Dart side is `WidgetBridge`. The figures themselves travel
        // through shared preferences, which Dart writes; this channel only
        // asks for a redraw, and handles the two things Dart cannot do alone.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bankal/widget")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "refresh" -> {
                        MonthSpendWidget.refresh(applicationContext)
                        result.success(null)
                    }
                    "isInstalled" -> result.success(MonthSpendWidget.isInstalled(applicationContext))
                    "requestPin" -> result.success(MonthSpendWidget.requestPin(applicationContext))
                    else -> result.notImplemented()
                }
            }
    }
}
