package com.biberon.biberon_ananas

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import kotlin.concurrent.thread
import kotlin.math.log10
import kotlin.math.sqrt

/**
 * Mesure le bruit ambiant au micro pendant un court instant pour régler le
 * volume des annonces : calme 30 %, normal 50 %, bruyant 70 % (40 % au plus
 * entre 23 h et 7 h). Rien n'est enregistré : seul le niveau est conservé.
 */
object AmbientNoise {
    /** Ambiance mesurée : niveau approximatif en dB et volume d'annonce associé. */
    data class Level(val decibels: Double, val measuredAt: Long) {
        val label: String
            get() = when {
                decibels < QUIET_BELOW_DB -> "calme"
                decibels < LOUD_FROM_DB -> "normale"
                else -> "bruyante"
            }

        fun volumeRatio(quietHours: Boolean): Double {
            val ratio = when {
                decibels < QUIET_BELOW_DB -> 0.3
                decibels < LOUD_FROM_DB -> 0.5
                else -> 0.7
            }
            return if (quietHours) minOf(ratio, NIGHT_MAX_RATIO) else ratio
        }
    }

    const val QUIET_BELOW_DB = 45.0
    const val LOUD_FROM_DB = 65.0
    const val NIGHT_MAX_RATIO = 0.4
    const val MEASURE_MS = 1_200L

    /** Une mesure plus ancienne ne reflète plus l'ambiance (séance terminée). */
    private const val MAX_AGE_MS = 2 * 60 * 60 * 1000L

    /**
     * Le micro n'est pas calibré : on s'appuie sur la norme Android (CDD), où un
     * son de 90 dB SPL donne une amplitude RMS de 2 500 sur 32 768 en
     * reconnaissance vocale, soit environ -22 dBFS.
     */
    private const val SPL_OFFSET_DB = 112.0
    private const val SAMPLE_RATE = 16_000
    private const val PREFS = "biberon_ambient_noise"
    private const val KEY_DB = "decibels"
    private const val KEY_AT = "measured_at"

    fun hasPermission(context: Context): Boolean =
        context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    /**
     * Android coupe le micro (silence) aux applications en arrière-plan : on ne
     * mesure que si l'application est à l'écran, sinon la pièce paraîtrait calme.
     */
    fun canMeasureNow(context: Context): Boolean = MainActivity.isVisible && hasPermission(context)

    /** Mesure en tâche de fond ; [onResult] est appelé sur le fil principal (null si impossible). */
    fun measure(context: Context, onResult: (Level?) -> Unit) {
        val appContext = context.applicationContext
        val main = Handler(Looper.getMainLooper())
        if (!canMeasureNow(appContext)) {
            main.post { onResult(null) }
            return
        }
        thread(name = "biberon-ambient-noise") {
            val level = recordDecibels()?.let { Level(it, System.currentTimeMillis()) }
            if (level != null) save(appContext, level)
            main.post { onResult(level) }
        }
    }

    fun lastLevel(context: Context): Level? {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!prefs.contains(KEY_DB)) return null
        val level = Level(prefs.getFloat(KEY_DB, 0f).toDouble(), prefs.getLong(KEY_AT, 0L))
        return if (System.currentTimeMillis() - level.measuredAt > MAX_AGE_MS) null else level
    }

    private fun save(context: Context, level: Level) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putFloat(KEY_DB, level.decibels.toFloat())
            .putLong(KEY_AT, level.measuredAt)
            .apply()
    }

    @SuppressLint("MissingPermission")
    private fun recordDecibels(): Double? {
        var record: AudioRecord? = null
        return try {
            val minBuffer = AudioRecord.getMinBufferSize(
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
            )
            if (minBuffer <= 0) return null
            // Reconnaissance vocale : pas de contrôle automatique du gain, le
            // niveau mesuré suit donc le bruit réel.
            record = AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                maxOf(minBuffer, SAMPLE_RATE / 5 * 2),
            )
            if (record.state != AudioRecord.STATE_INITIALIZED) return null
            record.startRecording()
            val buffer = ShortArray(SAMPLE_RATE / 10)
            val total = (SAMPLE_RATE * MEASURE_MS / 1000).toInt()
            // Les premiers instants sont souvent parasités par l'ouverture du micro.
            val skip = SAMPLE_RATE / 10
            var read = 0
            var counted = 0L
            var sumSquares = 0.0
            while (read < total + skip) {
                val count = record.read(buffer, 0, buffer.size)
                if (count <= 0) break
                for (i in 0 until count) {
                    if (read + i >= skip) {
                        val sample = buffer[i].toDouble()
                        sumSquares += sample * sample
                        counted++
                    }
                }
                read += count
            }
            if (counted == 0L) return null
            val rms = sqrt(sumSquares / counted).coerceAtLeast(1.0)
            (20 * log10(rms / 32_768.0) + SPL_OFFSET_DB).coerceIn(0.0, 120.0)
        } catch (_: Exception) {
            null
        } finally {
            try {
                record?.stop()
            } catch (_: Exception) {
            }
            record?.release()
        }
    }
}
