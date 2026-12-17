package com.minto.minto

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.text.format.DateFormat
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import java.lang.ref.WeakReference
import java.util.Date

/**
 * Alarm çalarken kilit ekranının üstünde açılan tam sayfa. Kilidi açmadan
 * "Tamamlandı" ya da "Kapat" denebilir; uygulamanın geri kalanı gösterilmez.
 */
class AlarmActivity : Activity() {
    companion object {
        private var shown: WeakReference<AlarmActivity>? = null

        fun closeAll() {
            shown?.get()?.finish()
            shown = null
        }

        private const val BG = 0xFF0C1A13.toInt()
        private const val MINT = 0xFF6EDBA6.toInt()
        private const val DARK = 0xFF0E3B2A.toInt()
        private const val TEXT = 0xFFE3F2EA.toInt()
        private const val MUTED = 0xFF9DBFAE.toInt()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        @Suppress("DEPRECATION")
        window.statusBarColor = BG
        @Suppress("DEPRECATION")
        window.navigationBarColor = BG
        show()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        show()
    }

    override fun onDestroy() {
        if (shown?.get() === this) shown = null
        super.onDestroy()
    }

    @Deprecated("Geri tuşu alarmı yanlışlıkla susturmasın")
    override fun onBackPressed() {
        // Bilerek boş: alarm yalnızca düğmelerle kapanır.
    }

    private fun show() {
        val a = AlarmService.instance?.current
        if (a == null) {
            finish()
            return
        }
        shown = WeakReference(this)
        setContentView(build(a))
    }

    private fun dp(v: Float) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics).toInt()

    private fun text(s: String, sizeSp: Float, color: Int, bold: Boolean = false) =
        TextView(this).apply {
            text = s
            setTextColor(color)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, sizeSp)
            gravity = Gravity.CENTER
            if (bold) typeface = Typeface.DEFAULT_BOLD
        }

    private fun button(label: String, filled: Boolean, onTap: () -> Unit) =
        text(label, 19f, if (filled) DARK else MINT, bold = true).apply {
            background = GradientDrawable().apply {
                cornerRadius = dp(32f).toFloat()
                if (filled) setColor(MINT) else setStroke(dp(2f), MINT)
            }
            setPadding(0, dp(18f), 0, dp(18f))
            isClickable = true
            setOnClickListener { onTap() }
        }

    private fun build(a: AlarmSpec): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setBackgroundColor(BG)
            setPadding(dp(28f), dp(56f), dp(28f), dp(24f))
        }
        // Durum çubuğu ve alttaki tuşların altında içerik kalmasın.
        root.setOnApplyWindowInsetsListener { v, insets ->
            val top: Int
            val bottom: Int
            if (Build.VERSION.SDK_INT >= 30) {
                val bars = insets.getInsets(WindowInsets.Type.systemBars())
                top = bars.top
                bottom = bars.bottom
            } else {
                @Suppress("DEPRECATION")
                top = insets.systemWindowInsetTop
                @Suppress("DEPRECATION")
                bottom = insets.systemWindowInsetBottom
            }
            v.setPadding(dp(28f), dp(56f) + top, dp(28f), dp(24f) + bottom)
            insets
        }
        val wrap = LinearLayout.LayoutParams.WRAP_CONTENT
        val match = LinearLayout.LayoutParams.MATCH_PARENT

        root.addView(
            ImageView(this).apply {
                setImageResource(R.drawable.ic_logo_fg)
                background = GradientDrawable(
                    GradientDrawable.Orientation.TL_BR,
                    intArrayOf(0xFF1F6B47.toInt(), 0xFF0A2A1C.toInt()),
                ).apply { shape = GradientDrawable.OVAL }
            },
            LinearLayout.LayoutParams(dp(112f), dp(112f)),
        )
        root.addView(
            text(DateFormat.getTimeFormat(this).format(Date(a.at)), 64f, MINT),
            LinearLayout.LayoutParams(wrap, wrap).apply { topMargin = dp(28f) },
        )
        root.addView(
            text(a.title, 28f, TEXT, bold = true),
            LinearLayout.LayoutParams(match, wrap).apply { topMargin = dp(12f) },
        )
        if (a.body.isNotEmpty()) {
            root.addView(
                text(a.body, 16f, MUTED),
                LinearLayout.LayoutParams(match, wrap).apply { topMargin = dp(8f) },
            )
        }
        root.addView(View(this), LinearLayout.LayoutParams(match, 0, 1f))
        if (!a.isPomodoro) {
            root.addView(
                button(AlarmStore.label(this, "done", "Done"), filled = true) { AlarmService.instance?.complete() ?: finish() },
                LinearLayout.LayoutParams(match, wrap),
            )
        }
        root.addView(
            button(AlarmStore.label(this, "dismiss", "Dismiss"), filled = a.isPomodoro) { AlarmService.instance?.dismiss() ?: finish() },
            LinearLayout.LayoutParams(match, wrap).apply { topMargin = dp(14f) },
        )
        if (!a.isPomodoro) {
            root.addView(
                text(AlarmStore.label(this, "hint", "Dismiss stops the alarm; the task stays in your notifications."), 13f, MUTED),
                LinearLayout.LayoutParams(match, wrap).apply { topMargin = dp(16f) },
            )
        }
        return root
    }
}
