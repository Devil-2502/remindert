package com.appremind.app_remind

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/** Dữ liệu widget do app gửi sang (lưu trong SharedPreferences riêng của app). */
object WidgetData {
    private const val PREFS = "remindert_widget"
    private const val KEY = "data"

    private const val HIDDEN = "hidden" // Việc vừa tích trên widget, ẩn ngay trong lúc chờ lưu.
    private const val UNDO_ID = "undo_id"
    private const val UNDO_TITLE = "undo_title"
    private const val UNDO_AT = "undo_at"
    /** Nút Hoàn tác trên widget hiện trong 2 phút sau khi tích Xong. */
    const val UNDO_MS = 120_000L

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Dữ liệu mới từ app: bỏ danh sách ẩn tạm (dữ liệu mới đã đúng). */
    fun save(ctx: Context, json: String) {
        prefs(ctx).edit().putString(KEY, json).remove(HIDDEN).apply()
    }

    fun hidden(ctx: Context): Set<Int> =
        (prefs(ctx).getString(HIDDEN, "") ?: "").split(',').mapNotNull { it.toIntOrNull() }.toSet()

    /** Tích Xong: ẩn việc ngay và nhớ để hiện nút Hoàn tác. */
    fun markDone(ctx: Context, id: Int, title: String) {
        val ids = hidden(ctx) + id
        prefs(ctx).edit()
            .putString(HIDDEN, ids.joinToString(","))
            .putInt(UNDO_ID, id)
            .putString(UNDO_TITLE, title)
            .putLong(UNDO_AT, System.currentTimeMillis())
            .apply()
    }

    fun clearUndo(ctx: Context) {
        prefs(ctx).edit().remove(UNDO_ID).remove(UNDO_TITLE).remove(UNDO_AT).apply()
    }

    /** (id, tên) của việc vừa tích nếu còn trong 2 phút; không thì null. */
    fun undo(ctx: Context): Pair<Int, String>? {
        val p = prefs(ctx)
        val at = p.getLong(UNDO_AT, 0L)
        if (at == 0L || System.currentTimeMillis() - at > UNDO_MS) return null
        val id = p.getInt(UNDO_ID, -1)
        return if (id < 0) null else id to (p.getString(UNDO_TITLE, "") ?: "")
    }

    /** Intent gửi tới [WidgetActionReceiver] (không mở app). */
    fun action(ctx: Context, action: String, id: Int, title: String, requestCode: Int): PendingIntent {
        val intent = Intent(ctx, WidgetActionReceiver::class.java)
            .setAction(action)
            .setData(Uri.parse("remindert://widget/$action/$id"))
            .putExtra("id", id)
            .putExtra("title", title)
        return PendingIntent.getBroadcast(ctx, requestCode, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun load(ctx: Context): JSONObject? = try {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)?.let { JSONObject(it) }
    } catch (e: Exception) {
        null
    }

    fun refreshAll(ctx: Context) {
        val mgr = AppWidgetManager.getInstance(ctx)
        for (id in mgr.getAppWidgetIds(ComponentName(ctx, TodayWidget::class.java))) {
            mgr.updateAppWidget(id, TodayWidget.build(ctx))
        }
        for (id in mgr.getAppWidgetIds(ComponentName(ctx, HabitWidget::class.java))) {
            mgr.updateAppWidget(id, HabitWidget.build(ctx))
        }
        for (id in mgr.getAppWidgetIds(ComponentName(ctx, CountdownWidget::class.java))) {
            mgr.updateAppWidget(id, CountdownWidget.build(ctx))
        }
        for (id in mgr.getAppWidgetIds(ComponentName(ctx, BentoWidget::class.java))) {
            mgr.updateAppWidget(id, BentoWidget.build(ctx, mgr.getAppWidgetOptions(id)))
        }
        for (id in mgr.getAppWidgetIds(ComponentName(ctx, BuddyWidget::class.java))) {
            mgr.updateAppWidget(id, BuddyWidget.build(ctx))
        }
    }

    /** Việc của hôm nay sau khi bỏ những việc vừa tích (chờ lưu). */
    fun visibleTasks(ctx: Context, data: JSONObject): List<JSONObject> {
        val hide = hidden(ctx)
        val arr = data.optJSONArray("tasks") ?: return emptyList()
        return (0 until arr.length()).mapNotNull { arr.optJSONObject(it) }.filter { it.optInt("id", -1) !in hide }
    }

    /** (còn, xong) đã tính cả những việc vừa tích. */
    fun counts(ctx: Context, data: JSONObject): Pair<Int, Int> {
        val arr = data.optJSONArray("tasks")
        val hide = hidden(ctx)
        var justDone = 0
        if (arr != null) for (i in 0 until arr.length()) if (arr.optJSONObject(i)?.optInt("id", -1) in hide) justDone++
        return (data.optInt("open_count") - justDone).coerceAtLeast(0) to data.optInt("done_count") + justDone
    }

    fun title(ctx: Context, data: JSONObject, t: JSONObject): String {
        val raw = t.optString("title")
        return if (data.optBoolean("private") || raw.isEmpty()) ctx.getString(R.string.widget_private_task) else raw
    }

    /** Intent tường minh mở app tới [target] (today, quickadd, focus, task:ID, habitlog:ID). */
    fun open(ctx: Context, target: String, requestCode: Int): PendingIntent {
        val intent = Intent(ctx, MainActivity::class.java)
            .setAction(Intent.ACTION_VIEW)
            .setData(Uri.parse("remindert://open/" + Uri.encode(target)))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(ctx, requestCode, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun todayKey(): Int {
        val c = Calendar.getInstance()
        return c.get(Calendar.YEAR) * 10000 + (c.get(Calendar.MONTH) + 1) * 100 + c.get(Calendar.DAY_OF_MONTH)
    }

    fun hhmm(ms: Long): String = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(ms))

    /**
     * Dữ liệu của hôm nay, hoặc null nếu đã cũ. App gửi kèm bản "ngày mai"
     * (khối next) để sang ngày mới widget vẫn đúng khi app chưa được mở lại.
     */
    fun fresh(ctx: Context): JSONObject? {
        val d = load(ctx) ?: return null
        val today = todayKey()
        if (d.optInt("day") == today) return d
        val next = d.optJSONObject("next")
        return if (next != null && next.optInt("day") == today) next else null
    }
}

/** Widget "Hôm nay": số việc, tối đa 4 việc, trạng thái tập trung, nút thêm nhanh. */
class TodayWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) appWidgetManager.updateAppWidget(id, build(context))
    }

    companion object {
        private val rows = intArrayOf(R.id.widget_row1, R.id.widget_row2, R.id.widget_row3, R.id.widget_row4)
        private val lines = intArrayOf(R.id.widget_line1, R.id.widget_line2, R.id.widget_line3, R.id.widget_line4)
        private val checks = intArrayOf(R.id.widget_check1, R.id.widget_check2, R.id.widget_check3, R.id.widget_check4)

        fun build(ctx: Context): RemoteViews {
            val v = WidgetTheme.views(ctx, R.layout.widget_today)
            v.setOnClickPendingIntent(R.id.widget_header, WidgetData.open(ctx, "today", 1))
            v.setOnClickPendingIntent(R.id.widget_add, WidgetData.open(ctx, "quickadd", 2))
            v.setOnClickPendingIntent(R.id.widget_focus, WidgetData.open(ctx, "focus", 3))
            val data = WidgetData.fresh(ctx)
            if (data == null) {
                v.setTextViewText(R.id.widget_summary, ctx.getString(R.string.widget_stale))
                for (r in lines) v.setViewVisibility(r, View.GONE)
                v.setViewVisibility(R.id.widget_empty, View.GONE)
                v.setTextViewText(R.id.widget_focus, ctx.getString(R.string.widget_focus_idle))
                return v
            }
            val (open, done) = WidgetData.counts(ctx, data)
            v.setImageViewResource(
                R.id.widget_panda,
                if (open == 0 && done > 0) R.drawable.widget_panda_done else R.drawable.widget_panda
            )
            v.setTextViewText(
                R.id.widget_summary,
                when {
                    open > 0 -> ctx.getString(R.string.widget_summary_open, open, done)
                    done > 0 -> ctx.getString(R.string.widget_summary_done, done)
                    else -> ctx.getString(R.string.widget_summary_none)
                }
            )
            val tasks = WidgetData.visibleTasks(ctx, data)
            val count = tasks.size
            for (i in rows.indices) {
                val t = tasks.getOrNull(i)
                if (t == null) {
                    v.setViewVisibility(lines[i], View.GONE)
                    continue
                }
                val title = WidgetData.title(ctx, data, t)
                val time = t.optString("time")
                v.setViewVisibility(lines[i], View.VISIBLE)
                v.setTextViewText(rows[i], if (time.isEmpty()) title else "$time  ·  $title")
                val id = t.optInt("id", -1)
                v.setOnClickPendingIntent(rows[i], WidgetData.open(ctx, if (id >= 0) "task:$id" else "today", 100 + i))
                // 5.1: nút tròn đánh dấu xong ngay trên widget, không mở app; có Hoàn tác.
                v.setContentDescription(checks[i], ctx.getString(R.string.widget_mark_done) + ": " + title)
                if (id >= 0) v.setOnClickPendingIntent(checks[i], WidgetData.action(ctx, WidgetActionReceiver.DONE, id, title, 300 + i))
            }
            WidgetData.bindUndo(ctx, v, R.id.widget_undo, 390)
            v.setViewVisibility(R.id.widget_empty, if (count == 0) View.VISIBLE else View.GONE)
            val ends = data.optLong("focus_ends_at", 0L)
            v.setTextViewText(
                R.id.widget_focus,
                when {
                    data.optBoolean("focus_running") && ends > System.currentTimeMillis() ->
                        ctx.getString(R.string.widget_focus_running, WidgetData.hhmm(ends))
                    data.optBoolean("focus_running") -> ctx.getString(R.string.widget_focus_ended)
                    data.optBoolean("focus_paused") -> ctx.getString(R.string.widget_focus_paused)
                    else -> ctx.getString(R.string.widget_focus_idle)
                }
            )
            return v
        }
    }
}

/** Thanh "Đã xong … · Hoàn tác" dùng chung cho các widget có nút tích. */
fun WidgetData.bindUndo(ctx: Context, v: RemoteViews, viewId: Int, requestCode: Int) {
    val u = undo(ctx)
    if (u == null) {
        v.setViewVisibility(viewId, View.GONE)
        return
    }
    v.setViewVisibility(viewId, View.VISIBLE)
    v.setTextViewText(viewId, ctx.getString(R.string.widget_undo, u.second))
    v.setOnClickPendingIntent(viewId, action(ctx, WidgetActionReceiver.UNDO, u.first, u.second, requestCode))
}

/**
 * 5.1: nhận nút trên widget khi app đang tắt.
 *  - DONE: ẩn việc ngay (cảm giác tức thì), rồi chạy Dart ở nền để lưu xong
 *    vào cơ sở dữ liệu, tạo lần lặp kế tiếp, đặt lại nhắc và gửi dữ liệu mới.
 *  - UNDO: mở lại việc vừa tích (trong 2 phút).
 *  - REFRESH: vẽ lại (ẩn nút Hoàn tác khi hết 2 phút).
 */
class WidgetActionReceiver : BroadcastReceiver() {
    companion object {
        const val DONE = "com.appremind.app_remind.WIDGET_DONE"
        const val UNDO = "com.appremind.app_remind.WIDGET_UNDO"
        const val REFRESH = "com.appremind.app_remind.WIDGET_REFRESH"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra("id", -1)
        when (intent.action) {
            DONE -> {
                if (id < 0) return
                WidgetData.markDone(context, id, intent.getStringExtra("title") ?: "")
                WidgetData.refreshAll(context)
                scheduleRefresh(context)
                val pending = goAsync()
                BackgroundRunner.run(context, "backgroundComplete", id.toString()) {
                    WidgetData.refreshAll(context)
                    pending.finish()
                }
            }
            UNDO -> {
                if (id < 0) return
                WidgetData.clearUndo(context)
                WidgetData.refreshAll(context)
                val pending = goAsync()
                BackgroundRunner.run(context, "backgroundReopen", id.toString()) {
                    WidgetData.refreshAll(context)
                    pending.finish()
                }
            }
            REFRESH -> WidgetData.refreshAll(context)
        }
    }

    /** Vẽ lại sau 2 phút để gỡ nút Hoàn tác (không cần đúng giờ tuyệt đối). */
    private fun scheduleRefresh(ctx: Context) {
        try {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val pi = PendingIntent.getBroadcast(
                ctx, 399,
                Intent(ctx, WidgetActionReceiver::class.java).setAction(REFRESH),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            am.set(AlarmManager.ELAPSED_REALTIME, SystemClock.elapsedRealtime() + WidgetData.UNDO_MS + 1000, pi)
        } catch (_: Exception) {
        }
    }
}

/**
 * 5.1: widget "bento" đổi bố cục theo kích thước:
 *  - 2×2: gấu trúc, số việc còn lại thật lớn, việc tiếp theo kèm nút tích;
 *  - 4×2: bên trái vòng số liệu, bên phải 2 việc tới kèm nút tích và nút thêm.
 * Màu theo hình nền (Android 12+) và chế độ tối.
 */
class BentoWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) appWidgetManager.updateAppWidget(id, build(context, appWidgetManager.getAppWidgetOptions(id)))
    }

    override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
        appWidgetManager.updateAppWidget(appWidgetId, build(context, newOptions))
    }

    companion object {
        private val wideRows = intArrayOf(R.id.bento_row1, R.id.bento_row2)
        private val wideChecks = intArrayOf(R.id.bento_check1, R.id.bento_check2)
        private val wideLines = intArrayOf(R.id.bento_line1, R.id.bento_line2)

        fun build(ctx: Context, options: Bundle?): RemoteViews {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                return RemoteViews(mapOf(SizeF(110f, 110f) to small(ctx), SizeF(240f, 110f) to wide(ctx)))
            }
            val minW = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) ?: 0
            return if (minW >= 220) wide(ctx) else small(ctx)
        }

        private fun summary(ctx: Context, open: Int, done: Int): String = when {
            open > 0 -> ctx.getString(R.string.widget_bento_left)
            done > 0 -> ctx.getString(R.string.widget_bento_all_done)
            else -> ctx.getString(R.string.widget_summary_none)
        }

        private fun small(ctx: Context): RemoteViews {
            val v = WidgetTheme.views(ctx, R.layout.widget_bento_small)
            v.setOnClickPendingIntent(R.id.bento_root, WidgetData.open(ctx, "today", 40))
            val data = WidgetData.fresh(ctx)
            if (data == null) {
                v.setTextViewText(R.id.bento_count, "–")
                v.setTextViewText(R.id.bento_label, ctx.getString(R.string.widget_stale))
                v.setViewVisibility(R.id.bento_line1, View.GONE)
                v.setViewVisibility(R.id.bento_undo, View.GONE)
                return v
            }
            val (open, done) = WidgetData.counts(ctx, data)
            v.setImageViewResource(R.id.bento_panda, if (open == 0 && done > 0) R.drawable.widget_panda_done else R.drawable.widget_panda)
            v.setTextViewText(R.id.bento_count, if (open > 0) open.toString() else "✓")
            v.setTextViewText(R.id.bento_label, summary(ctx, open, done))
            val t = WidgetData.visibleTasks(ctx, data).firstOrNull()
            if (t == null) {
                v.setViewVisibility(R.id.bento_line1, View.GONE)
            } else {
                val title = WidgetData.title(ctx, data, t)
                val time = t.optString("time")
                v.setViewVisibility(R.id.bento_line1, View.VISIBLE)
                v.setTextViewText(R.id.bento_row1, if (time.isEmpty()) title else "$time · $title")
                val id = t.optInt("id", -1)
                v.setOnClickPendingIntent(R.id.bento_row1, WidgetData.open(ctx, if (id >= 0) "task:$id" else "today", 41))
                v.setContentDescription(R.id.bento_check1, ctx.getString(R.string.widget_mark_done) + ": " + title)
                if (id >= 0) v.setOnClickPendingIntent(R.id.bento_check1, WidgetData.action(ctx, WidgetActionReceiver.DONE, id, title, 42))
            }
            WidgetData.bindUndo(ctx, v, R.id.bento_undo, 43)
            // 2×2 thấp: khi đang hiện "Hoàn tác" thì nhường chỗ, không chồng hai dòng.
            if (WidgetData.undo(ctx) != null) v.setViewVisibility(R.id.bento_line1, View.GONE)
            return v
        }

        private fun wide(ctx: Context): RemoteViews {
            val v = WidgetTheme.views(ctx, R.layout.widget_bento_wide)
            v.setOnClickPendingIntent(R.id.bento_root, WidgetData.open(ctx, "today", 50))
            v.setOnClickPendingIntent(R.id.bento_add, WidgetData.open(ctx, "quickadd", 51))
            val data = WidgetData.fresh(ctx)
            if (data == null) {
                v.setTextViewText(R.id.bento_count, "–")
                v.setTextViewText(R.id.bento_label, ctx.getString(R.string.widget_stale))
                for (l in wideLines) v.setViewVisibility(l, View.GONE)
                v.setViewVisibility(R.id.bento_undo, View.GONE)
                return v
            }
            val (open, done) = WidgetData.counts(ctx, data)
            v.setImageViewResource(R.id.bento_panda, if (open == 0 && done > 0) R.drawable.widget_panda_done else R.drawable.widget_panda)
            v.setTextViewText(R.id.bento_count, if (open > 0) open.toString() else "✓")
            v.setTextViewText(R.id.bento_label, summary(ctx, open, done))
            v.setTextViewText(R.id.bento_done, ctx.getString(R.string.widget_bento_done, done, open + done))
            val tasks = WidgetData.visibleTasks(ctx, data)
            for (i in wideLines.indices) {
                val t = tasks.getOrNull(i)
                if (t == null) {
                    v.setViewVisibility(wideLines[i], View.GONE)
                    continue
                }
                val title = WidgetData.title(ctx, data, t)
                val time = t.optString("time")
                v.setViewVisibility(wideLines[i], View.VISIBLE)
                v.setTextViewText(wideRows[i], if (time.isEmpty()) title else "$time · $title")
                val id = t.optInt("id", -1)
                v.setOnClickPendingIntent(wideRows[i], WidgetData.open(ctx, if (id >= 0) "task:$id" else "today", 52 + i))
                v.setContentDescription(wideChecks[i], ctx.getString(R.string.widget_mark_done) + ": " + title)
                if (id >= 0) v.setOnClickPendingIntent(wideChecks[i], WidgetData.action(ctx, WidgetActionReceiver.DONE, id, title, 55 + i))
            }
            WidgetData.bindUndo(ctx, v, R.id.bento_undo, 58)
            return v
        }
    }
}

/** Widget "Thói quen": tối đa 3 thói quen hôm nay, chạm để ghi nhận (mở app và ghi). */
class HabitWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) appWidgetManager.updateAppWidget(id, build(context))
    }

    companion object {
        private val rows = intArrayOf(R.id.widget_habit1, R.id.widget_habit2, R.id.widget_habit3)

        fun build(ctx: Context): RemoteViews {
            val v = WidgetTheme.views(ctx, R.layout.widget_habits)
            v.setOnClickPendingIntent(R.id.widget_habits_header, WidgetData.open(ctx, "today", 10))
            val data = WidgetData.fresh(ctx)
            val habits = data?.optJSONArray("habits")
            val count = habits?.length() ?: 0
            v.setTextViewText(
                R.id.widget_habits_summary,
                when {
                    data == null -> ctx.getString(R.string.widget_stale)
                    count == 0 -> ctx.getString(R.string.widget_habits_none)
                    else -> ctx.getString(R.string.widget_habits_hint)
                }
            )
            val private = data?.optBoolean("private") ?: false
            for (i in rows.indices) {
                val h = if (i < count) habits?.optJSONObject(i) else null
                if (h == null) {
                    v.setViewVisibility(rows[i], View.GONE)
                    continue
                }
                val name = if (private || h.optString("name").isEmpty()) ctx.getString(R.string.widget_private_habit, i + 1) else h.optString("name")
                val done = h.optBoolean("done")
                v.setViewVisibility(rows[i], View.VISIBLE)
                v.setTextViewText(rows[i], (if (done) "✓  " else "○  ") + name)
                v.setOnClickPendingIntent(rows[i], WidgetData.open(ctx, "habitlog:" + h.optInt("id"), 200 + i))
            }
            return v
        }
    }
}

/** Widget "Đếm ngược": sự kiện gần nhất và số ngày còn lại. */
class CountdownWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) appWidgetManager.updateAppWidget(id, build(context))
    }

    companion object {
        fun build(ctx: Context): RemoteViews {
            val v = WidgetTheme.views(ctx, R.layout.widget_countdown)
            v.setOnClickPendingIntent(R.id.widget_cd_root, WidgetData.open(ctx, "countdowns", 20))
            val data = WidgetData.fresh(ctx)
            val list = data?.optJSONArray("countdowns")
            val c = if (list != null && list.length() > 0) list.optJSONObject(0) else null
            if (data == null || c == null) {
                v.setTextViewText(R.id.widget_cd_name, ctx.getString(if (data == null) R.string.widget_stale else R.string.widget_countdown_none))
                v.setTextViewText(R.id.widget_cd_date, "")
                v.setTextViewText(R.id.widget_cd_days, "")
                return v
            }
            val private = data.optBoolean("private")
            val name = c.optString("name")
            v.setTextViewText(R.id.widget_cd_name, if (private || name.isEmpty()) ctx.getString(R.string.widget_private_event) else name)
            v.setTextViewText(R.id.widget_cd_date, c.optString("date"))
            val days = c.optInt("days")
            v.setTextViewText(
                R.id.widget_cd_days,
                if (days == 0) ctx.getString(R.string.widget_countdown_today) else ctx.getString(R.string.widget_countdown_days, days)
            )
            return v
        }
    }
}

/** Widget 2×2 "Bạn đồng hành 3D": bé Tròn 3D phản ứng theo tiến độ trong ngày. */
class BuddyWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) appWidgetManager.updateAppWidget(id, build(context))
    }

    companion object {
        fun build(ctx: Context): RemoteViews {
            val v = WidgetTheme.views(ctx, R.layout.widget_buddy)
            v.setOnClickPendingIntent(R.id.buddy_root, WidgetData.open(ctx, "today", 65))
            val data = WidgetData.fresh(ctx)
            if (data == null) {
                v.setImageViewResource(R.id.buddy_art, R.drawable.widget_panda)
                v.setTextViewText(R.id.buddy_status, ctx.getString(R.string.widget_title_today))
                v.setTextViewText(R.id.buddy_line, ctx.getString(R.string.widget_buddy_idle))
                return v
            }
            val (open, done) = WidgetData.counts(ctx, data)
            val allDone = open == 0 && done > 0
            v.setImageViewResource(R.id.buddy_art, if (allDone) R.drawable.widget_panda_done else R.drawable.widget_panda)
            v.setTextViewText(
                R.id.buddy_status,
                when {
                    allDone -> ctx.getString(R.string.widget_bento_all_done)
                    open > 0 -> "$open ${ctx.getString(R.string.widget_bento_left)}"
                    else -> ctx.getString(R.string.widget_title_today)
                }
            )
            v.setTextViewText(
                R.id.buddy_line,
                when {
                    allDone -> ctx.getString(R.string.widget_buddy_done)
                    open > 0 -> ctx.getString(R.string.widget_buddy_cheer)
                    else -> ctx.getString(R.string.widget_buddy_idle)
                }
            )
            return v
        }
    }
}
