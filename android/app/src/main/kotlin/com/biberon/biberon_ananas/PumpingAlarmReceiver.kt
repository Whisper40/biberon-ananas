package com.biberon.biberon_ananas

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.media.RingtoneManager
import android.media.MediaPlayer
import android.os.SystemClock
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

/** Reçoit chaque étape du tirage guidé : notification, vibration et annonce vocale. */
class PumpingAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val appContext = context.applicationContext
        val step = intent.getStringExtra(PumpingAlarms.EXTRA_STEP) ?: return
        val phaseEnd = intent.getLongExtra(PumpingAlarms.EXTRA_PHASE_END, 0L)
        val pumpingMinutes = intent.getIntExtra(PumpingAlarms.EXTRA_PUMPING_MINUTES, 20)
        val halfwayMinutes = intent.getIntExtra(PumpingAlarms.EXTRA_HALFWAY_MINUTES, 10)
        val remainingMinutes = pumpingMinutes - halfwayMinutes
        PumpingAlarms.ensureChannels(appContext)
        PumpingAlarms.ensureAlarmVolume(appContext)

        val speech: String
        when (step) {
            PumpingAlarms.STEP_PREPARATION_DONE -> {
                speech = "Préparation terminée. Lancez le tirage."
                PumpingAlarms.showAlert(appContext, "Préparation terminée", "Lancez le tirage : $pumpingMinutes minutes.")
                if (phaseEnd > System.currentTimeMillis()) {
                    PumpingAlarms.showProgress(appContext, "Tirage en cours", "Arrêt automatique à la fin.", phaseEnd)
                }
            }
            PumpingAlarms.STEP_HALFWAY -> {
                speech = "$halfwayMinutes minutes écoulées. Encore $remainingMinutes minutes."
                PumpingAlarms.showAlert(
                    appContext,
                    "$halfwayMinutes minutes écoulées",
                    "Encore $remainingMinutes minutes de tirage.",
                )
            }
            PumpingAlarms.STEP_DONE -> {
                speech = "Tirage terminé."
                PumpingAlarms.cancelProgress(appContext)
                PumpingAlarms.showAlert(appContext, "Tirage terminé", "$pumpingMinutes minutes de tirage. Pensez à valider la séance.")
            }
            else -> return
        }
        speak(appContext, speech, goAsync())
    }

    private fun speak(context: Context, text: String, pending: PendingResult) {
        val finished = AtomicBoolean(false)
        val handler = Handler(Looper.getMainLooper())
        var tts: TextToSpeech? = null

        fun finish() {
            if (!finished.compareAndSet(false, true)) return
            handler.post {
                tts?.shutdown()
                pending.finish()
            }
        }

        fun fallbackSound() {
            try {
                val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                RingtoneManager.getRingtone(context, uri)?.apply {
                    audioAttributes = PumpingAlarms.alarmAudioAttributes
                    play()
                }
            } catch (_: Exception) {
            }
        }

        // Sécurité : libère toujours le récepteur avant la limite d'Android.
        handler.postDelayed({ finish() }, 9_000)

        // Court chant d'oiseau (2 s) au volume du réveil, juste avant la voix.
        val chimeEnd = SystemClock.uptimeMillis() + CHIME_DURATION_MS
        try {
            val audio = context.getSystemService(AudioManager::class.java)
            MediaPlayer.create(
                context,
                R.raw.pumping_birdsong,
                PumpingAlarms.chimeAudioAttributes,
                audio.generateAudioSessionId(),
            )?.apply {
                setOnCompletionListener { it.release() }
                start()
            }
        } catch (_: Exception) {
        }

        tts = TextToSpeech(context) { status ->
            val engine = tts
            if (status != TextToSpeech.SUCCESS || engine == null) {
                fallbackSound()
                finish()
                return@TextToSpeech
            }
            val language = engine.setLanguage(Locale.FRANCE)
            if (language == TextToSpeech.LANG_MISSING_DATA || language == TextToSpeech.LANG_NOT_SUPPORTED) {
                fallbackSound()
                finish()
                return@TextToSpeech
            }
            engine.setAudioAttributes(PumpingAlarms.alarmAudioAttributes)
            engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(utteranceId: String?) {}
                override fun onDone(utteranceId: String?) = finish()
                @Deprecated("Deprecated in Java")
                override fun onError(utteranceId: String?) {
                    fallbackSound()
                    finish()
                }
            })
            val delay = (chimeEnd - SystemClock.uptimeMillis()).coerceAtLeast(0)
            handler.postDelayed({
                val result = engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "pumping")
                if (result != TextToSpeech.SUCCESS) {
                    fallbackSound()
                    finish()
                }
            }, delay)
        }
    }

    private companion object {
        const val CHIME_DURATION_MS = 2_100L
    }
}
