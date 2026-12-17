package com.minto.minto

import android.app.NotificationManager
import android.content.ComponentName
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private var channel: MethodChannel? = null

        /** Uygulama açıksa, alarmdan basılan "Tamamlandı"yı hemen uygulat. */
        fun notifyPending() {
            Handler(Looper.getMainLooper()).post { channel?.invokeMethod("pendingChanged", null) }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "minto/alarm").apply {
            setMethodCallHandler(::handle)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "minto/files")
            .setMethodCallHandler(::handleFiles)
    }

    // ---------- yedek dosyası (Android dosya seçicisi) ----------

    private val reqSave = 4101
    private val reqOpen = 4102
    private var fileResult: MethodChannel.Result? = null
    private var saveText: String? = null

    private fun handleFiles(call: MethodCall, result: MethodChannel.Result) {
        if (fileResult != null) {
            result.error("busy", "File picker is already open", null)
            return
        }
        val (intent, req) = when (call.method) {
            "save" -> {
                saveText = call.argument<String>("text") ?: ""
                Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("application/json")
                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "minto-yedek.json") to reqSave
            }
            "open" -> Intent(Intent.ACTION_OPEN_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .setType("*/*") to reqOpen
            else -> {
                result.notImplemented()
                return
            }
        }
        fileResult = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, req)
        } catch (e: Exception) {
            fileResult = null
            saveText = null
            result.error("picker", e.message, null)
        }
    }

    @Deprecated("Dosya seçicinin sonucu")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != reqSave && requestCode != reqOpen) return
        val r = fileResult ?: return
        fileResult = null
        val text = saveText
        saveText = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            r.success(if (requestCode == reqSave) false else null)
            return
        }
        Thread {
            try {
                if (requestCode == reqSave) {
                    contentResolver.openOutputStream(uri, "w")!!.use { it.write((text ?: "").toByteArray()) }
                    runOnUiThread { r.success(true) }
                } else {
                    val s = contentResolver.openInputStream(uri)!!.use { it.readBytes().toString(Charsets.UTF_8) }
                    runOnUiThread { r.success(s) }
                }
            } catch (e: Exception) {
                runOnUiThread { r.error("io", e.message, null) }
            }
        }.start()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val ctx = applicationContext
        when (call.method) {
            "setAlarms" -> {
                val list = (call.argument<List<Map<*, *>>>("alarms") ?: emptyList()).map(AlarmSpec::fromMap)
                val done = (call.argument<List<*>>("done") ?: emptyList<Any>()).map { (it as Number).toInt() }
                call.argument<Map<*, *>>("labels")?.let { AlarmStore.saveLabels(ctx, it) }
                Thread {
                    val wiped = AlarmScheduler.setAll(ctx, list)
                    val nm = ctx.getSystemService(NotificationManager::class.java)
                    done.forEach { nm.cancel(AlarmService.afterId(it)) }
                    runOnUiThread { result.success(wiped) }
                }.start()
            }
            "testAlarm" -> {
                AlarmScheduler.scheduleTest(ctx, AlarmSpec.fromMap(call.arguments as Map<*, *>))
                result.success(null)
            }
            "takePending" -> result.success(AlarmStore.takePending(ctx))
            "screen" -> {
                // Pomodoro "uyku modu": ekran açık kalır, istenirse parlaklık kısılır.
                if (call.argument<Boolean>("keepOn") == true) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                window.attributes = window.attributes.apply {
                    screenBrightness = if (call.argument<Boolean>("dim") == true) {
                        0.02f
                    } else {
                        WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                    }
                }
                result.success(null)
            }
            "status" -> {
                val nm = ctx.getSystemService(NotificationManager::class.java)
                val audio = ctx.getSystemService(AudioManager::class.java)
                val power = ctx.getSystemService(PowerManager::class.java)
                result.success(
                    mapOf(
                        "fullScreen" to (Build.VERSION.SDK_INT < 34 || nm.canUseFullScreenIntent()),
                        "battery" to power.isIgnoringBatteryOptimizations(packageName),
                        "alarmVolume" to audio.getStreamVolume(AudioManager.STREAM_ALARM),
                        "maker" to Build.MANUFACTURER.lowercase(),
                    ),
                )
            }
            "openAutostart" -> {
                // Markaların "otomatik başlatma" ekranları; olmazsa uygulama bilgisi.
                val opened = autostartScreens.any { (pkg, cls) ->
                    open(Intent().setComponent(ComponentName(pkg, cls)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                } || open(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")),
                )
                result.success(opened)
            }
            "openFullScreenSettings" -> {
                if (Build.VERSION.SDK_INT >= 34) {
                    open(
                        Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName")),
                    )
                }
                result.success(null)
            }
            "requestBattery" -> {
                @Suppress("BatteryLife")
                val asked = open(
                    Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")),
                )
                if (!asked) open(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private val autostartScreens: List<Pair<String, String>>
        get() {
            val m = Build.MANUFACTURER.lowercase()
            return when {
                m in listOf("xiaomi", "redmi", "poco") -> listOf(
                    "com.miui.securitycenter" to "com.miui.permcenter.autostart.AutoStartManagementActivity",
                )
                m in listOf("oppo", "realme", "oneplus") -> listOf(
                    "com.coloros.safecenter" to "com.coloros.safecenter.permission.startup.StartupAppListActivity",
                    "com.coloros.safecenter" to "com.coloros.safecenter.startupapp.StartupAppListActivity",
                    "com.oppo.safe" to "com.oppo.safe.permission.startup.StartupAppListActivity",
                )
                m in listOf("vivo", "iqoo") -> listOf(
                    "com.vivo.permissionmanager" to "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
                    "com.iqoo.secure" to "com.iqoo.secure.ui.phoneoptimize.BgStartUpManager",
                )
                m in listOf("huawei", "honor") -> listOf(
                    "com.huawei.systemmanager" to "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
                    "com.hihonor.systemmanager" to "com.hihonor.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
                )
                m == "samsung" -> listOf(
                    "com.samsung.android.lool" to "com.samsung.android.sm.battery.ui.BatteryActivity",
                    "com.samsung.android.lool" to "com.samsung.android.sm.ui.battery.BatteryActivity",
                )
                m == "asus" -> listOf(
                    "com.asus.mobilemanager" to "com.asus.mobilemanager.autostart.AutoStartActivity",
                )
                else -> emptyList()
            }
        }

    private fun open(i: Intent): Boolean = try {
        startActivity(i)
        true
    } catch (e: Exception) {
        false
    }
}
