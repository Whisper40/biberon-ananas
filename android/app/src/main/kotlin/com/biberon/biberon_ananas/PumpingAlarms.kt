package com.biberon.biberon_ananas

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Build
import java.util.Calendar

/**
 * Alertes du tirage guidé : planifiées auprès d'Android pour sonner à l'heure
 * exacte, même écran verrouillé ou application fermée.
 */
object PumpingAlarms {
    const val ALERT_CHANNEL = "pumping_alerts"
    const val PROGRESS_CHANNEL = "pumping_progress"
    const val ALERT_NOTIFICATION_ID = 4201
    const val PROGRESS_NOTIFICATION_ID = 4202
    const val EXTRA_STEP = "step"
    const val EXTRA_PHASE_END = "phase_end"
    const val EXTRA_PUMPING_MINUTES = "pumping_minutes"
    const val EXTRA_HALFWAY_MINUTES = "halfway_minutes"

    const val STEP_PREPARATION_DONE = "preparation_done"
    const val STEP_HALFWAY = "halfway"
    const val STEP_DONE = "done"

    private val STEPS = listOf(STEP_PREPARATION_DONE, STEP_HALFWAY, STEP_DONE)

    fun schedule(
        context: Context,
        startMillis: Long,
        preparationMillis: Long,
        pumpingMillis: Long,
        halfwayMillis: Long,
    ) {
        cancel(context)
        ensureChannels(context)
        ensureAlarmVolume(context)
        val pumpingStart = startMillis + preparationMillis
        val end = pumpingStart + pumpingMillis
        val triggers = buildMap {
            put(STEP_PREPARATION_DONE, pumpingStart)
            // Pas d'annonce intermédiaire pour un tirage court (nuit).
            if (halfwayMillis in 1 until pumpingMillis) put(STEP_HALFWAY, pumpingStart + halfwayMillis)
            put(STEP_DONE, end)
        }
        val pumpingMinutes = (pumpingMillis / 60_000L).toInt()
        val halfwayMinutes = (halfwayMillis / 60_000L).toInt()
        val now = System.currentTimeMillis()
        triggers.forEach { (step, at) ->
            if (at > now) setAlarm(context, step, at, end, pumpingMinutes, halfwayMinutes)
        }
        if (now < pumpingStart) {
            showProgress(context, "Préparation au tirage", "Le tirage démarre automatiquement.", pumpingStart)
        } else if (now < end) {
            showProgress(context, "Tirage en cours", "Arrêt automatique à la fin.", end)
        }
    }

    fun cancel(context: Context) {
        val alarmManager = context.getSystemService(AlarmManager::class.java)
        STEPS.forEach { step -> alarmManager.cancel(alarmIntent(context, step, 0L, 0, 0)) }
        notificationManager(context).cancel(PROGRESS_NOTIFICATION_ID)
    }

    private fun setAlarm(
        context: Context,
        step: String,
        at: Long,
        end: Long,
        pumpingMinutes: Int,
        halfwayMinutes: Int,
    ) {
        val alarmManager = context.getSystemService(AlarmManager::class.java)
        val operation = alarmIntent(context, step, end, pumpingMinutes, halfwayMinutes)
        val exactAllowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            alarmManager.canScheduleExactAlarms()
        if (exactAllowed) {
            // Une alarme « réveil » est livrée à l'heure exacte, même en veille profonde.
            alarmManager.setAlarmClock(
                AlarmManager.AlarmClockInfo(at, openAppIntent(context)),
                operation,
            )
        } else {
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, operation)
        }
    }

    private fun alarmIntent(
        context: Context,
        step: String,
        end: Long,
        pumpingMinutes: Int,
        halfwayMinutes: Int,
    ): PendingIntent {
        val intent = Intent(context, PumpingAlarmReceiver::class.java)
            .setAction("com.biberon.biberon_ananas.PUMPING_$step")
            .putExtra(EXTRA_STEP, step)
            .putExtra(EXTRA_PHASE_END, end)
            .putExtra(EXTRA_PUMPING_MINUTES, pumpingMinutes)
            .putExtra(EXTRA_HALFWAY_MINUTES, halfwayMinutes)
        return PendingIntent.getBroadcast(
            context,
            STEPS.indexOf(step),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun openAppIntent(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        return PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun ensureChannels(context: Context) {
        val manager = notificationManager(context)
        val alerts = NotificationChannel(
            ALERT_CHANNEL,
            "Alertes du tirage",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Annonces vocales et vibrations du tirage guidé."
            // La voix est jouée par la synthèse vocale : pas de son de notification.
            setSound(null, null)
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 600, 250, 600, 250, 600)
            setBypassDnd(true)
        }
        val progress = NotificationChannel(
            PROGRESS_CHANNEL,
            "Tirage en cours",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Temps restant de l'étape en cours."
            setSound(null, null)
            enableVibration(false)
        }
        manager.createNotificationChannel(alerts)
        manager.createNotificationChannel(progress)
    }

    fun showProgress(context: Context, title: String, text: String, phaseEnd: Long) {
        if (!canNotify(context)) return
        val notification = Notification.Builder(context, PROGRESS_CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(true)
            .setWhen(phaseEnd)
            .setUsesChronometer(true)
            .setChronometerCountDown(true)
            .setTimeoutAfter(phaseEnd - System.currentTimeMillis() + 60_000)
            .setContentIntent(openAppIntent(context))
            .setCategory(Notification.CATEGORY_PROGRESS)
            .build()
        notificationManager(context).notify(PROGRESS_NOTIFICATION_ID, notification)
    }

    fun showAlert(context: Context, title: String, text: String) {
        if (!canNotify(context)) return
        val notification = Notification.Builder(context, ALERT_CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(text)
            .setAutoCancel(true)
            .setContentIntent(openAppIntent(context))
            .setCategory(Notification.CATEGORY_ALARM)
            .build()
        notificationManager(context).notify(ALERT_NOTIFICATION_ID, notification)
    }

    /** Entre 23 h et 7 h, le volume des annonces est fixé à 40 %. */
    fun isQuietHours(calendar: Calendar = Calendar.getInstance()): Boolean {
        val hour = calendar.get(Calendar.HOUR_OF_DAY)
        return hour >= 23 || hour < 7
    }

    /**
     * Au lancement d'un tirage, sans accès au micro : remonte le volume du
     * réveil à 70 % en journée. Avec le micro, chaque annonce règle elle-même
     * le volume selon le bruit ambiant.
     */
    fun ensureAlarmVolume(context: Context) {
        if (isQuietHours() || AmbientNoise.hasPermission(context)) return
        try {
            val audio = context.getSystemService(AudioManager::class.java)
            val target = volumeFor(audio, DAY_VOLUME)
            if (audio.getStreamVolume(AudioManager.STREAM_ALARM) < target) {
                audio.setStreamVolume(AudioManager.STREAM_ALARM, target, 0)
            }
        } catch (_: Exception) {
        }
    }

    /** Volume du réveil avant l'annonce, et s'il faut le rétablir après. */
    class VolumeChange(val previous: Int, val restoreAfter: Boolean)

    /**
     * Règle le volume du réveil pour une annonce. Avec une mesure du bruit
     * ambiant : 30 / 50 / 70 % (40 % au plus la nuit), puis retour au réglage
     * précédent. Sans mesure : 40 % la nuit (23 h - 7 h), au moins 70 % le
     * reste du temps.
     */
    fun applyAnnouncementVolume(context: Context, ambient: AmbientNoise.Level?): VolumeChange? = try {
        val audio = context.getSystemService(AudioManager::class.java)
        val previous = audio.getStreamVolume(AudioManager.STREAM_ALARM)
        val quiet = isQuietHours()
        val target = when {
            ambient != null -> volumeFor(audio, ambient.volumeRatio(quiet))
            quiet -> volumeFor(audio, NIGHT_VOLUME)
            else -> maxOf(previous, volumeFor(audio, DAY_VOLUME))
        }
        if (target != previous) audio.setStreamVolume(AudioManager.STREAM_ALARM, target, 0)
        // Sans mesure, en journée, le volume reste à 70 % comme au lancement ;
        // sinon on rétablit le réglage précédent pour ne pas modifier le réveil.
        VolumeChange(previous, restoreAfter = ambient != null || quiet)
    } catch (_: Exception) {
        null
    }

    fun restoreAlarmVolume(context: Context, change: VolumeChange) {
        if (!change.restoreAfter) return
        try {
            context.getSystemService(AudioManager::class.java)
                .setStreamVolume(AudioManager.STREAM_ALARM, change.previous, 0)
        } catch (_: Exception) {
        }
    }

    private fun volumeFor(audio: AudioManager, ratio: Double): Int {
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_ALARM)
        return Math.ceil(max * ratio).toInt().coerceIn(1, max)
    }

    private const val DAY_VOLUME = 0.7
    private const val NIGHT_VOLUME = 0.4

    fun cancelProgress(context: Context) {
        notificationManager(context).cancel(PROGRESS_NOTIFICATION_ID)
    }

    private fun canNotify(context: Context): Boolean = notificationManager(context).areNotificationsEnabled()

    private fun notificationManager(context: Context): NotificationManager =
        context.getSystemService(NotificationManager::class.java)

    val chimeAudioAttributes: AudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    val alarmAudioAttributes: AudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
}
