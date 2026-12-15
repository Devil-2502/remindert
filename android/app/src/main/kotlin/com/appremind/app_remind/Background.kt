package com.appremind.app_remind

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.FileObserver
import java.io.File
import java.util.Calendar
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * 5.1: chạy một đoạn mã Dart khi app đang tắt (không mở giao diện).
 *
 * Dùng cho:
 *  - đặt lại toàn bộ lời nhắc sau khi khởi động lại máy, đổi giờ / múi giờ,
 *    cập nhật app hoặc vừa được cấp quyền báo thức chính xác;
 *  - tích Xong ngay trên widget mà không mở app.
 *
 * Mỗi lần chạy tạo một FlutterEngine riêng, gọi hàm Dart [entry] (có
 * @pragma('vm:entry-point') trong lib/background.dart), chờ Dart báo "done"
 * rồi huỷ engine. Tối đa [TIMEOUT_MS] để không bị hệ thống đánh dấu treo.
 */
object BackgroundRunner {
    private const val TAG = "ReminderT"
    const val CHANNEL = "remindert/background"
    private const val TIMEOUT_MS = 25_000L
    /** Thư viện Dart chứa các hàm nền (phải khớp đường dẫn lib/background.dart). */
    private const val LIBRARY = "package:app_remind/background.dart"

    /** Chỉ chạy một engine nền mỗi lúc; yêu cầu tới sau được xếp hàng. */
    private val queue = ArrayDeque<Triple<String, String?, () -> Unit>>()
    private var running = false
    private val main = Handler(Looper.getMainLooper())

    fun run(ctx: Context, entry: String, arg: String?, done: () -> Unit) {
        main.post {
            queue.addLast(Triple(entry, arg, done))
            if (!running) next(ctx.applicationContext)
        }
    }

    private fun next(ctx: Context) {
        val job = queue.removeFirstOrNull()
        if (job == null) {
            running = false
            return
        }
        running = true
        val (entry, arg, done) = job
        var finished = false
        var engine: FlutterEngine? = null
        fun finish() {
            if (finished) return
            finished = true
            try {
                engine?.destroy()
            } catch (e: Exception) {
                Log.w(TAG, "Không huỷ được engine nền", e)
            }
            try {
                done()
            } catch (_: Exception) {
            }
            next(ctx)
        }
        main.postDelayed({ finish() }, TIMEOUT_MS)
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(ctx)
            loader.ensureInitializationCompleteAsync(ctx, null, main) {
                if (finished) return@ensureInitializationCompleteAsync
                try {
                    val e = FlutterEngine(ctx)
                    engine = e
                    MethodChannel(e.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
                        when (call.method) {
                            "arg" -> result.success(arg)
                            "updateWidgets" -> {
                                val args = call.arguments
                                if (args is Map<*, *>) {
                                    try {
                                        WidgetData.save(ctx, JSONObject(args).toString())
                                        WidgetData.refreshAll(ctx)
                                    } catch (_: Exception) {
                                    }
                                }
                                result.success(null)
                            }
                            "done" -> {
                                result.success(null)
                                main.post { finish() }
                            }
                            else -> result.notImplemented()
                        }
                    }
                    e.dartExecutor.executeDartEntrypoint(
                        DartExecutor.DartEntrypoint(loader.findAppBundlePath(), LIBRARY, entry)
                    )
                } catch (ex: Exception) {
                    Log.w(TAG, "Không chạy được tác vụ nền $entry", ex)
                    finish()
                }
            }
        } catch (ex: Exception) {
            Log.w(TAG, "Không khởi tạo được Flutter ở nền", ex)
            finish()
        }
    }
}

/**
 * Đặt lại mọi lời nhắc khi: khởi động lại máy, cập nhật app, đổi giờ,
 * đổi múi giờ, hoặc quyền báo thức chính xác vừa thay đổi.
 * Ghi lại lý do và thời điểm để màn "Kiểm tra lời nhắc" hiện ra.
 */
class RescheduleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val reason = when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, "android.intent.action.QUICKBOOT_POWERON" -> "boot"
            Intent.ACTION_MY_PACKAGE_REPLACED -> "update"
            Intent.ACTION_TIME_CHANGED -> "time"
            Intent.ACTION_TIMEZONE_CHANGED -> "timezone"
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED" -> "exact"
            DailyRefill.ACTION -> "daily"
            else -> return
        }
        DailyRefill.ensure(context)
        val pending = goAsync()
        BackgroundRunner.run(context, "backgroundReschedule", reason) { pending.finish() }
    }
}

/**
 * 5.2: app chỉ đặt sẵn lời nhắc cho 14 ngày tới (Android giới hạn khoảng 500
 * lời nhắc hẹn giờ mỗi app). Mỗi ngày một lần (khoảng 3:30 sáng, không đánh
 * thức máy) chạy lại phần đặt nhắc ở nền để nạp thêm những ngày tiếp theo,
 * kể cả khi bạn không mở app nhiều ngày.
 */
object DailyRefill {
    const val ACTION = "com.appremind.app_remind.DAILY_REFILL"
    private const val REQUEST = 398

    fun ensure(ctx: Context) {
        try {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val pi = PendingIntent.getBroadcast(
                ctx, REQUEST,
                Intent(ctx, RescheduleReceiver::class.java).setAction(ACTION),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val first = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 3)
                set(Calendar.MINUTE, 30)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
            }
            am.setInexactRepeating(AlarmManager.RTC, first.timeInMillis, AlarmManager.INTERVAL_DAY, pi)
        } catch (e: Exception) {
            Log.w("ReminderT", "Không đặt được lần nạp lời nhắc hằng ngày", e)
        }
    }
}

/**
 * 5.2: khi bạn bấm Xong / Hoãn trên thông báo lúc app đang tắt, Dart chạy
 * trong một tiến trình nền của thư viện thông báo và không gọi được kênh
 * riêng của app. Dart ghi dữ liệu widget mới vào tệp [FILE] (cạnh cơ sở dữ
 * liệu); lớp này theo dõi thư mục đó, thấy tệp mới thì lưu cho widget và vẽ
 * lại ngay, rồi xoá tệp.
 */
object WidgetFileWatcher {
    const val FILE = "widget_push.json"
    private var observer: FileObserver? = null

    fun start(ctx: Context) {
        if (observer != null) return
        val app = ctx.applicationContext
        val dir = app.getDatabasePath("x").parentFile ?: return
        dir.mkdirs()
        // Tệp còn sót từ lần trước (tiến trình bị dừng trước khi kịp đọc).
        consume(app, File(dir, FILE))
        @Suppress("DEPRECATION")
        val o = object : FileObserver(dir.path, FileObserver.CLOSE_WRITE or FileObserver.MOVED_TO) {
            override fun onEvent(event: Int, path: String?) {
                if (path == FILE) consume(app, File(dir, FILE))
            }
        }
        o.startWatching()
        observer = o
    }

    private fun consume(ctx: Context, f: File) {
        try {
            if (!f.exists()) return
            val json = f.readText()
            f.delete()
            if (json.isNotBlank()) {
                WidgetData.save(ctx, json)
                WidgetData.refreshAll(ctx)
            }
        } catch (e: Exception) {
            Log.w("ReminderT", "Không đọc được dữ liệu widget từ nền", e)
        }
    }
}
