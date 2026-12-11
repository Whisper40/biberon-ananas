package com.biberon.biberon_ananas

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.media.RingtoneManager
import android.media.ToneGenerator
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
        PumpingAlarms.ensureChannels(appContext)
        PumpingAlarms.ensureAlarmVolume(appContext)

        val speech: String
        when (step) {
            PumpingAlarms.STEP_PREPARATION_DONE -> {
                speech = "Préparation terminée. Lancez le tirage."
                PumpingAlarms.showAlert(appContext, "Préparation terminée", "Lancez le tirage : 20 minutes.")
                if (phaseEnd > System.currentTimeMillis()) {
                    PumpingAlarms.showProgress(appContext, "Tirage en cours", "Arrêt automatique à la fin.", phaseEnd)
                }
            }
            PumpingAlarms.STEP_HALFWAY -> {
                speech = "Dix minutes écoulées. Encore dix minutes."
                PumpingAlarms.showAlert(appContext, "10 minutes écoulées", "Encore 10 minutes de tirage.")
            }
            PumpingAlarms.STEP_DONE -> {
                speech = "Tirage terminé."
                PumpingAlarms.cancelProgress(appContext)
                PumpingAlarms.showAlert(appContext, "Tirage terminé", "20 minutes de tirage. Pensez à valider la séance.")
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

        // Trois bips courts au volume du réveil, juste avant la voix.
        val beepsEnd = SystemClock.uptimeMillis() + BEEP_COUNT * BEEP_PERIOD_MS + 150
        try {
            val tone = ToneGenerator(AudioManager.STREAM_ALARM, ToneGenerator.MAX_VOLUME)
            repeat(BEEP_COUNT) { index ->
                handler.postDelayed(
                    { tone.startTone(ToneGenerator.TONE_PROP_BEEP, BEEP_DURATION_MS) },
                    index * BEEP_PERIOD_MS,
                )
            }
            handler.postDelayed({ tone.release() }, BEEP_COUNT * BEEP_PERIOD_MS + 100)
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
            val delay = (beepsEnd - SystemClock.uptimeMillis()).coerceAtLeast(0)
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
        const val BEEP_COUNT = 3
        const val BEEP_DURATION_MS = 180
        const val BEEP_PERIOD_MS = 320L
    }
}
