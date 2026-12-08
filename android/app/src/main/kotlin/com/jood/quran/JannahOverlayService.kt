package com.jood.quran

import android.animation.ValueAnimator
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.IBinder
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.util.DisplayMetrics
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.abs

class JannahOverlayService : Service() {

    companion object {
        const val ACTION_START = "com.jood.quran.action.START_JANNAH_OVERLAY"
        const val ACTION_STOP = "com.jood.quran.action.STOP_JANNAH_OVERLAY"
        const val ACTION_REFRESH = "com.jood.quran.action.REFRESH_JANNAH_OVERLAY"
        private const val CHANNEL_ID = "jood_jannah_overlay"
        private const val NOTIFICATION_ID = 3001
        private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
        private const val KEY_DAY = "flutter.jannah_active_day"
        private const val KEY_TODAY_CAT = "flutter.jannah_today_categories"
        private const val KEY_TOTAL_CAT = "flutter.jannah_total_categories"
        private const val KEY_TODAY_DEEDS = "flutter.jannah_today_deeds"
        private const val KEY_TOTAL_DEEDS = "flutter.jannah_total_deeds"
        private const val KEY_OVERLAY_ENABLED = "flutter.jannah_overlay_enabled"
        private const val KEY_DEED_INDEX = "flutter.jannah_overlay_deed_index"

        @Volatile
        var isRunning: Boolean = false
            private set
    }

    private data class DeedEntry(val id: String, val category: String, val title: String, val dhikrText: String)

    private val deeds = listOf(
        DeedEntry("palm_tasbeeh", "palm", "غرس نخلة في الجنة", "سبحان الله العظيم وبحمده"),
        DeedEntry("treasure_hawqala", "treasure", "كنز من كنوز الجنة", "لا حول ولا قوة إلا بالله"),
        DeedEntry("tree_ghiras", "tree", "غراس الجنة", "سبحان الله، والحمد لله، ولا إله إلا الله، والله أكبر"),
        DeedEntry("palace_ikhlas", "palace", "قصر في الجنة", "قراءة سورة الإخلاص 10 مرات"),
        DeedEntry("house_rawatib", "house", "بيت في الجنة", "السنن الرواتب (12 ركعة)"),
        DeedEntry("deed_salawat", "goodDeeds", "حسنات ورفعة درجات", "اللهم صلِّ وسلِّم على نبينا محمد"),
        DeedEntry("deed_istighfar", "goodDeeds", "مغفرة وزيادة في الحسنات", "أستغفر الله العظيم وأتوب إليه"),
        DeedEntry("tree_kalimatan", "goodDeeds", "كلمتان ثقيلتان في الميزان", "سبحان الله وبحمده، سبحان الله العظيم")
    )

    private lateinit var windowManager: WindowManager
    private var bubbleView: FrameLayout? = null
    private var bubbleParams: WindowManager.LayoutParams? = null
    private var badgeTextView: TextView? = null
    private var dismissView: FrameLayout? = null
    private var dismissCircle: TextView? = null
    private var isDismissVisible = false
    private var popupScrim: FrameLayout? = null
    private var popupTitleView: TextView? = null
    private var popupDhikrView: TextView? = null
    private var popupTodayView: TextView? = null
    private var popupTotalView: TextView? = null
    private var popupDeedCountView: TextView? = null

    private var currentDeedIndex = 0
    private var todayTotal = 0
    private var allTimeTotal = 0
    private var currentDeedTodayCount = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                saveOverlayEnabled(false)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_REFRESH -> {
                loadCounters()
                updateBubbleBadge()
                updatePopupViews()
                return START_STICKY
            }
        }
        if (!Settings.canDrawOverlays(this)) {
            saveOverlayEnabled(false)
            stopSelf()
            return START_NOT_STICKY
        }
        startForegroundCompat()
        isRunning = true
        saveOverlayEnabled(true)
        loadCounters()
        if (bubbleView == null) {
            createDismissTarget()
            createFloatingBubble()
        } else {
            updateBubbleBadge()
            updatePopupViews()
        }
        return START_STICKY
    }

    override fun onDestroy() {
        isRunning = false
        removePopup()
        removeBubble()
        removeDismissTarget()
        super.onDestroy()
    }

    private fun startForegroundCompat() {
        createNotificationChannel()
        val stopPending = PendingIntent.getService(
            this, 1,
            Intent(this, JannahOverlayService::class.java).apply { action = ACTION_STOP },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val launchPending = launchIntent?.let {
            PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
        val notification: Notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("أيقونة ابني جنتك نشطة")
            .setContentText("اضغط على الفقاعة العائمة للتسبيح السريع في أي وقت")
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setSilent(true)
            .setOngoing(true)
            .setContentIntent(launchPending)
            .addAction(0, "إيقاف", stopPending)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(CHANNEL_ID, "أيقونة ابني جنتك العائمة", NotificationManager.IMPORTANCE_LOW).apply {
                description = "إشعار صامت يبقي أيقونة التسبيح السريع نشطة"
                setShowBadge(false)
            }
            getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
        }
    }

    private fun overlayWindowType(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value.toFloat(), resources.displayMetrics).toInt()

    private fun screenMetrics(): Pair<Int, Int> {
        val dm = DisplayMetrics()
        @Suppress("DEPRECATION")
        windowManager.defaultDisplay.getMetrics(dm)
        return Pair(dm.widthPixels, dm.heightPixels)
    }

    private fun createDismissTarget() {
        val container = FrameLayout(this)
        val circle = TextView(this).apply {
            text = "✕"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f)
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#CC1B2B24"))
                setStroke(dp(2), Color.parseColor("#C8A24A"))
            }
        }
        container.addView(circle, FrameLayout.LayoutParams(dp(58), dp(58), Gravity.CENTER))
        container.visibility = View.GONE
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT, dp(96), overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply { gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL; y = dp(24) }
        windowManager.addView(container, params)
        dismissView = container
        dismissCircle = circle
    }

    private fun showDismissTarget(show: Boolean, highlighted: Boolean = false) {
        val view = dismissView ?: return
        if (show != isDismissVisible) {
            isDismissVisible = show
            view.visibility = if (show) View.VISIBLE else View.GONE
        }
        dismissCircle?.let { circle ->
            (circle.background as? GradientDrawable)?.setColor(
                if (highlighted) Color.parseColor("#E6C62828") else Color.parseColor("#CC1B2B24")
            )
            circle.scaleX = if (highlighted) 1.18f else 1.0f
            circle.scaleY = if (highlighted) 1.18f else 1.0f
        }
    }
    private fun createFloatingBubble() {
        val rootSize = dp(64)
        val circleSize = dp(54)
        val container = FrameLayout(this)

        val bubbleCircle = TextView(this).apply {
            text = "🌴"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 24f)
            gravity = Gravity.CENTER
            elevation = dp(6).toFloat()
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#145A43"))
                setStroke(dp(2), Color.parseColor("#C8A24A"))
            }
        }
        container.addView(bubbleCircle, FrameLayout.LayoutParams(circleSize, circleSize, Gravity.CENTER))

        val badge = TextView(this).apply {
            setTextColor(Color.parseColor("#102018"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 10f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(dp(4), dp(1), dp(4), dp(1))
            minWidth = dp(20)
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(10).toFloat()
                setColor(Color.parseColor("#E3C066"))
                setStroke(dp(1), Color.parseColor("#145A43"))
            }
        }
        container.addView(badge, FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, dp(19), Gravity.TOP or Gravity.END))
        badgeTextView = badge
        updateBubbleBadge()

        val (screenW, screenH) = screenMetrics()
        val params = WindowManager.LayoutParams(
            rootSize, rootSize, overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE, PixelFormat.TRANSLUCENT
        ).apply { gravity = Gravity.TOP or Gravity.START; x = screenW - rootSize - dp(8); y = screenH / 3 }

        var initialX = 0; var initialY = 0
        var initialTouchX = 0f; var initialTouchY = 0f
        var isDragging = false

        container.setOnTouchListener { v, event ->
            val lp = bubbleParams ?: return@setOnTouchListener false
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = lp.x; initialY = lp.y
                    initialTouchX = event.rawX; initialTouchY = event.rawY
                    isDragging = false; true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - initialTouchX).toInt()
                    val dy = (event.rawY - initialTouchY).toInt()
                    if (!isDragging && (abs(dx) > dp(6) || abs(dy) > dp(6))) {
                        isDragging = true
                        showDismissTarget(true, false)
                    }
                    if (isDragging) {
                        lp.x = initialX + dx; lp.y = initialY + dy
                        windowManager.updateViewLayout(v, lp)
                        val (sw, sh) = screenMetrics()
                        showDismissTarget(true, isPointInDismissZone(event.rawX, event.rawY, sw, sh))
                    }
                    true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    val (sw, sh) = screenMetrics()
                    if (isDragging) {
                        val inDismiss = isPointInDismissZone(event.rawX, event.rawY, sw, sh)
                        showDismissTarget(false, false)
                        if (inDismiss) {
                            triggerHaptic(v)
                            saveOverlayEnabled(false)
                            stopSelf()
                        } else {
                            snapToNearestEdge(v, lp, sw, rootSize)
                        }
                    } else {
                        v.performClick()
                        toggleExpandedPopup()
                    }
                    true
                }
                else -> false
            }
        }
        windowManager.addView(container, params)
        bubbleView = container
        bubbleParams = params
    }

    private fun isPointInDismissZone(rawX: Float, rawY: Float, sw: Int, sh: Int): Boolean =
        rawY >= sh - dp(140) && abs(rawX - sw / 2f) <= dp(90)

    private fun snapToNearestEdge(view: View, params: WindowManager.LayoutParams, screenW: Int, width: Int) {
        val margin = dp(8)
        val targetX = if (params.x + width / 2 < screenW / 2) margin else screenW - width - margin
        ValueAnimator.ofInt(params.x, targetX).apply {
            duration = 220
            interpolator = DecelerateInterpolator()
            addUpdateListener { anim ->
                if (bubbleView != null) {
                    params.x = anim.animatedValue as Int
                    try { windowManager.updateViewLayout(view, params) } catch (_: Exception) {}
                }
            }
            start()
        }
    }

    private fun toggleExpandedPopup() {
        if (popupScrim != null) removePopup() else showExpandedPopup()
    }

    private fun showExpandedPopup() {
        loadCounters()
        bubbleView?.visibility = View.GONE

        val scrim = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#66000000"))
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            setOnClickListener { removePopup() }
        }
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            setPadding(dp(18), dp(14), dp(18), dp(16))
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(20).toFloat()
                setColor(Color.parseColor("#F513221B"))
                setStroke(dp(2), Color.parseColor("#C8A24A"))
            }
            isClickable = true
        }

        val headerRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL }
        val appTitle = TextView(this).apply {
            text = "🌴 ابني جنتك • التسبيح السريع"
            setTextColor(Color.parseColor("#E3C066"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            typeface = Typeface.DEFAULT_BOLD
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        val minimizeBtn = TextView(this).apply {
            text = "تصغير ✕"
            setTextColor(Color.parseColor("#DDEEE5"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            setPadding(dp(10), dp(4), dp(10), dp(4))
            background = GradientDrawable().apply { cornerRadius = dp(10).toFloat(); setColor(Color.parseColor("#33FFFFFF")) }
            setOnClickListener { removePopup() }
        }
        headerRow.addView(appTitle); headerRow.addView(minimizeBtn); card.addView(headerRow)

        val switchRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER_VERTICAL; setPadding(0, dp(12), 0, dp(6)) }
        fun arrowBtn(label: String, delta: Int) = TextView(this).apply {
            text = label; setTextColor(Color.parseColor("#E3C066")); setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f); gravity = Gravity.CENTER
            setPadding(dp(12), dp(6), dp(12), dp(6))
            background = GradientDrawable().apply { cornerRadius = dp(10).toFloat(); setColor(Color.parseColor("#22C8A24A")) }
            setOnClickListener {
                currentDeedIndex = (currentDeedIndex + delta + deeds.size) % deeds.size
                saveDeedIndex(); loadCounters(); updatePopupViews()
            }
        }
        val titleView = TextView(this).apply {
            setTextColor(Color.parseColor("#A7F3D0")); setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f); typeface = Typeface.DEFAULT_BOLD; gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        switchRow.addView(arrowBtn("❮", -1)); switchRow.addView(titleView); switchRow.addView(arrowBtn("❯", 1))
        card.addView(switchRow); popupTitleView = titleView

        val dhikrView = TextView(this).apply {
            setTextColor(Color.WHITE); setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f); typeface = Typeface.DEFAULT_BOLD; gravity = Gravity.CENTER
            setPadding(dp(8), dp(8), dp(8), dp(12))
        }
        card.addView(dhikrView); popupDhikrView = dhikrView

        val tasbeehBtn = TextView(this).apply {
            text = "سبّح  (+1)"; setTextColor(Color.parseColor("#102018")); setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
            typeface = Typeface.DEFAULT_BOLD; gravity = Gravity.CENTER; setPadding(dp(16), dp(16), dp(16), dp(16))
            background = GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT, intArrayOf(Color.parseColor("#D4AF37"), Color.parseColor("#F0D37A"))).apply { cornerRadius = dp(16).toFloat() }
            setOnClickListener { btn ->
                triggerHaptic(btn); incrementCurrentDeed()
                btn.animate().scaleX(0.95f).scaleY(0.95f).setDuration(60).withEndAction {
                    btn.animate().scaleX(1f).scaleY(1f).setDuration(90).start()
                }.start()
            }
        }
        card.addView(tasbeehBtn, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(4); bottomMargin = dp(10) })

        val deedCountView = TextView(this).apply { setTextColor(Color.parseColor("#E3C066")); setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f); gravity = Gravity.CENTER; setPadding(0, 0, 0, dp(8)) }
        card.addView(deedCountView); popupDeedCountView = deedCountView

        val statsRow = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER }
        fun statBox(endMargin: Int, startMargin: Int) = TextView(this).apply {
            setTextColor(Color.WHITE); setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f); gravity = Gravity.CENTER; setPadding(dp(10), dp(8), dp(10), dp(8))
            background = GradientDrawable().apply { cornerRadius = dp(10).toFloat(); setColor(Color.parseColor("#24FFFFFF")) }
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply { marginEnd = endMargin; marginStart = startMargin }
        }
        val todayView = statBox(dp(6), 0); val totalView = statBox(0, dp(6))
        statsRow.addView(todayView); statsRow.addView(totalView); card.addView(statsRow)
        popupTodayView = todayView; popupTotalView = totalView

        val (screenW, _) = screenMetrics()
        scrim.addView(card, FrameLayout.LayoutParams((screenW * 0.88f).toInt().coerceAtMost(dp(360)), FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        windowManager.addView(scrim, WindowManager.LayoutParams(WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT, overlayWindowType(), WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN, PixelFormat.TRANSLUCENT))
        popupScrim = scrim
        updatePopupViews()
    }

    private fun removePopup() {
        popupScrim?.let { try { windowManager.removeView(it) } catch (_: Exception) {} }
        popupScrim = null; popupTitleView = null; popupDhikrView = null; popupTodayView = null; popupTotalView = null; popupDeedCountView = null
        bubbleView?.visibility = View.VISIBLE
    }

    private fun removeBubble() {
        bubbleView?.let { try { windowManager.removeView(it) } catch (_: Exception) {} }
        bubbleView = null; bubbleParams = null; badgeTextView = null
    }

    private fun removeDismissTarget() {
        dismissView?.let { try { windowManager.removeView(it) } catch (_: Exception) {} }
        dismissView = null; dismissCircle = null; isDismissVisible = false
    }

    private fun triggerHaptic(view: View) {
        view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator?.vibrate(VibrationEffect.createOneShot(18, VibrationEffect.DEFAULT_AMPLITUDE))
            } else {
                @Suppress("DEPRECATION")
                val v = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) v?.vibrate(VibrationEffect.createOneShot(18, VibrationEffect.DEFAULT_AMPLITUDE))
                else @Suppress("DEPRECATION") v?.vibrate(18)
            }
        } catch (_: Exception) {}
    }

    private fun todayDayKey(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    private fun parseJsonIntMap(raw: String?): MutableMap<String, Int> {
        val map = mutableMapOf<String, Int>()
        if (raw.isNullOrBlank()) return map
        try {
            val obj = JSONObject(raw)
            val keys = obj.keys()
            while (keys.hasNext()) { val k = keys.next(); map[k] = obj.optInt(k, 0) }
        } catch (_: Exception) {}
        return map
    }

    private fun encodeJsonIntMap(map: Map<String, Int>): String = JSONObject().apply { map.forEach { (k, v) -> put(k, v) } }.toString()

    private fun loadCounters() {
        val prefs = getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
        currentDeedIndex = prefs.getLong(KEY_DEED_INDEX, 0L).toInt().coerceIn(0, deeds.size - 1)
        val isSameDay = (prefs.getString(KEY_DAY, "") ?: "") == todayDayKey()
        val todayCats = if (isSameDay) parseJsonIntMap(prefs.getString(KEY_TODAY_CAT, null)) else mutableMapOf()
        val totalCats = parseJsonIntMap(prefs.getString(KEY_TOTAL_CAT, null))
        val todayDeeds = if (isSameDay) parseJsonIntMap(prefs.getString(KEY_TODAY_DEEDS, null)) else mutableMapOf()
        todayTotal = todayCats.values.sum()
        allTimeTotal = totalCats.values.sum()
        currentDeedTodayCount = todayDeeds[deeds[currentDeedIndex].id] ?: 0
    }

    private fun incrementCurrentDeed() {
        val prefs = getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
        val todayKey = todayDayKey()
        val isSameDay = (prefs.getString(KEY_DAY, "") ?: "") == todayKey
        val todayCats = if (isSameDay) parseJsonIntMap(prefs.getString(KEY_TODAY_CAT, null)) else mutableMapOf()
        val totalCats = parseJsonIntMap(prefs.getString(KEY_TOTAL_CAT, null))
        val todayDeeds = if (isSameDay) parseJsonIntMap(prefs.getString(KEY_TODAY_DEEDS, null)) else mutableMapOf()
        val totalDeeds = parseJsonIntMap(prefs.getString(KEY_TOTAL_DEEDS, null))

        val deed = deeds[currentDeedIndex]
        todayCats[deed.category] = (todayCats[deed.category] ?: 0) + 1
        totalCats[deed.category] = (totalCats[deed.category] ?: 0) + 1
        todayDeeds[deed.id] = (todayDeeds[deed.id] ?: 0) + 1
        totalDeeds[deed.id] = (totalDeeds[deed.id] ?: 0) + 1

        prefs.edit()
            .putString(KEY_DAY, todayKey)
            .putString(KEY_TODAY_CAT, encodeJsonIntMap(todayCats))
            .putString(KEY_TOTAL_CAT, encodeJsonIntMap(totalCats))
            .putString(KEY_TODAY_DEEDS, encodeJsonIntMap(todayDeeds))
            .putString(KEY_TOTAL_DEEDS, encodeJsonIntMap(totalDeeds))
            .apply()

        todayTotal = todayCats.values.sum()
        allTimeTotal = totalCats.values.sum()
        currentDeedTodayCount = todayDeeds[deed.id] ?: 0
        updateBubbleBadge()
        updatePopupViews()
    }

    private fun saveDeedIndex() = getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE).edit().putLong(KEY_DEED_INDEX, currentDeedIndex.toLong()).apply()
    private fun saveOverlayEnabled(enabled: Boolean) = getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE).edit().putBoolean(KEY_OVERLAY_ENABLED, enabled).apply()
    private fun updateBubbleBadge() { badgeTextView?.text = if (todayTotal > 999) "999+" else todayTotal.toString() }
    private fun updatePopupViews() {
        val deed = deeds[currentDeedIndex]
        popupTitleView?.text = deed.title
        popupDhikrView?.text = deed.dhikrText
        popupDeedCountView?.text = "هذا الذكر اليوم: $currentDeedTodayCount"
        popupTodayView?.text = "اليوم: $todayTotal"
        popupTotalView?.text = "الإجمالي: $allTimeTotal"
    }
}