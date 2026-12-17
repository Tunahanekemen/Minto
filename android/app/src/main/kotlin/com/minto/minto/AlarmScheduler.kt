package com.minto.minto

import android.app.ActivityManager
import android.app.AlarmManager
import android.app.ApplicationExitInfo
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

/** Bir görev alarmı: ne zaman çalacağı ve ekranda ne yazacağı. */
data class AlarmSpec(
    val id: Int,
    val at: Long,
    val title: String,
    val body: String,
    /** "görevId|gün"; test alarmında boş, pomodoroda "pomodoro". */
    val payload: String,
) {
    /** Pomodoro aşama sonu: işaretlenecek görev yok, kısa çalar. */
    val isPomodoro get() = payload == "pomodoro"

    fun toJson(): JSONObject = JSONObject()
        .put("id", id).put("at", at).put("title", title)
        .put("body", body).put("payload", payload)

    fun toBundle() = Bundle().apply {
        putInt("id", id); putLong("at", at); putString("title", title)
        putString("body", body); putString("payload", payload)
    }

    companion object {
        fun fromJson(o: JSONObject) = AlarmSpec(
            o.getInt("id"), o.getLong("at"), o.optString("title"),
            o.optString("body"), o.optString("payload"),
        )

        fun fromMap(m: Map<*, *>) = AlarmSpec(
            (m["id"] as Number).toInt(), (m["at"] as Number).toLong(),
            m["title"] as? String ?: "", m["body"] as? String ?: "",
            m["payload"] as? String ?: "",
        )

        fun fromIntent(i: Intent) = AlarmSpec(
            i.getIntExtra("id", 0), i.getLongExtra("at", System.currentTimeMillis()),
            i.getStringExtra("title") ?: "", i.getStringExtra("body") ?: "",
            i.getStringExtra("payload") ?: "",
        )
    }
}

/** Kurulu alarmları ve uygulama kapalıyken basılan "Tamamlandı"ları saklar. */
object AlarmStore {
    private fun prefs(c: Context) = c.getSharedPreferences("minto_alarms", Context.MODE_PRIVATE)

    fun loadAlarms(c: Context): List<AlarmSpec> = try {
        val arr = JSONArray(prefs(c).getString("alarms", "[]"))
        (0 until arr.length()).map { AlarmSpec.fromJson(arr.getJSONObject(it)) }
    } catch (e: Exception) {
        emptyList()
    }

    /** Texts shown by the native alarm screen/notifications, sent from Dart in the app's language. */
    fun saveLabels(c: Context, labels: Map<*, *>) {
        val e = prefs(c).edit()
        labels.forEach { (k, v) -> if (k is String && v is String) e.putString("label_$k", v) }
        e.commit()
    }

    fun label(c: Context, key: String, fallback: String): String =
        prefs(c).getString("label_$key", null) ?: fallback

    fun saveAlarms(c: Context, list: List<AlarmSpec>) {
        prefs(c).edit().putString("alarms", JSONArray(list.map { it.toJson() }).toString()).commit()
    }

    @Synchronized
    fun addPending(c: Context, payload: String) {
        if (payload.isEmpty()) return
        val arr = JSONArray(prefs(c).getString("pending", "[]"))
        arr.put(payload)
        prefs(c).edit().putString("pending", arr.toString()).commit()
    }

    @Synchronized
    fun takePending(c: Context): List<String> {
        val arr = JSONArray(prefs(c).getString("pending", "[]"))
        prefs(c).edit().putString("pending", "[]").commit()
        return (0 until arr.length()).map { arr.getString(it) }
    }
}

/**
 * Alarmları saat uygulamaları gibi AlarmManager.setAlarmClock ile kurar:
 * uygulama kapalı ya da telefon uykudayken de tam zamanında tetiklenir.
 */
object AlarmScheduler {
    const val ACTION_FIRE = "com.minto.minto.ALARM_FIRE"
    const val TEST_ID = 2_000_000_000

    /** Bu süreçte alarmlar en az bir kez kuruldu mu. */
    @Volatile
    private var armed = false

    /**
     * Alarmları kurar. Daha önce kurulmuş ama telefondan silinmiş alarm varsa
     * true döner: bazı markalar uygulamayı son kullanılanlardan atınca zorla
     * durdurur, Android de o uygulamanın bütün alarmlarını siler. Zorla
     * durdurma süreci de öldürdüğü için her açılışta alarmlar baştan kurulur.
     */
    @Synchronized
    fun setAll(c: Context, list: List<AlarmSpec>): Boolean {
        val now = System.currentTimeMillis()
        val keep = list.filter { it.at > now }
        val old = AlarmStore.loadAlarms(c)
        val am = c.getSystemService(AlarmManager::class.java)
        val wiped = !armed && looksWiped(c, am, old, now)
        Log.i("MintoAlarm", "setAll old=${old.size} new=${keep.size} armed=$armed wiped=$wiped")
        if (armed && old == keep) return false
        armed = true
        for (a in old) {
            firePending(c, a.id, null, PendingIntent.FLAG_NO_CREATE)?.let {
                am.cancel(it)
                it.cancel()
            }
        }
        keep.forEach { schedule(c, am, it) }
        AlarmStore.saveAlarms(c, keep)
        return wiped
    }

    /**
     * Uygulama en son zorla durdurulduysa ve o an bekleyen alarm varsa, o
     * alarmlar silinmiştir. Android 11+ son kapanma nedenini kaydeder; normal
     * "son kullanılanlardan atma" (remove task) alarmları silmez, sayılmaz.
     * Eski sürümlerde telefonun "sıradaki alarm"ına bakılır.
     */
    private fun looksWiped(c: Context, am: AlarmManager, old: List<AlarmSpec>, now: Long): Boolean {
        if (Build.VERSION.SDK_INT >= 30) {
            val exit = c.getSystemService(ActivityManager::class.java)
                .getHistoricalProcessExitReasons(c.packageName, 0, 1).firstOrNull() ?: return false
            val prefs = c.getSharedPreferences("minto_alarms", Context.MODE_PRIVATE)
            if (exit.timestamp <= prefs.getLong("exitSeen", 0)) return false
            prefs.edit().putLong("exitSeen", exit.timestamp).apply()
            val forceStop = exit.reason == ApplicationExitInfo.REASON_USER_REQUESTED &&
                exit.description?.contains("remove task") != true
            Log.i("MintoAlarm", "lastExit reason=${exit.reason} desc=${exit.description}")
            return forceStop && old.any { it.at > exit.timestamp }
        }
        val first = old.filter { it.at > now + 5_000 }.minOfOrNull { it.at } ?: return false
        if (Build.VERSION.SDK_INT >= 31 && !am.canScheduleExactAlarms()) return false
        val next = am.nextAlarmClock ?: return true
        return next.triggerTime > first
    }

    /** Telefon yeniden başlayınca kayıtlı alarmları geri kurar. */
    @Synchronized
    fun restore(c: Context) {
        val am = c.getSystemService(AlarmManager::class.java)
        val now = System.currentTimeMillis()
        val keep = AlarmStore.loadAlarms(c).filter { it.at > now }
        keep.forEach { schedule(c, am, it) }
        AlarmStore.saveAlarms(c, keep)
    }

    fun scheduleTest(c: Context, a: AlarmSpec) =
        schedule(c, c.getSystemService(AlarmManager::class.java), a.copy(id = TEST_ID))

    private fun schedule(c: Context, am: AlarmManager, a: AlarmSpec) {
        val pi = firePending(c, a.id, a, PendingIntent.FLAG_UPDATE_CURRENT) ?: return
        val show = PendingIntent.getActivity(
            c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        try {
            if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) {
                am.setAlarmClock(AlarmManager.AlarmClockInfo(a.at, show), pi)
            } else {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, a.at, pi)
            }
        } catch (e: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, a.at, pi)
        }
    }

    private fun firePending(c: Context, id: Int, a: AlarmSpec?, flag: Int): PendingIntent? {
        val i = Intent(c, AlarmReceiver::class.java).setAction(ACTION_FIRE)
        if (a != null) i.putExtras(a.toBundle())
        return PendingIntent.getBroadcast(c, id, i, flag or PendingIntent.FLAG_IMMUTABLE)
    }
}
