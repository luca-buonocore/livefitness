package com.live.livefitness

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.BitmapFactory
import android.graphics.Color
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.io.File

/// Home screen widget: the day count, Bruno and how much is left today.
class LiveFitnessWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.livefitness_widget).apply {
                val days = widgetData.getInt("days", 0)
                setTextViewText(R.id.days, days.toString())
                setTextViewText(R.id.label, widgetData.getString("label", "giorni di allenamento"))
                setTextViewText(R.id.progress, widgetData.getString("progress", "Apri l’app per iniziare"))
                setTextViewText(R.id.line, widgetData.getString("line", ""))

                val fraction = widgetData.getFloat("fraction", 0f).coerceIn(0f, 1f)
                setProgressBar(R.id.bar, 1000, (fraction * 1000).toInt(), false)
                val color = try {
                    Color.parseColor(widgetData.getString("color", "#0F8A4F"))
                } catch (e: IllegalArgumentException) {
                    Color.parseColor("#0F8A4F")
                }
                setInt(R.id.barra, "setBackgroundColor", color)

                widgetData.getString("bruno", null)?.let { path ->
                    val f = File(path)
                    if (f.exists()) BitmapFactory.decodeFile(f.absolutePath)?.let { setImageViewBitmap(R.id.bruno, it) }
                }

                setOnClickPendingIntent(
                    R.id.root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
