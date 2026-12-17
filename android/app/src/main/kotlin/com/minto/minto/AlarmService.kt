package com.minto.minto

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Alarmı çalan servis. Sesi bildirim kanalından değil, telefonun ALARM
 * ses akışından kendisi çalar; bu yüzden telefon sessizdeyken de duyulur
 * (saat uygulamalarındaki alarm gibi). Kapatılınca bildirim olarak kalır.
 */
class AlarmService : Service() {
    companion object {
        const val RING_ID = 7_000_001
        private const val CH_RING = "minto_alarm_ring"
        private const val CH_AFTER = "minto_alarm_after"
        private const val CH_FALLBACK = "minto_alarm_fallback"
        private const val ACTION_START = "com.minto.minto.ALARM_START"
        private const val GROUP_RING = "com.minto.minto.ALARM_RING"
        private const val GROUP_AFTER = "com.minto.minto.ALARM_AFTER"
        private const val RING_MS = 5 * 60 * 1000L
        private const val POMODORO_RING_MS = 60 * 1000L
        private const val COLOR = 0xFF2E9E6A.toInt()

        @Volatile
        var instance: AlarmService? = null
            private set

        private val alarmAudio: AudioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        fun start(c: Context, a: AlarmSpec) {
            val i = Intent(c, AlarmService::class.java).setAction(ACTION_START).putExtras(a.toBundle())
            try {
                c.startForegroundService(i)
            } catch (e: Exception) {
                // Arka plandan servis başlatılamazsa en azından sesli bildirim göster.
                postAfter(c, a, missed = false, fallback = true)
            }
        }

        /** Alarmdan sonra kalan bildirimin numarası (görev alarmına göre sabit). */
        fun afterId(alarmId: Int) = 10_000_000 + alarmId

        fun ensureChannels(c: Context) {
            val nm = c.getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(
                NotificationChannel(CH_RING, AlarmStore.label(c, "ringName", "Ringing alarm"), NotificationManager.IMPORTANCE_HIGH).apply {
                    description = AlarmStore.label(c, "ringDesc", "Shown while an alarm is ringing.")
                    setSound(null, null)
                    enableVibration(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    setBypassDnd(true)
                },
            )
            nm.createNotificationChannel(
                NotificationChannel(CH_AFTER, AlarmStore.label(c, "afterName", "Dismissed alarms"), NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = AlarmStore.label(c, "afterDesc", "After an alarm stops, the task stays as a notification.")
                    setSound(null, null)
                    enableVibration(false)
                },
            )
            nm.createNotificationChannel(
                NotificationChannel(CH_FALLBACK, AlarmStore.label(c, "fallbackName", "Alarm (backup)"), NotificationManager.IMPORTANCE_HIGH).apply {
                    description = AlarmStore.label(c, "fallbackDesc", "Used when the alarm service cannot start.")
                    setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM), alarmAudio)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                },
            )
        }

        private fun action(c: Context, title: String, pi: PendingIntent) =
            Notification.Action.Builder(
                Icon.createWithResource(c, R.drawable.ic_notification), title, pi,
            ).build()

        private fun broadcast(c: Context, action: String, code: Int, extras: Intent.() -> Unit = {}) =
            PendingIntent.getBroadcast(
                c, code,
                Intent(c, AlarmReceiver::class.java).setAction(action).apply(extras),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

        /** Alarm susunca (ya da yedek olarak) kalan bildirim. */
        fun postAfter(c: Context, a: AlarmSpec, missed: Boolean, fallback: Boolean = false) {
            ensureChannels(c)
            val id = afterId(a.id)
            val open = PendingIntent.getActivity(
                c, id,
                Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val state = when {
                fallback -> ""
                missed -> AlarmStore.label(c, "missed", "Alarm missed") + " · "
                else -> AlarmStore.label(c, "dismissed", "Alarm dismissed") + " · "
            }
            val b = Notification.Builder(c, if (fallback) CH_FALLBACK else CH_AFTER)
                .setSmallIcon(R.drawable.ic_notification)
                .setColor(COLOR)
                .setContentTitle("⏰ ${a.title}")
                .setContentText(state + a.body)
                .setCategory(if (fallback) Notification.CATEGORY_ALARM else Notification.CATEGORY_REMINDER)
                .setShowWhen(true)
                .setWhen(a.at)
                .setContentIntent(open)
                .setAutoCancel(true)
            if (!fallback) b.setGroup(GROUP_AFTER)
            if (a.payload.isNotEmpty() && !a.isPomodoro) {
                val done = broadcast(c, AlarmReceiver.ACTION_AFTER_COMPLETE, id) {
                    putExtra("payload", a.payload)
                    putExtra("notif", id)
                }
                b.addAction(action(c, AlarmStore.label(c, "done", "Done"), done))
            }
            val n = b.build()
            if (fallback) n.flags = n.flags or Notification.FLAG_INSISTENT
            c.getSystemService(NotificationManager::class.java).notify(id, n)
        }
    }

    /** Şu an çalan alarm (yoksa null). */
    var current: AlarmSpec? = null
        private set

    private var player: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var focus: AudioFocusRequest? = null
    private val handler = Handler(Looper.getMainLooper())
    private val timeout = Runnable { finish(leave = true, missed = true) }

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onDestroy() {
        stopRinging()
        if (instance === this) instance = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_START) {
            // Önceki alarm hâlâ çalıyorsa onu bildirim olarak bırakıp yenisine geç.
            current?.let { postAfter(this, it, missed = true) }
            stopRinging()
            ring(AlarmSpec.fromIntent(intent))
        } else if (current == null) {
            stopSelf()
        }
        return START_NOT_STICKY
    }

    /** "Kapat": susturur, görev bildirim olarak kalır. */
    fun dismiss() = finish(leave = true, missed = false)

    /** "Tamamlandı": susturur ve görevi işaretlenecekler listesine ekler. */
    fun complete() {
        current?.let {
            AlarmStore.addPending(this, it.payload)
            MainActivity.notifyPending()
        }
        finish(leave = false, missed = false)
    }

    private fun ring(a: AlarmSpec) {
        current = a
        ensureChannels(this)
        val n = ringNotification(a)
        try {
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(RING_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
            } else {
                startForeground(RING_ID, n)
            }
        } catch (e: Exception) {
            getSystemService(NotificationManager::class.java).notify(RING_ID, n)
        }
        val ringFor = if (a.isPomodoro) POMODORO_RING_MS else RING_MS
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "minto:alarm")
            .apply { acquire(ringFor + 30_000) }
        startSound()
        startVibration()
        handler.postDelayed(timeout, ringFor)
    }

    private fun ringNotification(a: AlarmSpec): Notification {
        val full = PendingIntent.getActivity(
            this, 1,
            Intent(this, AlarmActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val done = broadcast(this, AlarmReceiver.ACTION_RING_COMPLETE, 2)
        val stop = broadcast(this, AlarmReceiver.ACTION_RING_DISMISS, 3)
        val b = Notification.Builder(this, CH_RING)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(COLOR)
            .setContentTitle("⏰ ${a.title}")
            .setContentText(a.body)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            // Kendi grubu: yoksa Android diğer Minto bildirimleriyle otomatik
            // gruplar ve kilit ekranındaki tam sayfa alarm açılmaz.
            .setGroup(GROUP_RING)
            .setOngoing(true)
            .setShowWhen(true)
            .setWhen(a.at)
            .setContentIntent(full)
            .setFullScreenIntent(full, true)
            .setDeleteIntent(stop)
        if (!a.isPomodoro) b.addAction(action(this, AlarmStore.label(this, "done", "Done"), done))
        b.addAction(action(this, AlarmStore.label(this, "dismiss", "Dismiss"), stop))
        return b.build()
    }

    private fun startSound() {
        val am = getSystemService(AudioManager::class.java)
        focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            .setAudioAttributes(alarmAudio)
            .build()
            .also { am.requestAudioFocus(it) }
        val uris = listOfNotNull(
            RingtoneManager.getActualDefaultRingtoneUri(this, RingtoneManager.TYPE_ALARM),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
        )
        for (uri in uris) {
            val p = MediaPlayer()
            try {
                p.setAudioAttributes(alarmAudio)
                p.setDataSource(this, uri)
                p.isLooping = true
                p.prepare()
                p.start()
                player = p
                return
            } catch (e: Exception) {
                p.release()
            }
        }
    }

    private fun startVibration() {
        val v = if (Build.VERSION.SDK_INT >= 31) {
            getSystemService(VibratorManager::class.java).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        if (!v.hasVibrator()) return
        val effect = VibrationEffect.createWaveform(longArrayOf(0, 800, 600), 0)
        if (Build.VERSION.SDK_INT >= 33) {
            v.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
        } else {
            @Suppress("DEPRECATION")
            v.vibrate(effect, alarmAudio)
        }
        vibrator = v
    }

    private fun stopRinging() {
        handler.removeCallbacks(timeout)
        player?.let {
            try {
                it.stop()
            } catch (_: Exception) {
            }
            it.release()
        }
        player = null
        vibrator?.cancel()
        vibrator = null
        focus?.let { getSystemService(AudioManager::class.java).abandonAudioFocusRequest(it) }
        focus = null
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    private fun finish(leave: Boolean, missed: Boolean) {
        val a = current
        current = null
        stopRinging()
        stopForeground(STOP_FOREGROUND_REMOVE)
        getSystemService(NotificationManager::class.java).cancel(RING_ID)
        // Kapatılan pomodoro uyarısı geride bildirim bırakmaz.
        if (leave && a != null && (missed || !a.isPomodoro)) postAfter(this, a, missed)
        AlarmActivity.closeAll()
        stopSelf()
    }
}
