package com.appremind.app_remind

import android.app.ActivityManager
import android.app.AlarmManager
import android.app.NotificationManager
import android.Manifest
import android.content.pm.PackageManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.speech.RecognizerIntent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * Màn chính. Ngoài Flutter, lớp này:
 *  - nhận văn bản / đường dẫn từ menu Chia sẻ (ACTION_SEND, text/plain);
 *  - nhận lệnh mở từ widget màn hình chính (intent tường minh, dữ liệu remindert://open/<đích>);
 *  - lưu dữ liệu widget do Flutter gửi sang và vẽ lại widget;
 *  - (5.0) nhận dạng giọng nói bằng dịch vụ của hệ điều hành (ưu tiên trên máy),
 *    kiểm tra / mở trang cài đặt báo thức chính xác và thông báo toàn màn hình,
 *    hiện màn báo thức trên màn hình khoá (chỉ khi mở từ lời nhắc báo thức).
 * Lớp cha là FlutterFragmentActivity để mở khoá bằng vân tay / khuôn mặt.
 * Không gửi dữ liệu nào ra ngoài máy.
 */
class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null
    private var pending: String? = null
    private var speechResult: MethodChannel.Result? = null
    private var folderResult: MethodChannel.Result? = null
    private var calendarResult: MethodChannel.Result? = null
    private var permResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Chỉ đọc intent khi mở mới (không đọc lại khi xoay màn hình).
        if (savedInstanceState == null) pending = targetFrom(intent)
        applyAlarmWindow(intent)
        super.onCreate(savedInstanceState)
        // 5.2: lối tắt khi nhấn giữ biểu tượng app.
        Shortcuts.publish(this)
    }

    /** Chỉ hiện trên màn hình khoá khi được mở bởi lời nhắc kiểu báo thức. */
    private fun applyAlarmWindow(i: Intent?) {
        val payload = i?.getStringExtra("payload") ?: ""
        val alarm = payload.startsWith("alarm:")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(alarm)
            setTurnScreenOn(alarm)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "initialTarget" -> {
                    result.success(pending)
                    pending = null
                }
                "updateWidgets" -> {
                    val args = call.arguments
                    if (args is Map<*, *>) {
                        try {
                            WidgetData.save(this, JSONObject(args).toString())
                            WidgetData.refreshAll(this)
                        } catch (e: Exception) {
                            // Widget không cập nhật được thì app vẫn chạy bình thường.
                        }
                    }
                    result.success(null)
                }
                "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                "pickBackupFolder" -> {
                    folderResult = result
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), FOLDER_REQUEST)
                    } catch (e: Exception) {
                        folderResult = null
                        result.error("unavailable", e.message, null)
                    }
                }
                "backupFolderLabel" -> {
                    val u = call.argument<String>("uri")
                    result.success(if (u == null) null else BackupFolder.label(this, Uri.parse(u)))
                }
                "writeBackupToFolder" -> {
                    val u = call.argument<String>("uri")
                    val bytes = call.argument<ByteArray>("bytes")
                    val name = call.argument<String>("name")
                    if (u == null || bytes == null || name == null) {
                        result.error("args", "Thiếu dữ liệu", null)
                    } else {
                        Thread {
                            try {
                                val label = BackupFolder.write(this, Uri.parse(u), name, bytes, call.argument<Int>("keep") ?: 4)
                                runOnUiThread { result.success(label) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("write", e.message, null) }
                            }
                        }.start()
                    }
                }
                "shareImage" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null) {
                        result.success(false)
                    } else {
                        try {
                            result.success(ShareProvider.shareImage(this, bytes, call.argument<String>("name") ?: "share.png", call.argument<String>("text")))
                        } catch (e: Exception) {
                            result.error("share", e.message, null)
                        }
                    }
                }
                // 5.4: mở / chia sẻ tệp đính kèm, PDF, .ics.
                "viewFile", "shareFile" -> {
                    val path = call.argument<String>("path")
                    val name = call.argument<String>("name") ?: (path?.substringAfterLast('/') ?: "file")
                    val mime = call.argument<String>("mime") ?: ShareProvider.mimeOf(name)
                    if (path == null) {
                        result.success(false)
                    } else {
                        try {
                            result.success(
                                if (call.method == "viewFile") ShareProvider.viewFile(this, path, mime, name)
                                else ShareProvider.shareFile(this, path, mime, name, call.argument<String>("text")),
                            )
                        } catch (e: Exception) {
                            result.error("file", e.message, null)
                        }
                    }
                }
                // 5.4: quyền micro (ghi âm) và Bluetooth (nhắc khi nối xe / tai nghe).
                "contextWatch" -> {
                    val charge = call.argument<Boolean>("charge") ?: false
                    val bt = call.argument<List<String>>("bluetooth") ?: emptyList()
                    ContextWatch.save(this, charge, bt)
                    result.success(true)
                }
                "bluetoothDevices" -> result.success(ContextWatch.bondedDevices(this))
                "hasPermission" -> result.success(permissionsFor(call.argument<String>("name")).all { granted(it) })
                "requestPermission" -> {
                    val perms = permissionsFor(call.argument<String>("name"))
                    if (perms.all { granted(it) }) {
                        result.success(true)
                    } else if (permResult != null) {
                        result.success(false)
                    } else {
                        permResult = result
                        requestPermissions(perms.toTypedArray(), PERM_REQUEST)
                    }
                }
                "audioStart" -> {
                    val path = call.argument<String>("path")
                    result.success(path != null && granted(Manifest.permission.RECORD_AUDIO) && AudioMemo.start(this, path))
                }
                "audioElapsed" -> result.success(AudioMemo.elapsed())
                "audioStop" -> result.success(AudioMemo.stop())
                "audioCancel" -> {
                    AudioMemo.cancel()
                    result.success(true)
                }
                "playStart" -> result.success(call.argument<String>("path")?.let { AudioMemo.play(it) } ?: false)
                "playStop" -> {
                    AudioMemo.stopPlay()
                    result.success(true)
                }
                "playState" -> result.success(AudioMemo.playState())
                "focusSound" -> {
                    FocusSoundEngine.setSound(call.argument<String>("kind"))
                    result.success(true)
                }
                "focusLiveShow" -> {
                    val endAt = call.argument<Number>("endAt")?.toLong()
                    val title = call.argument<String>("title") ?: ""
                    val isBreak = call.argument<Boolean>("isBreak") ?: false
                    if (endAt != null) FocusLiveTimer.show(this, endAt, title, isBreak)
                    result.success(true)
                }
                "focusLiveClear" -> {
                    FocusLiveTimer.clear(this)
                    result.success(true)
                }
                "keepScreenOn" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    runOnUiThread {
                        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(true)
                }
                "recognizeImageText" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.success(null)
                    } else {
                        ImageOcr.recognize(this, path) { text, err ->
                            runOnUiThread {
                                if (err != null) result.error("ocr", err, null)
                                else result.success(text)
                            }
                        }
                    }
                }
                "recognizeSpeech" -> startSpeech(call.argument<String>("prompt") ?: "", result)
                "canScheduleExact" -> {
                    val am = getSystemService(ALARM_SERVICE) as AlarmManager
                    result.success(Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms())
                }
                "openExactAlarmSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        openSettings(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                    }
                    result.success(null)
                }
                "canFullScreen" -> {
                    val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
                    result.success(Build.VERSION.SDK_INT < 34 || nm.canUseFullScreenIntent())
                }
                "openFullScreenSettings" -> {
                    if (Build.VERSION.SDK_INT >= 34) {
                        openSettings(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName")))
                    }
                    result.success(null)
                }
                "openNotificationChannel" -> {
                    val id = call.argument<String>("id") ?: ""
                    val i = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                        Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            .putExtra(Settings.EXTRA_CHANNEL_ID, id)
                    else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                    openSettings(i)
                    result.success(null)
                }
                // 5.1: màn "Kiểm tra lời nhắc".
                "diagnostics" -> result.success(diagnostics())
                // 5.1: "Màu theo hình nền" (Material You, Android 12+).
                "systemColors" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        result.success(mapOf(
                            "light" to getColor(android.R.color.system_accent1_600),
                            "dark" to getColor(android.R.color.system_accent1_200),
                        ))
                    } else {
                        result.success(null)
                    }
                }
                "openAppNotificationSettings" -> {
                    val i = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                    openSettings(i)
                    result.success(null)
                }
                "openBatterySettings" -> {
                    openSettings(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                    result.success(null)
                }
                "openAppDetails" -> {
                    openSettings(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                    result.success(null)
                }
                "openAutostart" -> result.success(openAutostart())
                // 5.2: lịch trên máy (chỉ đọc).
                "calendarPermission" -> result.success(hasCalendarPermission())
                "requestCalendarPermission" -> {
                    if (hasCalendarPermission()) {
                        result.success(true)
                    } else if (calendarResult != null) {
                        result.success(false)
                    } else {
                        calendarResult = result
                        requestPermissions(arrayOf(Manifest.permission.READ_CALENDAR), CALENDAR_REQUEST)
                    }
                }
                // 5.4: ghi việc vào lịch trên máy (tự đồng bộ lên Google Calendar).
                "calendarWritePermission" -> result.success(hasCalendarWritePermission())
                "requestCalendarWrite" -> {
                    if (hasCalendarWritePermission()) {
                        result.success(true)
                    } else if (calendarResult != null) {
                        result.success(false)
                    } else {
                        calendarResult = result
                        requestPermissions(
                            arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR),
                            CALENDAR_REQUEST,
                        )
                    }
                }
                "calendarList" -> {
                    if (!hasCalendarWritePermission()) {
                        result.success(null)
                    } else {
                        Thread {
                            try {
                                val rows = DeviceCalendarWriter.calendars(this)
                                runOnUiThread { result.success(rows) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("calendar", e.message, null) }
                            }
                        }.start()
                    }
                }
                "calendarApply" -> {
                    val calId = call.argument<Number>("calendarId")?.toLong()
                    @Suppress("UNCHECKED_CAST")
                    val ups = call.argument<List<Map<String, Any?>>>("upserts") ?: emptyList()
                    val dels = (call.argument<List<Number>>("deletes") ?: emptyList()).map { it.toLong() }
                    if (calId == null || !hasCalendarWritePermission()) {
                        result.success(null)
                    } else {
                        Thread {
                            try {
                                val ids = DeviceCalendarWriter.apply(this, calId, ups, dels)
                                runOnUiThread { result.success(ids) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("calendar", e.message, null) }
                            }
                        }.start()
                    }
                }
                "calendarEvents" -> {
                    val from = call.argument<Number>("from")?.toLong()
                    val to = call.argument<Number>("to")?.toLong()
                    if (from == null || to == null) {
                        result.error("args", "Thiếu khoảng thời gian", null)
                    } else if (!hasCalendarPermission()) {
                        result.success(null)
                    } else {
                        Thread {
                            try {
                                val rows = DeviceCalendarReader.read(this, from, to)
                                runOnUiThread { result.success(rows) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("calendar", e.message, null) }
                            }
                        }.start()
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Trạng thái các quyền / cài đặt ảnh hưởng tới việc nhắc đúng giờ. */
    private fun diagnostics(): Map<String, Any?> {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        val am = getSystemService(ALARM_SERVICE) as AlarmManager
        val pm = getSystemService(POWER_SERVICE) as PowerManager
        val channels = HashMap<String, Int>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            for (c in nm.notificationChannels) channels[c.id] = c.importance
        }
        var restricted = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val act = getSystemService(ACTIVITY_SERVICE) as ActivityManager
            restricted = act.isBackgroundRestricted
        }
        return mapOf(
            "sdk" to Build.VERSION.SDK_INT,
            "manufacturer" to Build.MANUFACTURER.orEmpty(),
            "brand" to Build.BRAND.orEmpty(),
            "model" to Build.MODEL.orEmpty(),
            "notifications" to nm.areNotificationsEnabled(),
            "channels" to channels,
            "exact" to (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()),
            "fullScreen" to (Build.VERSION.SDK_INT < 34 || nm.canUseFullScreenIntent()),
            "ignoringBattery" to pm.isIgnoringBatteryOptimizations(packageName),
            "backgroundRestricted" to restricted,
        )
    }

    /**
     * Mở trang "Tự khởi chạy" / quản lý pin riêng của từng hãng. Trả về true
     * nếu mở được trang của hãng; nếu không, mở trang thông tin app.
     */
    private fun openAutostart(): Boolean {
        val m = (Build.MANUFACTURER.orEmpty() + " " + Build.BRAND.orEmpty()).lowercase()
        val candidates = when {
            "xiaomi" in m || "redmi" in m || "poco" in m -> listOf(
                ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"),
                ComponentName("com.miui.powerkeeper", "com.miui.powerkeeper.ui.HiddenAppsConfigActivity"),
            )
            "oppo" in m || "realme" in m || "oneplus" in m -> listOf(
                ComponentName("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity"),
                ComponentName("com.coloros.safecenter", "com.coloros.safecenter.startupapp.StartupAppListActivity"),
                ComponentName("com.oppo.safe", "com.oppo.safe.permission.startup.StartupAppListActivity"),
                ComponentName("com.coloros.oppoguardelf", "com.coloros.powermanager.fuelgaue.PowerUsageModelActivity"),
            )
            "vivo" in m || "iqoo" in m -> listOf(
                ComponentName("com.vivo.permissionmanager", "com.vivo.permissionmanager.activity.BgStartUpManagerActivity"),
                ComponentName("com.iqoo.secure", "com.iqoo.secure.ui.phoneoptimize.BgStartUpManager"),
                ComponentName("com.iqoo.secure", "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity"),
            )
            "samsung" in m -> listOf(
                ComponentName("com.samsung.android.lool", "com.samsung.android.sm.battery.ui.BatteryActivity"),
                ComponentName("com.samsung.android.sm", "com.samsung.android.sm.battery.ui.BatteryActivity"),
            )
            else -> emptyList()
        }
        for (c in candidates) {
            try {
                startActivity(Intent().setComponent(c).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Exception) {
                // Trang này không có trên máy: thử trang tiếp theo.
            }
        }
        openSettings(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
        return false
    }

    private fun openSettings(i: Intent) {
        try {
            startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: ActivityNotFoundException) {
            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    /**
     * Nhận dạng giọng nói tiếng Việt bằng dịch vụ của hệ điều hành. Dịch vụ đó
     * tự xin quyền micro; ReminderT không ghi âm. Ưu tiên nhận dạng trên máy.
     */
    private fun startSpeech(prompt: String, result: MethodChannel.Result) {
        if (speechResult != null) {
            result.error("busy", "Đang nghe", null)
            return
        }
        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "vi-VN")
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, "vi-VN")
            .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            .putExtra(RecognizerIntent.EXTRA_PROMPT, prompt)
        if (i.resolveActivity(packageManager) == null) {
            result.error("unavailable", "Điện thoại chưa có dịch vụ nhận dạng giọng nói", null)
            return
        }
        speechResult = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(i, SPEECH_REQUEST)
        } catch (e: Exception) {
            speechResult = null
            result.error("unavailable", e.message, null)
        }
    }

    private fun hasCalendarPermission(): Boolean =
        checkSelfPermission(Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED

    private fun hasCalendarWritePermission(): Boolean =
        hasCalendarPermission() && checkSelfPermission(Manifest.permission.WRITE_CALENDAR) == PackageManager.PERMISSION_GRANTED

    override fun onDestroy() {
        // Thoát app khi đang ghi / phát: dừng để không giữ micro, loa.
        if (isFinishing) {
            AudioMemo.cancel()
            AudioMemo.stopPlay()
        }
        super.onDestroy()
    }

    private fun granted(p: String): Boolean = checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    /** Quyền theo tên ngắn Flutter gửi sang. Quyền không cần trên bản Android này bị bỏ qua. */
    private fun permissionsFor(name: String?): List<String> = when (name) {
        "mic" -> listOf(Manifest.permission.RECORD_AUDIO)
        "bluetooth" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) listOf(Manifest.permission.BLUETOOTH_CONNECT) else emptyList()
        else -> emptyList()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERM_REQUEST) {
            val r = permResult ?: return
            permResult = null
            r.success(grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED })
            return
        }
        if (requestCode != CALENDAR_REQUEST) return
        val r = calendarResult ?: return
        calendarResult = null
        r.success(grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED })
    }

    @Deprecated("Dùng cho nhận dạng giọng nói")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == FOLDER_REQUEST) {
            val r = folderResult ?: return
            folderResult = null
            val uri = data?.data
            if (resultCode != RESULT_OK || uri == null) {
                r.success(null)
                return
            }
            try {
                contentResolver.takePersistableUriPermission(
                    uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                )
            } catch (_: Exception) {
            }
            r.success(uri.toString())
            return
        }
        if (requestCode != SPEECH_REQUEST) return
        val r = speechResult ?: return
        speechResult = null
        val text = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        if (resultCode == RESULT_OK && !text.isNullOrBlank()) r.success(text) else r.success(null)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        applyAlarmWindow(intent)
        val target = targetFrom(intent) ?: return
        val ch = channel
        if (ch != null) ch.invokeMethod("open", target) else pending = target
    }

    companion object {
        const val CHANNEL = "remindert/platform"
        private const val SPEECH_REQUEST = 4201
        private const val FOLDER_REQUEST = 4202
        private const val CALENDAR_REQUEST = 4203
        private const val PERM_REQUEST = 4204
        private const val MAX_SHARE = 20000

        fun targetFrom(intent: Intent?): String? {
            if (intent == null) return null
            if (intent.action == Intent.ACTION_SEND && intent.type?.startsWith("text/") == true) {
                val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)?.trim().orEmpty()
                val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.trim().orEmpty()
                val parts = mutableListOf<String>()
                if (subject.isNotEmpty() && !text.startsWith(subject)) parts.add(subject)
                if (text.isNotEmpty()) parts.add(text)
                val body = parts.joinToString("\n")
                return if (body.isEmpty()) null else "share:" + body.take(MAX_SHARE)
            }
            val data = intent.data
            if (intent.action == Intent.ACTION_VIEW && data != null && data.scheme == "remindert" && data.host == "open") {
                return data.lastPathSegment
            }
            // Link mời vào danh sách chia sẻ: remindert://join/<mã>
            if (intent.action == Intent.ACTION_VIEW && data != null && data.scheme == "remindert" && data.host == "join") {
                val token = data.lastPathSegment ?: return null
                return "join:" + token.take(100)
            }
            return null
        }
    }
}
