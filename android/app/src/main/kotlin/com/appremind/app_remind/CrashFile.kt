package com.appremind.app_remind

import android.content.Context
import android.os.Build
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * 5.5: ghi lại lỗi làm app Android bị đóng, để lần mở sau app hỏi người dùng
 * có muốn gửi báo lỗi không (xem lib/data/crash_log.dart). Không gửi gì đi.
 * Tệp: databases/crash/android.jsonl, mỗi dòng một JSON.
 */
object CrashFile {
    private const val MAX_BYTES = 200 * 1024

    fun install(ctx: Context) {
        val app = ctx.applicationContext
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            try {
                write(app, error, thread.name)
            } catch (_: Throwable) {
            }
            previous?.uncaughtException(thread, error)
        }
    }

    fun write(ctx: Context, error: Throwable, threadName: String) {
        val dir = File(ctx.getDatabasePath("x").parentFile, "crash").apply { mkdirs() }
        val f = File(dir, "android.jsonl")
        if (f.length() > MAX_BYTES) f.writeText(f.readLines().takeLast(20).joinToString("\n", postfix = "\n"))
        val version = try {
            val info = ctx.packageManager.getPackageInfo(ctx.packageName, 0)
            val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong()
            "${info.versionName}+$code"
        } catch (_: Exception) {
            ""
        }
        val stack = error.stackTraceToString().lines().take(40).joinToString("\n")
        val at = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US).format(Date())
        val line = JSONObject()
            .put("at", at)
            .put("src", "android")
            .put("msg", "${error.javaClass.name}: ${error.message ?: ""} (luồng $threadName)")
            .put("stack", stack)
            .put("ver", version)
        f.appendText(line.toString() + "\n")
    }
}
