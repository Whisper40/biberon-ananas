package com.biberon.biberon_ananas

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale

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

        val speech: String
        // Notification et vibration après la mesure du bruit, pour que la
        // vibration ne fausse pas le niveau mesuré.
        val notify: () -> Unit
        when (step) {
            PumpingAlarms.STEP_PREPARATION_DONE -> {
                speech = "Préparation terminée. Lancez le tirage."
                notify = {
                    PumpingAlarms.showAlert(appContext, "Préparation terminée", "Lancez le tirage : $pumpingMinutes minutes.")
                    if (phaseEnd > System.currentTimeMillis()) {
                        PumpingAlarms.showProgress(appContext, "Tirage en cours", "Arrêt automatique à la fin.", phaseEnd)
                    }
                }
            }
            PumpingAlarms.STEP_HALFWAY -> {
                speech = "$halfwayMinutes minutes écoulées. Encore $remainingMinutes minutes."
                notify = {
                    PumpingAlarms.showAlert(
                        appContext,
                        "$halfwayMinutes minutes écoulées",
                        "Encore $remainingMinutes minutes de tirage.",
                    )
                }
            }
            PumpingAlarms.STEP_TEST -> {
                speech = "Voici le volume des annonces."
                notify = {}
            }
            PumpingAlarms.STEP_DONE -> {
                speech = "Tirage terminé."
                notify = {
                    PumpingAlarms.cancelProgress(appContext)
                    PumpingAlarms.showAlert(appContext, "Tirage terminé", "$pumpingMinutes minutes de tirage. Pensez à valider la séance.")
                }
            }
            else -> return
        }
        // La séance est finie après l'annonce de fin : le micro n'est plus utile.
        val onFinished: () -> Unit =
            if (step == PumpingAlarms.STEP_DONE) ({ PumpingSessionService.stop(appContext) }) else ({})
        Announcement(appContext, speech, notify, onFinished, goAsync()).start()
    }

}

/**
 * Une annonce : chant d'oiseau, coup de feu et « kui kui kui » (4 s), puis voix. Tout est gardé en mémoire jusqu'à la
 * fin (sinon Android peut libérer le lecteur en pleine lecture), le processeur
 * reste éveillé, et le volume du réveil est rétabli ensuite. Le bruit ambiant
 * est mesuré juste avant pour régler le volume (voir [AnnouncementVolume]).
 */
private class Announcement(
    private val context: Context,
    private val text: String,
    private val notify: () -> Unit,
    private val onFinished: () -> Unit,
    private val pending: BroadcastReceiver.PendingResult,
) {
    private val handler = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(AudioManager::class.java)
    private var wakeLock: PowerManager.WakeLock? = null
    private var player: MediaPlayer? = null
    private var ringtone: Ringtone? = null
    private var tts: TextToSpeech? = null
    private var volumeChange: PumpingAlarms.VolumeChange? = null
    private var measured = false
    private var chimeDone = false
    private var ttsReady = false
    private var ttsFailed = false
    private var spoken = false
    private var finished = false

    fun start() {
        active.add(this)
        wakeLock = context.getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "biberon:pumping-announcement")
            .apply { acquire(MAX_DURATION_MS + 1_000) }
        // Sécurité : libère toujours le récepteur avant la limite d'Android.
        handler.postDelayed({ finish() }, MAX_DURATION_MS)
        tts = TextToSpeech(context) { status -> handler.post { onTtsInit(status) } }

        // Le bruit est mesuré juste avant de sonner (application à l'écran ou
        // service de séance actif). Sinon, on garde la mesure du lancement.
        AmbientNoise.measure(context) { fresh -> afterMeasure(fresh) }
        // Au cas où le micro ne répondrait pas : on sonne quand même.
        handler.postDelayed({ afterMeasure(null) }, MEASURE_TIMEOUT_MS)
    }

    private fun afterMeasure(fresh: AmbientNoise.Level?) {
        if (measured || finished) return
        measured = true
        try {
            notify()
        } catch (_: Exception) {
        }
        volumeChange = PumpingAlarms.applyAnnouncementVolume(context, fresh ?: AmbientNoise.lastLevel(context))
        playChime()
    }

    private fun playChime() {
        try {
            player = MediaPlayer.create(
                context,
                R.raw.pumping_birdsong,
                PumpingAlarms.chimeAudioAttributes,
                audio.generateAudioSessionId(),
            )?.apply {
                setOnCompletionListener { onChimeDone() }
                setOnErrorListener { _, _, _ ->
                    onChimeDone()
                    true
                }
                start()
            }
        } catch (_: Exception) {
            player = null
        }
        if (player == null) {
            onChimeDone()
        } else {
            // Au cas où la fin de lecture ne serait jamais signalée.
            handler.postDelayed({ onChimeDone() }, CHIME_TIMEOUT_MS)
        }
    }

    private fun onChimeDone() {
        if (chimeDone) return
        chimeDone = true
        player?.release()
        player = null
        maybeSpeak()
    }

    private fun onTtsInit(status: Int) {
        val engine = tts
        if (status != TextToSpeech.SUCCESS || engine == null) {
            ttsFailed = true
        } else {
            val language = engine.setLanguage(Locale.FRANCE)
            if (language == TextToSpeech.LANG_MISSING_DATA || language == TextToSpeech.LANG_NOT_SUPPORTED) {
                ttsFailed = true
            } else {
                engine.setAudioAttributes(PumpingAlarms.alarmAudioAttributes)
                engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {}
                    override fun onDone(utteranceId: String?) {
                        handler.post { finish() }
                    }
                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {
                        handler.post { fallbackSound() }
                    }
                })
                ttsReady = true
            }
        }
        maybeSpeak()
    }

    /** La voix ne démarre qu'une fois le chant d'oiseau réellement terminé. */
    private fun maybeSpeak() {
        if (!chimeDone || spoken || finished) return
        if (ttsFailed) {
            spoken = true
            fallbackSound()
            return
        }
        if (!ttsReady) return
        spoken = true
        val result = tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "pumping")
        if (result != TextToSpeech.SUCCESS) fallbackSound()
    }

    private fun fallbackSound() {
        try {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            ringtone = RingtoneManager.getRingtone(context, uri)?.apply {
                audioAttributes = PumpingAlarms.alarmAudioAttributes
                play()
            }
        } catch (_: Exception) {
        }
        handler.postDelayed({ finish() }, FALLBACK_DURATION_MS)
    }

    private fun finish() {
        if (finished) return
        finished = true
        handler.removeCallbacksAndMessages(null)
        player?.release()
        player = null
        ringtone?.stop()
        ringtone = null
        tts?.shutdown()
        tts = null
        volumeChange?.let { PumpingAlarms.restoreAlarmVolume(context, it) }
        try {
            onFinished()
        } catch (_: Exception) {
        }
        wakeLock?.let { if (it.isHeld) it.release() }
        active.remove(this)
        pending.finish()
    }

    companion object {
        /** Référence forte : empêche Android de libérer une annonce en cours. */
        private val active = mutableSetOf<Announcement>()
        const val MAX_DURATION_MS = 11_000L
        const val MEASURE_TIMEOUT_MS = AmbientNoise.MEASURE_MS + 1_000L
        const val CHIME_TIMEOUT_MS = 5_500L
        const val FALLBACK_DURATION_MS = 2_500L
    }
}
