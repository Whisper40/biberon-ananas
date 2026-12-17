package com.biberon.biberon_ananas

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onStart() {
        super.onStart()
        isVisible = true
    }

    override fun onStop() {
        isVisible = false
        super.onStop()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "biberon/pumping")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "schedule" -> {
                        requestMissingPermissions()
                        // Première mesure du bruit au lancement du tirage ; elle
                        // sert aux annonces qui sonnent application fermée.
                        AmbientNoise.measure(applicationContext) {}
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
                    "ambient" -> {
                        val level = AmbientNoise.lastLevel(applicationContext)
                        result.success(
                            level?.let {
                                mapOf(
                                    "decibels" to it.decibels,
                                    "label" to it.label,
                                    "percent" to Math.round(it.volumeRatio(PumpingAlarms.isQuietHours()) * 100).toInt(),
                                    "measuredAtMillis" to it.measuredAt,
                                )
                            },
                        )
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

    private fun requestMissingPermissions() {
        val missing = buildList {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
            ) {
                add(Manifest.permission.POST_NOTIFICATIONS)
            }
            if (!AmbientNoise.hasPermission(this@MainActivity)) add(Manifest.permission.RECORD_AUDIO)
        }
        if (missing.isNotEmpty()) requestPermissions(missing.toTypedArray(), PERMISSIONS_REQUEST)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        // Micro tout juste autorisé au lancement d'un tirage : on mesure aussitôt.
        if (requestCode == PERMISSIONS_REQUEST && AmbientNoise.hasPermission(this)) {
            AmbientNoise.measure(applicationContext) {}
        }
    }

    companion object {
        private const val PERMISSIONS_REQUEST = 4200

        /** Application à l'écran : le micro n'est accessible qu'à ce moment-là. */
        @Volatile
        var isVisible = false
            private set
    }
}
