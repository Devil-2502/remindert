package com.appremind.app_remind

import android.Manifest
import android.annotation.SuppressLint
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.BatteryManager
import android.os.Build

/**
 * 5.4: nhắc theo ngữ cảnh.
 *  - Cắm sạc: một JobScheduler job chỉ chạy khi máy đang sạc. 5.4.1: chỉ nhắc
 *    khi vừa CẮM sạc. Nếu máy đang sạc sẵn (lúc bật nhắc, hoặc sau khi vừa nhắc),
 *    một job nhỏ khác cứ 15 phút xem máy đã rút sạc chưa; rút rồi mới đặt lại job
 *    chờ sạc. (Dart cũng không nhắc lại một việc trong 3 giờ.)
 *  - Nối Bluetooth: nhận ACTION_ACL_CONNECTED (hệ thống vẫn gửi cho receiver
 *    khai báo trong manifest), chỉ xử lý thiết bị có trong danh sách theo dõi.
 * Danh sách theo dõi do Flutter gửi sang (MainActivity "contextWatch").
 * Không dùng vị trí, không gửi gì ra ngoài máy.
 */
object ContextWatch {
    private const val PREFS = "context_watch"
    private const val JOB_ID = 7401
    private const val UNPLUG_JOB_ID = 7402
    private const val UNPLUG_CHECK_MS = 15 * 60 * 1000L

    fun save(ctx: Context, charge: Boolean, bluetooth: List<String>) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putBoolean("charge", charge)
            .putStringSet("bt", bluetooth.map { it.uppercase() }.toSet())
            .apply()
        if (!charge) {
            cancelCharge(ctx)
            return
        }
        val js = ctx.getSystemService(JobScheduler::class.java) ?: return
        if (js.getPendingJob(JOB_ID) != null || js.getPendingJob(UNPLUG_JOB_ID) != null) return // Đang theo dõi.
        // Đang sạc sẵn thì chưa phải "vừa cắm": chờ rút ra rồi mới theo dõi lần cắm sau.
        if (isPlugged(ctx)) scheduleUnplugWatch(ctx) else scheduleCharge(ctx, 0)
    }

    /** Máy đang cắm nguồn (sạc dây, sạc không dây, USB). */
    fun isPlugged(ctx: Context): Boolean {
        val i = ctx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED)) ?: return false
        return i.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0
    }

    fun scheduleUnplugWatch(ctx: Context) {
        val js = ctx.getSystemService(JobScheduler::class.java) ?: return
        js.cancel(JOB_ID)
        val b = JobInfo.Builder(UNPLUG_JOB_ID, ComponentName(ctx, UnplugWatchJobService::class.java))
            .setMinimumLatency(UNPLUG_CHECK_MS)
            .setPersisted(true)
        try {
            js.schedule(b.build())
        } catch (_: Exception) {
        }
    }

    /** Job xem máy đã rút sạc chưa: rút rồi thì chờ lần cắm sau, chưa thì xem lại sau 15 phút. */
    fun onUnplugCheck(ctx: Context) {
        if (!watchesCharge(ctx)) return
        if (isPlugged(ctx)) scheduleUnplugWatch(ctx) else scheduleCharge(ctx, 0)
    }

    fun watchesCharge(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean("charge", false)

    fun watchesDevice(ctx: Context, address: String): Boolean =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getStringSet("bt", emptySet())?.contains(address.uppercase()) == true

    /** Đặt job chờ sạc. [delayMs] > 0: không chạy trước khoảng này. */
    fun scheduleCharge(ctx: Context, delayMs: Long) {
        val js = ctx.getSystemService(JobScheduler::class.java) ?: return
        if (delayMs == 0L && js.getPendingJob(JOB_ID) != null) return // Đã có job đang chờ.
        val b = JobInfo.Builder(JOB_ID, ComponentName(ctx, ChargeJobService::class.java))
            .setRequiresCharging(true)
            .setPersisted(true)
        if (delayMs > 0) b.setMinimumLatency(delayMs)
        try {
            js.schedule(b.build())
        } catch (_: Exception) {
        }
    }

    fun cancelCharge(ctx: Context) {
        ctx.getSystemService(JobScheduler::class.java)?.let {
            it.cancel(JOB_ID)
            it.cancel(UNPLUG_JOB_ID)
        }
    }

    /** Vừa nhắc xong: máy vẫn đang sạc, nên chờ rút ra rồi mới theo dõi lần cắm sau. */
    fun afterChargeRun(ctx: Context) {
        if (watchesCharge(ctx)) scheduleUnplugWatch(ctx)
    }

    /** Thiết bị Bluetooth đã ghép đôi, hoặc null nếu chưa có quyền / không có Bluetooth. */
    @SuppressLint("MissingPermission")
    fun bondedDevices(ctx: Context): List<Map<String, String>>? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            ctx.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED
        ) return null
        val adapter = ctx.getSystemService(BluetoothManager::class.java)?.adapter ?: return null
        return try {
            adapter.bondedDevices.orEmpty()
                .map { mapOf("address" to it.address.uppercase(), "name" to (it.name ?: it.address)) }
                .sortedBy { it["name"]?.lowercase() }
        } catch (_: SecurityException) {
            null
        }
    }
}

/** Chạy khi máy đang sạc (job đã đặt bởi [ContextWatch]). */
class ChargeJobService : JobService() {
    override fun onStartJob(params: JobParameters?): Boolean {
        val ctx = applicationContext
        if (!ContextWatch.watchesCharge(ctx)) return false
        BackgroundRunner.run(ctx, "backgroundContext", "charge") {
            ContextWatch.afterChargeRun(ctx)
            jobFinished(params, false)
        }
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = false
}

/** Xem máy đã rút sạc chưa (xem [ContextWatch.onUnplugCheck]). */
class UnplugWatchJobService : JobService() {
    override fun onStartJob(params: JobParameters?): Boolean {
        ContextWatch.onUnplugCheck(applicationContext)
        return false
    }

    override fun onStopJob(params: JobParameters?): Boolean = false
}

/** Điện thoại vừa nối với một thiết bị Bluetooth. */
class BluetoothContextReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != BluetoothDevice.ACTION_ACL_CONNECTED) return
        val device: BluetoothDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
        }
        val address = try {
            device?.address
        } catch (_: SecurityException) {
            null
        } ?: return
        if (!ContextWatch.watchesDevice(context, address)) return
        val pending = goAsync()
        BackgroundRunner.run(context, "backgroundContext", "bt:${address.uppercase()}") { pending.finish() }
    }
}
