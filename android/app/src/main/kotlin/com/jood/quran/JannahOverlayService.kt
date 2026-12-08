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
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Outline
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.text.TextUtils
import android.util.DisplayMetrics
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.ViewOutlineProvider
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
        private const val KEY_CYCLE_COUNTS = "flutter.jannah_overlay_cycle_counts"

        @Volatile
        var isRunning: Boolean = false
            private set

        @Volatile
        var onCountUpdatedListener: (() -> Unit)? = null
    }

    private data class DeedEntry(
        val id: String,
        val category: String,
        val emoji: String,
        val shortDhikr: String,
        val target: Int
    )

    private val deeds = listOf(
        DeedEntry("palm_tasbeeh", "palm", "🌴", "سبحان الله العظيم\nوبحمده", 33),
        DeedEntry("treasure_hawqala", "treasure", "⭐", "لا حول ولا قوة\nإلا بالله", 33),
        DeedEntry("tree_ghiras", "tree", "🌳", "سبحان الله والحمد لله\nولا إله إلا الله والله أكبر", 33),
        DeedEntry("palace_ikhlas", "palace", "🏰", "قراءة سورة الإخلاص", 33),
        DeedEntry("house_rawatib", "house", "🏡", "السنن الرواتب", 33),
        DeedEntry("deed_salawat", "goodDeeds", "✨", "اللهم صلِّ وسلِّم\nعلى نبينا محمد", 100),
        DeedEntry("deed_istighfar", "goodDeeds", "✨", "أستغفر الله العظيم\nوأتوب إليه", 100),
        DeedEntry("tree_kalimatan", "goodDeeds", "🌳", "سبحان الله وبحمده\nسبحان الله العظيم", 33)
    )

    private val mainHandler = Handler(Looper.getMainLooper())
    private lateinit var windowManager: WindowManager

    // Collapsed 56dp floating bubble
    private var bubbleView: FrameLayout? = null
    private var bubbleParams: WindowManager.LayoutParams? = null
    private var badgeTextView: TextView? = null

    // Bottom drag-to-dismiss target for the small bubble
    private var dismissView: FrameLayout? = null
    private var dismissCircle: TextView? = null
    private var isDismissVisible = false

    // Expanded 150dp Circular Floating Tasbih widget (no scrim, no dim behind)
    private var circularRoot: FrameLayout? = null
    private var circularParams: WindowManager.LayoutParams? = null
    private var ringView: CircularTasbihRingView? = null
    private var circleContentLayout: LinearLayout? = null
    private var emojiTextView: TextView? = null
    private var dhikrTextView: TextView? = null
    private var counterTextView: TextView? = null
    private var targetTextView: TextView? = null
    private var savedCircleX: Int? = null
    private var savedCircleY: Int? = null

    private var currentDeedIndex = 0
    private var todayTotal = 0
    private var currentCycleCount = 0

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
                updateCircularViews(animateRing = true)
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
            updateCircularViews(animateRing = false)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        isRunning = false
        mainHandler.removeCallbacksAndMessages(null)
        removeCircularPopup()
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
            PendingIntent.getActivity(
                this, 0, it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }
        val notification: Notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("مسبحة ابني جنتك العائمة نشطة")
            .setContentText("اضغط على الأيقونة العائمة للتسبيح السريع في أي وقت")
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setSilent(true)
            .setOngoing(true)
            .setContentIntent(launchPending)
            .addAction(0, "إيقاف", stopPending)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "أيقونة ابني جنتك العائمة",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "إشعار صامت يبقي مسبحة التسبيح السريع العائمة نشطة"
                setShowBadge(false)
            }
            getSystemService(NotificationManager::class.java)?.createNotificationChannel(channel)
        }
    }

    private fun overlayWindowType(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else
            @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE

    private fun dp(value: Int): Int =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()

    private fun dpF(value: Float): Float =
        TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value,
            resources.displayMetrics
        )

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
                setColor(Color.parseColor("#FF1B2B24"))
                setStroke(dp(2), Color.parseColor("#FFC8A24A"))
            }
        }
        container.addView(circle, FrameLayout.LayoutParams(dp(58), dp(58), Gravity.CENTER))
        container.visibility = View.GONE
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            dp(96),
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            y = dp(24)
        }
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
                if (highlighted) Color.parseColor("#FFC62828") else Color.parseColor("#FF1B2B24")
            )
            circle.scaleX = if (highlighted) 1.18f else 1.0f
            circle.scaleY = if (highlighted) 1.18f else 1.0f
        }
    }

    private fun createFloatingBubble() {
        val rootSize = dp(60)
        val circleSize = dp(52)
        val container = FrameLayout(this)

        val bubbleCircle = TextView(this).apply {
            text = "🌴"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 23f)
            gravity = Gravity.CENTER
            elevation = dp(6).toFloat()
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#FF145A43"))
                setStroke(dp(2), Color.parseColor("#FFC8A24A"))
            }
        }
        container.addView(bubbleCircle, FrameLayout.LayoutParams(circleSize, circleSize, Gravity.CENTER))

        val badge = TextView(this).apply {
            setTextColor(Color.parseColor("#FF102018"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 10f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(dp(4), dp(1), dp(4), dp(1))
            minWidth = dp(20)
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(10).toFloat()
                setColor(Color.parseColor("#FFE3C066"))
                setStroke(dp(1), Color.parseColor("#FF145A43"))
            }
        }
        container.addView(
            badge,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.WRAP_CONTENT,
                dp(19),
                Gravity.TOP or Gravity.END
            )
        )
        badgeTextView = badge
        updateBubbleBadge()

        val (screenW, screenH) = screenMetrics()
        val params = WindowManager.LayoutParams(
            rootSize,
            rootSize,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = screenW - rootSize - dp(8)
            y = screenH / 3
        }

        var initialX = 0
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f
        var isDragging = false

        container.setOnTouchListener { v, event ->
            val lp = bubbleParams ?: return@setOnTouchListener false
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = lp.x
                    initialY = lp.y
                    initialTouchX = event.rawX
                    initialTouchY = event.rawY
                    isDragging = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - initialTouchX).toInt()
                    val dy = (event.rawY - initialTouchY).toInt()
                    if (!isDragging && (abs(dx) > dp(6) || abs(dy) > dp(6))) {
                        isDragging = true
                        showDismissTarget(true, false)
                    }
                    if (isDragging) {
                        lp.x = initialX + dx
                        lp.y = initialY + dy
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
                        toggleCircularPopup()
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

    private fun snapToNearestEdge(
        view: View,
        params: WindowManager.LayoutParams,
        screenW: Int,
        width: Int
    ) {
        val margin = dp(8)
        val targetX = if (params.x + width / 2 < screenW / 2) margin else screenW - width - margin
        ValueAnimator.ofInt(params.x, targetX).apply {
            duration = 220
            interpolator = DecelerateInterpolator()
            addUpdateListener { anim ->
                if (bubbleView != null) {
                    params.x = anim.animatedValue as Int
                    try {
                        windowManager.updateViewLayout(view, params)
                    } catch (_: Exception) {}
                }
            }
            start()
        }
    }

    private fun toggleCircularPopup() {
        if (circularRoot != null) removeCircularPopup() else showCircularPopup()
    }

    private fun showCircularPopup() {
        if (circularRoot != null) return
        loadCounters()
        bubbleView?.visibility = View.GONE

        val frameSize = dp(168)
        val circleSize = dp(152)

        // Root transparent frame (LTR layout coordinates so rim buttons sit on Top-Left & Bottom-Left)
        val root = FrameLayout(this).apply {
            layoutDirection = View.LAYOUT_DIRECTION_LTR
            clipChildren = false
            clipToPadding = false
        }

        // Main 152dp 100%-opaque emerald circle container with true circular elevation shadow
        val circleFrame = FrameLayout(this).apply {
            elevation = dpF(12f)
            outlineProvider = object : ViewOutlineProvider() {
                override fun getOutline(view: View, outline: Outline) {
                    outline.setOval(0, 0, view.width, view.height)
                }
            }
            clipToOutline = true
        }

        val customRing = CircularTasbihRingView(this)
        circleFrame.addView(
            customRing,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )
        ringView = customRing

        // Centered vertical content inside the 152dp circle
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            gravity = Gravity.CENTER
            setPadding(dp(18), dp(14), dp(18), dp(12))
        }

        val emojiTv = TextView(this).apply {
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
            gravity = Gravity.CENTER
            includeFontPadding = false
        }
        val dhikrTv = TextView(this).apply {
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.2f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            maxLines = 2
            ellipsize = TextUtils.TruncateAt.END
            setLineSpacing(dpF(1f), 1.05f)
            setPadding(0, dp(3), 0, dp(3))
        }
        val countTv = TextView(this).apply {
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 19f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            includeFontPadding = false
        }
        val targetTv = TextView(this).apply {
            setTextColor(Color.parseColor("#FFD8BE74"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 10f)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            includeFontPadding = false
        }
        val hintTv = TextView(this).apply {
            text = "سبّح"
            setTextColor(Color.parseColor("#FF89A899"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 9.5f)
            gravity = Gravity.CENTER
            includeFontPadding = false
            setPadding(0, dp(1), 0, 0)
        }

        content.addView(emojiTv)
        content.addView(dhikrTv)
        content.addView(countTv)
        content.addView(targetTv)
        content.addView(hintTv)

        circleFrame.addView(
            content,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
                Gravity.CENTER
            )
        )
        circleContentLayout = content
        emojiTextView = emojiTv
        dhikrTextView = dhikrTv
        counterTextView = countTv
        targetTextView = targetTv

        root.addView(
            circleFrame,
            FrameLayout.LayoutParams(circleSize, circleSize, Gravity.CENTER)
        )

        // Helper for the two 25dp mini circular edge buttons on the left rim (× and ⇄)
        fun createMiniEdgeButton(symbol: String, textSizeSp: Float, textColorHex: String): TextView {
            return TextView(this).apply {
                text = symbol
                setTextColor(Color.parseColor(textColorHex))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, textSizeSp)
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                includeFontPadding = false
                elevation = dpF(14f)
                background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(Color.parseColor("#FF0F3A2A"))
                    setStroke(dp(1).coerceAtLeast(1), Color.parseColor("#FFD4AF37"))
                }
            }
        }

        val btnSize = dp(25)
        val rimOffset = dp(15)

        // 1. Top-Left Rim Button: Minimize (×)
        val closeEdgeBtn = createMiniEdgeButton("✕", 11.5f, "#FFE8F0EC").apply {
            setOnClickListener { v ->
                triggerHaptic(v)
                removeCircularPopup()
            }
        }
        root.addView(
            closeEdgeBtn,
            FrameLayout.LayoutParams(btnSize, btnSize, Gravity.TOP or Gravity.LEFT).apply {
                leftMargin = rimOffset
                topMargin = rimOffset
            }
        )

        // 2. Bottom-Left Rim Button: Switch Dhikr (⇄)
        val switchEdgeBtn = createMiniEdgeButton("⇄", 12.5f, "#FFE5C158").apply {
            setOnClickListener { v ->
                triggerHaptic(v)
                switchDeed(1)
            }
        }
        root.addView(
            switchEdgeBtn,
            FrameLayout.LayoutParams(btnSize, btnSize, Gravity.BOTTOM or Gravity.LEFT).apply {
                leftMargin = rimOffset
                bottomMargin = rimOffset
            }
        )

        // Initial position near the bubble (clamped cleanly inside screen bounds)
        val (screenW, screenH) = screenMetrics()
        val defaultX = (bubbleParams?.x ?: (screenW - frameSize - dp(10)))
            .let { bx ->
                if (bx > screenW / 2) (screenW - frameSize - dp(8))
                else dp(8)
            }
        val defaultY = ((bubbleParams?.y ?: (screenH / 3)) - dp(44))
            .coerceIn(dp(36), (screenH - frameSize - dp(48)).coerceAtLeast(dp(36)))

        val params = WindowManager.LayoutParams(
            frameSize,
            frameSize,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.LEFT
            x = savedCircleX?.coerceIn(0, (screenW - frameSize).coerceAtLeast(0)) ?: defaultX
            y = savedCircleY?.coerceIn(dp(24), (screenH - frameSize - dp(24)).coerceAtLeast(dp(24))) ?: defaultY
        }

        // Collapse back to 56dp bubble on outside touch
        root.setOnTouchListener { _, event ->
            if (event.action == MotionEvent.ACTION_OUTSIDE) {
                removeCircularPopup()
                true
            } else {
                false
            }
        }

        // Unified Gesture Handler on the 152dp Circle:
        // Tap (+1 + bounce + floating +1), Long-Press (reset cycle), Horizontal Swipe (switch Dhikr), or Drag!
        var downRawX = 0f
        var downRawY = 0f
        var startWinX = 0
        var startWinY = 0
        var downTime = 0L
        var isDraggingCircle = false
        var longPressTriggered = false

        val longPressRunnable = Runnable {
            if (!isDraggingCircle && circularRoot != null) {
                longPressTriggered = true
                triggerStrongHaptic(circleFrame)
                resetCurrentCycle()
            }
        }

        circleFrame.setOnTouchListener { _, event ->
            val lp = circularParams ?: return@setOnTouchListener false
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    downRawX = event.rawX
                    downRawY = event.rawY
                    startWinX = lp.x
                    startWinY = lp.y
                    downTime = System.currentTimeMillis()
                    isDraggingCircle = false
                    longPressTriggered = false
                    circleFrame.animate().scaleX(0.96f).scaleY(0.96f).setDuration(70).start()
                    mainHandler.postDelayed(longPressRunnable, 520L)
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downRawX
                    val dy = event.rawY - downRawY
                    val absDx = abs(dx)
                    val absDy = abs(dy)
                    val elapsed = System.currentTimeMillis() - downTime

                    if (absDx > dp(8) || absDy > dp(8)) {
                        mainHandler.removeCallbacks(longPressRunnable)
                    }

                    // Enter smooth window-drag if moving vertically/diagonally or holding & dragging
                    if (!isDraggingCircle && !longPressTriggered) {
                        val isVerticalOrDiagonalMove = absDy > dp(12) && absDy >= absDx * 0.75f
                        val isSustainedDrag = (elapsed > 170L && (absDx > dp(14) || absDy > dp(14))) ||
                            absDx > dp(58) || absDy > dp(58)
                        if (isVerticalOrDiagonalMove || isSustainedDrag) {
                            isDraggingCircle = true
                            circleFrame.animate().scaleX(1f).scaleY(1f).setDuration(80).start()
                        }
                    }

                    if (isDraggingCircle) {
                        val (sw, sh) = screenMetrics()
                        lp.x = (startWinX + dx.toInt()).coerceIn(0, (sw - frameSize).coerceAtLeast(0))
                        lp.y = (startWinY + dy.toInt()).coerceIn(dp(20), (sh - frameSize - dp(20)).coerceAtLeast(dp(20)))
                        savedCircleX = lp.x
                        savedCircleY = lp.y
                        try {
                            windowManager.updateViewLayout(root, lp)
                        } catch (_: Exception) {}
                    }
                    true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    mainHandler.removeCallbacks(longPressRunnable)
                    val dx = event.rawX - downRawX
                    val dy = event.rawY - downRawY
                    val absDx = abs(dx)
                    val absDy = abs(dy)
                    val elapsed = System.currentTimeMillis() - downTime

                    if (event.actionMasked == MotionEvent.ACTION_CANCEL || longPressTriggered || isDraggingCircle) {
                        circleFrame.animate().scaleX(1f).scaleY(1f).setDuration(90).start()
                    } else if (elapsed < 280L && absDx >= dp(22) && absDx > absDy * 1.35f) {
                        // Quick horizontal swipe -> switch Dhikr smoothly
                        circleFrame.animate().scaleX(1f).scaleY(1f).setDuration(80).start()
                        triggerHaptic(circleFrame)
                        switchDeed(if (dx < 0) 1 else -1)
                    } else {
                        // Single tap -> +1 Tasbih with scale bounce & floating +1
                        triggerHaptic(circleFrame)
                        incrementCurrentDeed()
                        playBounceAndFloatingPlusOne(circleFrame)
                    }
                    true
                }
                else -> false
            }
        }

        windowManager.addView(root, params)
        circularRoot = root
        circularParams = params
        updateCircularViews(animateRing = false)

        // Smooth pop-in entrance animation
        root.scaleX = 0.72f
        root.scaleY = 0.72f
        root.alpha = 0f
        root.animate()
            .scaleX(1f)
            .scaleY(1f)
            .alpha(1f)
            .setDuration(170)
            .setInterpolator(DecelerateInterpolator())
            .start()
    }
    private fun playBounceAndFloatingPlusOne(circleFrame: FrameLayout) {
        circleFrame.animate()
            .scaleX(1.035f)
            .scaleY(1.035f)
            .setDuration(75)
            .withEndAction {
                circleFrame.animate().scaleX(1f).scaleY(1f).setDuration(95).start()
            }
            .start()

        val plusOne = TextView(this).apply {
            text = "+1"
            setTextColor(Color.parseColor("#FFF7D97E"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            typeface = Typeface.DEFAULT_BOLD
            setShadowLayer(dpF(6f), 0f, 0f, Color.parseColor("#CCF5C84C"))
        }
        val lp = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.WRAP_CONTENT,
            FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.BOTTOM or Gravity.RIGHT
        ).apply {
            rightMargin = dp(26)
            bottomMargin = dp(24)
        }
        circleFrame.addView(plusOne, lp)
        plusOne.animate()
            .translationY(-dpF(26f))
            .alpha(0f)
            .setDuration(460)
            .setInterpolator(DecelerateInterpolator())
            .withEndAction {
                try {
                    circleFrame.removeView(plusOne)
                } catch (_: Exception) {}
            }
            .start()
    }

    private fun switchDeed(delta: Int) {
        currentDeedIndex = (currentDeedIndex + delta + deeds.size) % deeds.size
        saveDeedIndex()
        loadCounters()
        val content = circleContentLayout
        if (content != null) {
            val slideOut = if (delta > 0) -dpF(14f) else dpF(14f)
            content.animate()
                .translationX(slideOut)
                .alpha(0.15f)
                .setDuration(85)
                .withEndAction {
                    updateCircularViews(animateRing = true)
                    content.translationX = -slideOut
                    content.animate()
                        .translationX(0f)
                        .alpha(1f)
                        .setDuration(110)
                        .start()
                }
                .start()
        } else {
            updateCircularViews(animateRing = true)
        }
    }

    private fun removeCircularPopup() {
        circularRoot?.let {
            try {
                windowManager.removeView(it)
            } catch (_: Exception) {}
        }
        circularRoot = null
        circularParams = null
        ringView = null
        circleContentLayout = null
        emojiTextView = null
        dhikrTextView = null
        counterTextView = null
        targetTextView = null
        bubbleView?.visibility = View.VISIBLE
    }

    private fun removeBubble() {
        bubbleView?.let {
            try {
                windowManager.removeView(it)
            } catch (_: Exception) {}
        }
        bubbleView = null
        bubbleParams = null
        badgeTextView = null
    }

    private fun removeDismissTarget() {
        dismissView?.let {
            try {
                windowManager.removeView(it)
            } catch (_: Exception) {}
        }
        dismissView = null
        dismissCircle = null
        isDismissVisible = false
    }

    private fun triggerHaptic(view: View) {
        view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
        vibrateMs(16L)
    }

    private fun triggerStrongHaptic(view: View) {
        view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
        vibrateMs(42L)
    }

    private fun vibrateMs(ms: Long) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)
                    ?.defaultVibrator
                    ?.vibrate(VibrationEffect.createOneShot(ms, VibrationEffect.DEFAULT_AMPLITUDE))
            } else {
                @Suppress("DEPRECATION")
                val v = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    v?.vibrate(VibrationEffect.createOneShot(ms, VibrationEffect.DEFAULT_AMPLITUDE))
                } else {
                    @Suppress("DEPRECATION")
                    v?.vibrate(ms)
                }
            }
        } catch (_: Exception) {}
    }

    private fun todayDayKey(): String =
        SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    private fun parseJsonIntMap(raw: String?): MutableMap<String, Int> {
        val map = mutableMapOf<String, Int>()
        if (raw.isNullOrBlank()) return map
        try {
            val obj = JSONObject(raw)
            val keys = obj.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                map[k] = obj.optInt(k, 0)
            }
        } catch (_: Exception) {}
        return map
    }

    private fun encodeJsonIntMap(map: Map<String, Int>): String =
        JSONObject().apply { map.forEach { (k, v) -> put(k, v) } }.toString()

    private fun loadCounters() {
        val prefs = getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
        currentDeedIndex = prefs.getLong(KEY_DEED_INDEX, 0L).toInt().coerceIn(0, deeds.size - 1)
        val isSameDay = (prefs.getString(KEY_DAY, "") ?: "") == todayDayKey()
        val todayCats = if (isSameDay) parseJsonIntMap(prefs.getString(KEY_TODAY_CAT, null)) else mutableMapOf()
        val todayDeeds = if (isSameDay) parseJsonIntMap(prefs.getString(KEY_TODAY_DEEDS, null)) else mutableMapOf()
        val cycleMap = if (isSameDay) parseJsonIntMap(prefs.getString(KEY_CYCLE_COUNTS, null)) else mutableMapOf()

        todayTotal = todayCats.values.sum()
        val deed = deeds[currentDeedIndex]
        currentCycleCount = if (cycleMap.containsKey(deed.id)) {
            cycleMap[deed.id] ?: 0
        } else {
            val rawToday = todayDeeds[deed.id] ?: 0
            if (rawToday == 0) 0 else ((rawToday - 1) % deed.target) + 1
        }
    }

    private fun resetCurrentCycle() {
        val prefs = getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
        val todayKey = todayDayKey()
        val isSameDay = (prefs.getString(KEY_DAY, "") ?: "") == todayKey
        val cycleMap = if (isSameDay) parseJsonIntMap(prefs.getString(KEY_CYCLE_COUNTS, null)) else mutableMapOf()
        val deed = deeds[currentDeedIndex]
        cycleMap[deed.id] = 0
        prefs.edit()
            .putString(KEY_DAY, todayKey)
            .putString(KEY_CYCLE_COUNTS, encodeJsonIntMap(cycleMap))
            .apply()
        currentCycleCount = 0
        updateCircularViews(animateRing = true)
    }

    private fun incrementCurrentDeed() {
        val prefs = getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
        val todayKey = todayDayKey()
        val isSameDay = (prefs.getString(KEY_DAY, "") ?: "") == todayKey
        val todayCats = if (isSameDay) parseJsonIntMap(prefs.getString(KEY_TODAY_CAT, null)) else mutableMapOf()
        val totalCats = parseJsonIntMap(prefs.getString(KEY_TOTAL_CAT, null))
        val todayDeeds = if (isSameDay) parseJsonIntMap(prefs.getString(KEY_TODAY_DEEDS, null)) else mutableMapOf()
        val totalDeeds = parseJsonIntMap(prefs.getString(KEY_TOTAL_DEEDS, null))
        val cycleMap = if (isSameDay) parseJsonIntMap(prefs.getString(KEY_CYCLE_COUNTS, null)) else mutableMapOf()

        val deed = deeds[currentDeedIndex]
        todayCats[deed.category] = (todayCats[deed.category] ?: 0) + 1
        totalCats[deed.category] = (totalCats[deed.category] ?: 0) + 1
        todayDeeds[deed.id] = (todayDeeds[deed.id] ?: 0) + 1
        totalDeeds[deed.id] = (totalDeeds[deed.id] ?: 0) + 1

        val nextCycle = if (currentCycleCount >= deed.target) 1 else (currentCycleCount + 1)
        cycleMap[deed.id] = nextCycle
        if (nextCycle == deed.target) {
            vibrateMs(38L)
        }

        prefs.edit()
            .putString(KEY_DAY, todayKey)
            .putString(KEY_TODAY_CAT, encodeJsonIntMap(todayCats))
            .putString(KEY_TOTAL_CAT, encodeJsonIntMap(totalCats))
            .putString(KEY_TODAY_DEEDS, encodeJsonIntMap(todayDeeds))
            .putString(KEY_TOTAL_DEEDS, encodeJsonIntMap(totalDeeds))
            .putString(KEY_CYCLE_COUNTS, encodeJsonIntMap(cycleMap))
            .apply()

        todayTotal = todayCats.values.sum()
        currentCycleCount = nextCycle
        updateBubbleBadge()
        updateCircularViews(animateRing = true)
        mainHandler.post { onCountUpdatedListener?.invoke() }
    }

    private fun saveDeedIndex() =
        getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putLong(KEY_DEED_INDEX, currentDeedIndex.toLong())
            .apply()

    private fun saveOverlayEnabled(enabled: Boolean) =
        getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_OVERLAY_ENABLED, enabled)
            .apply()

    private fun updateBubbleBadge() {
        badgeTextView?.text = if (todayTotal > 999) "999+" else todayTotal.toString()
    }

    private fun updateCircularViews(animateRing: Boolean) {
        val deed = deeds[currentDeedIndex]
        emojiTextView?.text = deed.emoji
        dhikrTextView?.text = deed.shortDhikr
        counterTextView?.text = currentCycleCount.toString()
        targetTextView?.text = "/ ${deed.target}"
        val fraction = (currentCycleCount.toFloat() / deed.target.toFloat()).coerceIn(0f, 1f)
        ringView?.setProgress(fraction, animate = animateRing)
    }

    /**
     * Custom circular canvas view rendering:
     * 1. 100% solid opaque emerald radial gradient fill (#FF174F3B -> #FF0A281E)
     * 2. Outer metallic gold hairline border
     * 3. Inner progress track + glowing golden progress arc + bright tip dot
     */
    private inner class CircularTasbihRingView(context: Context) : View(context) {
        private var currentProgress = 0f
        private var progressAnimator: ValueAnimator? = null
        private val arcRect = RectF()

        private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = Color.parseColor("#FF0F3B2B")
        }
        private val outerBorderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = dpF(1.8f)
            color = Color.parseColor("#FFCFA74E")
        }
        private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = dpF(4f)
            color = Color.parseColor("#FF194B38")
        }
        private val glowArcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeWidth = dpF(9.5f)
            color = Color.parseColor("#42F6D574")
        }
        private val goldArcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
            strokeWidth = dpF(4.2f)
            color = Color.parseColor("#FFF4D16A")
        }
        private val tipDotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = Color.parseColor("#FFFFEEB0")
        }

        override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
            super.onSizeChanged(w, h, oldw, oldh)
            if (w > 0 && h > 0) {
                val r = (w.coerceAtMost(h) / 2f).coerceAtLeast(1f)
                bgPaint.shader = android.graphics.RadialGradient(
                    w / 2f,
                    h * 0.38f,
                    r,
                    intArrayOf(
                        Color.parseColor("#FF18533E"),
                        Color.parseColor("#FF0E3728"),
                        Color.parseColor("#FF09251B")
                    ),
                    floatArrayOf(0f, 0.68f, 1f),
                    android.graphics.Shader.TileMode.CLAMP
                )
            }
        }

        fun setProgress(target: Float, animate: Boolean) {
            val clamped = target.coerceIn(0f, 1f)
            progressAnimator?.cancel()
            if (!animate) {
                currentProgress = clamped
                invalidate()
                return
            }
            progressAnimator = ValueAnimator.ofFloat(currentProgress, clamped).apply {
                duration = 170L
                interpolator = DecelerateInterpolator()
                addUpdateListener { anim ->
                    currentProgress = anim.animatedValue as Float
                    invalidate()
                }
                start()
            }
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val w = width.toFloat()
            val h = height.toFloat()
            if (w <= 0f || h <= 0f) return
            val cx = w / 2f
            val cy = h / 2f
            val radius = (w.coerceAtMost(h) / 2f)

            // 1. 100% Solid Opaque Emerald Circle
            canvas.drawCircle(cx, cy, radius, bgPaint)

            // 2. Outer Gold Rim
            val borderHalf = outerBorderPaint.strokeWidth / 2f
            canvas.drawCircle(cx, cy, radius - borderHalf, outerBorderPaint)

            // 3. Inner Track & Glowing Golden Progress Arc
            val inset = dpF(8.5f)
            arcRect.set(inset, inset, w - inset, h - inset)
            canvas.drawOval(arcRect, trackPaint)

            if (currentProgress > 0.002f) {
                val startDeg = -86f
                val sweepDeg = 360f * currentProgress
                canvas.drawArc(arcRect, startDeg, sweepDeg, false, glowArcPaint)
                canvas.drawArc(arcRect, startDeg, sweepDeg, false, goldArcPaint)

                // Bright glowing tip dot at leading edge of the arc
                val endRad = Math.toRadians((startDeg + sweepDeg).toDouble())
                val arcRadius = (w - 2f * inset) / 2f
                val tipX = cx + (arcRadius * kotlin.math.cos(endRad)).toFloat()
                val tipY = cy + (arcRadius * kotlin.math.sin(endRad)).toFloat()
                canvas.drawCircle(tipX, tipY, dpF(2.4f), tipDotPaint)
            }
        }
    }
}