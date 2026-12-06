package com.jood.quran

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class DailyVerseWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        val title = widgetData.getString("daily_verse_title", "آية اليوم") ?: "آية اليوم"
        val verseText = widgetData.getString(
            "daily_verse_text",
            "﴿ أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ ﴾"
        ) ?: "﴿ أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ ﴾"
        val reference = widgetData.getString(
            "daily_verse_reference",
            "سورة الرعد • الآية 28"
        ) ?: "سورة الرعد • الآية 28"

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.daily_verse_widget).apply {
                setTextViewText(R.id.widget_title, title)
                setTextViewText(R.id.widget_verse_text, verseText)
                setTextViewText(R.id.widget_verse_ref, reference)

                val pendingIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java
                )
                setOnClickPendingIntent(R.id.widget_root, pendingIntent)
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
