package com.alexosuya.bankal

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.NumberFormat
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * BankAl's home-screen widget: this month's spend against the budget.
 *
 * The widget never computes anything. The app writes finished figures to
 * shared preferences after every rebuild of the month's totals (see
 * `WidgetBridge` in Dart), and this draws whatever is there. Because the
 * widget reads the same preferences file Flutter writes, a background SMS
 * scan updates it too -- the figures are there for the next redraw even when
 * no Flutter screen is open to ask for one.
 */
class MonthSpendWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { draw(context, manager, it) }
    }

    /** Resizing on older Android picks the layout here; 12+ does it itself. */
    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle,
    ) = draw(context, manager, id)

    companion object {
        /** Flutter's legacy shared_preferences file, and its key prefix. */
        private const val PREFS = "FlutterSharedPreferences"
        private const val SNAPSHOT_KEY = "flutter.widgetSnapshot"

        private fun component(context: Context) =
            ComponentName(context, MonthSpendWidget::class.java)

        /** Redraws every placed BankAl widget with the latest figures. */
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            manager.getAppWidgetIds(component(context)).forEach { draw(context, manager, it) }
        }

        fun isInstalled(context: Context): Boolean =
            AppWidgetManager.getInstance(context).getAppWidgetIds(component(context)).isNotEmpty()

        /**
         * Asks the launcher to place the widget. Android shows its own dialog
         * with a preview; one tap and it is on the home screen. Returns false
         * where that is not possible -- before Android 8, or a launcher that
         * does not support pinning -- so the app can show a guide instead.
         */
        fun requestPin(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
            val manager = AppWidgetManager.getInstance(context)
            if (!manager.isRequestPinAppWidgetSupported) return false
            return manager.requestPinAppWidget(component(context), null, null)
        }

        private fun draw(context: Context, manager: AppWidgetManager, id: Int) {
            val snapshot = Snapshot.load(context)
            val views = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // Android 12+: hand over both layouts and let the launcher
                // pick by the size the user gave the widget.
                RemoteViews(
                    mapOf(
                        SizeF(110f, 110f) to build(context, R.layout.widget_month_small, snapshot),
                        SizeF(250f, 110f) to build(context, R.layout.widget_month_medium, snapshot),
                    ),
                )
            } else {
                val minWidth = manager.getAppWidgetOptions(id)
                    .getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 110)
                val layout = if (minWidth >= 250) R.layout.widget_month_medium else R.layout.widget_month_small
                build(context, layout, snapshot)
            }
            manager.updateAppWidget(id, views)
        }

        private fun build(context: Context, layout: Int, s: Snapshot?): RemoteViews {
            val v = RemoteViews(context.packageName, layout)

            // A tap opens BankAl.
            val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            if (open != null) {
                v.setOnClickPendingIntent(
                    R.id.widget_root,
                    PendingIntent.getActivity(
                        context, 0, open,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    ),
                )
            }

            if (s == null) {
                // Before the app has written anything: say what to do, not zeros.
                v.setViewVisibility(R.id.content, View.GONE)
                v.setViewVisibility(R.id.empty, View.VISIBLE)
                return v
            }
            v.setViewVisibility(R.id.content, View.VISIBLE)
            v.setViewVisibility(R.id.empty, View.GONE)

            val medium = layout == R.layout.widget_month_medium
            v.setTextViewText(R.id.month, if (medium) "${s.monthName} so far" else s.monthName)
            v.setTextViewText(R.id.spent, s.money(s.spent))
            v.setTextViewText(R.id.percent, "${(s.usedFraction * 100).roundToInt()}%")
            v.setProgressBar(R.id.ring, 100, (s.usedFraction * 100).roundToInt(), false)
            v.setViewVisibility(R.id.ring, if (s.isOver) View.GONE else View.VISIBLE)
            v.setViewVisibility(R.id.ring_over, if (s.isOver) View.VISIBLE else View.GONE)
            v.setTextViewText(
                R.id.left,
                when {
                    s.budget <= 0 -> "No budget set"
                    s.isOver -> "${s.money(s.spent - s.budget)} over"
                    else -> "${s.money(s.budget - s.spent)} left"
                },
            )
            v.setTextColor(
                R.id.left,
                context.getColor(if (s.isOver) R.color.widget_over else R.color.widget_text_secondary),
            )

            if (medium) {
                val last = s.lastPaymentName
                v.setViewVisibility(R.id.last_payment, if (last == null) View.GONE else View.VISIBLE)
                if (last != null) {
                    v.setTextViewText(R.id.last_payment, "↗ $last · ${s.money(s.lastPaymentAmount)}")
                }
                v.setViewVisibility(R.id.pending, if (s.pending > 0) View.VISIBLE else View.GONE)
                v.setTextViewText(R.id.pending, "${s.pending} to sort")
            }
            return v
        }
    }

    /** The figures the app wrote; mirrors `WidgetSnapshot` on iPhone. */
    private class Snapshot(
        val monthName: String,
        val spent: Double,
        val budget: Double,
        val currency: String,
        val pending: Int,
        val lastPaymentName: String?,
        val lastPaymentAmount: Double,
    ) {
        val usedFraction: Double
            get() = if (budget > 0) (spent / budget).coerceIn(0.0, 1.0) else 0.0
        val isOver: Boolean get() = budget > 0 && spent > budget

        /** "₦84,500": whole units, grouped. Kobo is noise on a widget. */
        fun money(value: Double): String {
            val f = NumberFormat.getIntegerInstance()
            return currency + f.format(abs(value).roundToInt())
        }

        companion object {
            fun load(context: Context): Snapshot? {
                val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .getString(SNAPSHOT_KEY, null) ?: return null
                return try {
                    val j = JSONObject(raw)
                    val last = j.optJSONObject("lastPayment")
                    Snapshot(
                        monthName = j.getString("monthName"),
                        spent = j.getDouble("spent"),
                        budget = j.getDouble("budget"),
                        currency = j.getString("currency"),
                        pending = j.optInt("pending", 0),
                        lastPaymentName = last?.optString("name")?.takeIf { it.isNotBlank() },
                        lastPaymentAmount = last?.optDouble("amount", 0.0) ?: 0.0,
                    )
                } catch (e: Exception) {
                    null // Unreadable: show the empty state rather than crash the launcher.
                }
            }
        }
    }
}
