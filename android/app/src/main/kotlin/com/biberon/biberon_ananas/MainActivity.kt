package com.biberon.biberon_ananas

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "biberon/pumping")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "schedule" -> {
                        requestNotificationPermission()
                        PumpingAlarms.schedule(
                            applicationContext,
                            call.argument<Number>("startMillis")!!.toLong(),
                            call.argument<Number>("preparationMillis")!!.toLong(),
                            call.argument<Number>("pumpingMillis")!!.toLong(),
                            call.argument<Number>("halfwayMillis")!!.toLong(),
                        )
                        result.success(null)
                    }
                    "cancel" -> {
                        PumpingAlarms.cancel(applicationContext)
                        result.success(null)
                    }
                    "keepScreenOn" -> {
                        if (call.argument<Boolean>("enabled") == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4200)
        }
    }
}
