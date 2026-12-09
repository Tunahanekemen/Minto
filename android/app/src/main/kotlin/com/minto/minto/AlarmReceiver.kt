package com.minto.minto

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Alarm zamanı, telefon açılışı ve bildirim düğmeleri buraya gelir. */
class AlarmReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_RING_COMPLETE = "com.minto.minto.RING_COMPLETE"
        const val ACTION_RING_DISMISS = "com.minto.minto.RING_DISMISS"
        const val ACTION_AFTER_COMPLETE = "com.minto.minto.AFTER_COMPLETE"
    }

    override fun onReceive(c: Context, i: Intent) {
        when (i.action) {
            AlarmScheduler.ACTION_FIRE -> AlarmService.start(c, AlarmSpec.fromIntent(i))

            ACTION_RING_COMPLETE -> AlarmService.instance?.complete()
                ?: c.getSystemService(NotificationManager::class.java).cancel(AlarmService.RING_ID)

            ACTION_RING_DISMISS -> AlarmService.instance?.dismiss()
                ?: c.getSystemService(NotificationManager::class.java).cancel(AlarmService.RING_ID)

            ACTION_AFTER_COMPLETE -> {
                AlarmStore.addPending(c, i.getStringExtra("payload") ?: "")
                c.getSystemService(NotificationManager::class.java)
                    .cancel(i.getIntExtra("notif", 0))
                MainActivity.notifyPending()
            }

            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            "android.intent.action.QUICKBOOT_POWERON",
            "com.htc.intent.action.QUICKBOOT_POWERON" -> AlarmScheduler.restore(c)
        }
    }
}
