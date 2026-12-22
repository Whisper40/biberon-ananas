package com.biberon.biberon_ananas

import android.Manifest
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    /** Dernière séance planifiée, relancée si le micro vient d'être autorisé. */
    private var lastSchedule: ((measure: Boolean) -> Unit)? = null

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
                        val start = call.argument<Number>("startMillis")!!.toLong()
                        val preparation = call.argument<Number>("preparationMillis")!!.toLong()
                        val pumping = call.argument<Number>("pumpingMillis")!!.toLong()
                        // Un réglage ± 1 min en cours de séance ne relance ni la
                        // mesure du bruit ni les demandes d'autorisation.
                        val initial = call.argument<Boolean>("initial") == true
                        val schedule = { measure: Boolean ->
                            if (measure) AmbientNoise.measure(applicationContext) {}
                            PumpingAlarms.schedule(applicationContext, start, preparation, pumping)
                        }
                        lastSchedule = schedule
                        if (initial) requestMissingPermissions()
                        schedule(initial)
                        result.success(null)
                    }
                    "testAnnouncement" -> {
                        requestMissingPermissions()
                        PumpingAlarms.playTestAnnouncement(applicationContext)
                        result.success(null)
                    }
                    "cancel" -> {
                        lastSchedule = null
                        PumpingAlarms.cancel(applicationContext)
                        result.success(null)
                    }
                    "ambient" -> {
                        val level = AmbientNoise.lastLevel(applicationContext)
                        val hour = java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY)
                        result.success(
                            level?.let {
                                mapOf(
                                    "decibels" to it.decibels,
                                    "label" to it.ambience.label,
                                    "percent" to appliedPercent(AnnouncementVolume.ratio(it.decibels, hour)),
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

    /** Volume réellement appliqué, une fois arrondi au cran du téléphone. */
    private fun appliedPercent(ratio: Double): Int = try {
        val max = getSystemService(AudioManager::class.java).getStreamMaxVolume(AudioManager.STREAM_ALARM)
        Math.round(AnnouncementVolume.streamIndex(ratio, max) * 100.0 / max).toInt()
    } catch (_: Exception) {
        Math.round(ratio * 100).toInt()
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
        // Micro tout juste autorisé au lancement d'un tirage : on relance la
        // planification pour mesurer aussitôt et garder le micro pendant la séance.
        val microphone = permissions.indexOf(Manifest.permission.RECORD_AUDIO)
        if (requestCode == PERMISSIONS_REQUEST && grantResults.getOrNull(microphone) == PackageManager.PERMISSION_GRANTED) {
            lastSchedule?.invoke(true)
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
