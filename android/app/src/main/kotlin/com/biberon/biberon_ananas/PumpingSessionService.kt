package com.biberon.biberon_ananas

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper

/**
 * Service de premier plan (type micro) qui accompagne la séance de tirage.
 * Il n'enregistre rien : il garde seulement l'accès au micro écran verrouillé,
 * pour mesurer le bruit juste avant chaque annonce. Sa notification est celle
 * du temps restant. Il s'arrête à la fin de la séance, ou à l'annulation.
 */
class PumpingSessionService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val stopper = Runnable { stopSelf() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "Tirage en cours"
        val text = intent?.getStringExtra(EXTRA_TEXT) ?: "Arrêt automatique à la fin."
        val phaseEnd = intent?.getLongExtra(EXTRA_PHASE_END, 0L) ?: 0L
        val sessionEnd = intent?.getLongExtra(EXTRA_SESSION_END, 0L) ?: 0L
        try {
            PumpingAlarms.ensureChannels(this)
            val notification = PumpingAlarms.progressNotification(this, title, text, phaseEnd)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                startForeground(
                    PumpingAlarms.PROGRESS_NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
                )
            } else {
                startForeground(PumpingAlarms.PROGRESS_NOTIFICATION_ID, notification)
            }
        } catch (_: Exception) {
            // Micro refusé par Android : on garde la mesure du lancement.
            isRunning = false
            stopWithoutMicrophone(title, text, phaseEnd)
            return START_NOT_STICKY
        }
        isRunning = true
        endsAt = sessionEnd
        // Sécurité : jamais au-delà de la séance, même si l'arrêt n'arrive pas.
        handler.removeCallbacks(stopper)
        handler.postDelayed(stopper, (sessionEnd - System.currentTimeMillis()).coerceAtLeast(0L) + SAFETY_MARGIN_MS)
        return START_NOT_STICKY
    }

    /**
     * Android ferme l'application si un service lancé au premier plan s'arrête
     * sans s'y être déclaré. On s'y déclare donc sans le micro, puis on s'arrête
     * en laissant la notification du temps restant.
     */
    private fun stopWithoutMicrophone(title: String, text: String, phaseEnd: Long) {
        try {
            val notification = PumpingAlarms.progressNotification(this, title, text, phaseEnd)
            when {
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE -> startForeground(
                    PumpingAlarms.PROGRESS_NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q -> startForeground(
                    PumpingAlarms.PROGRESS_NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_NONE,
                )
                else -> startForeground(PumpingAlarms.PROGRESS_NOTIFICATION_ID, notification)
            }
            stopForeground(STOP_FOREGROUND_DETACH)
        } catch (_: Exception) {
        }
        stopSelf()
    }

    override fun onDestroy() {
        isRunning = false
        handler.removeCallbacks(stopper)
        super.onDestroy()
    }

    companion object {
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"
        private const val EXTRA_PHASE_END = "phase_end"
        private const val EXTRA_SESSION_END = "session_end"
        private const val SAFETY_MARGIN_MS = 2 * 60_000L

        @Volatile
        var isRunning = false
            private set

        /** Fin de la séance suivie par le service. */
        @Volatile
        private var endsAt = 0L

        /** À appeler depuis l'application à l'écran (exigence d'Android pour le micro). */
        fun start(context: Context, title: String, text: String, phaseEnd: Long, sessionEnd: Long) {
            if (!AmbientNoise.hasPermission(context)) return
            val intent = Intent(context, PumpingSessionService::class.java)
                .putExtra(EXTRA_TITLE, title)
                .putExtra(EXTRA_TEXT, text)
                .putExtra(EXTRA_PHASE_END, phaseEnd)
                .putExtra(EXTRA_SESSION_END, sessionEnd)
            try {
                context.startForegroundService(intent)
            } catch (_: Exception) {
            }
        }

        /** Fin d'annonce : ne pas arrêter une nouvelle séance déjà relancée. */
        fun stopIfEnded(context: Context) {
            if (System.currentTimeMillis() >= endsAt) stop(context)
        }

        fun stop(context: Context) {
            try {
                context.stopService(Intent(context, PumpingSessionService::class.java))
            } catch (_: Exception) {
            }
        }
    }
}
