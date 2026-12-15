package com.appremind.app_remind

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Build
import java.util.Random
import kotlin.concurrent.thread
import kotlin.math.PI
import kotlin.math.sin

/**
 * Âm thanh nền tập trung 100% offline (tổng hợp trực tiếp bằng AudioTrack,
 * không tốn dung lượng tệp âm thanh):
 *  - "rain": tiếng mưa rơi nhẹ trên cửa sổ
 *  - "bamboo": tiếng gió rừng trúc dịu nhẹ
 *  - "brown": sóng nâu (Brown noise) êm sâu cho tập trung cao độ
 *  - "cafe": tiếng nền quán ấm áp
 *  - "off" / rỗng: tắt
 */
object FocusSoundEngine {
    @Volatile
    private var activeKind: String = ""
    @Volatile
    private var running: Boolean = false
    private var worker: Thread? = null

    fun setSound(kind: String?) {
        val k = (kind ?: "").trim().lowercase()
        if (k.isEmpty() || k == "off") {
            stop()
            return
        }
        if (running && activeKind == k) return
        stop()
        activeKind = k
        running = true
        worker = thread(start = true, isDaemon = true, name = "FocusSoundEngine") {
            runLoop(k)
        }
    }

    fun stop() {
        running = false
        activeKind = ""
        worker?.interrupt()
        worker = null
    }

    private fun runLoop(kind: String) {
        val sampleRate = 22050
        val minBuf = AudioTrack.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(4096)
        val track = try {
            AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(sampleRate)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build()
                )
                .setBufferSizeInBytes(minBuf * 2)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
        } catch (_: Exception) {
            running = false
            return
        }

        val chunk = ShortArray(2048)
        val rng = Random()
        var brown = 0.0
        var lp1 = 0.0
        var lp2 = 0.0
        var b0 = 0.0
        var b1 = 0.0
        var b2 = 0.0
        var sampleIdx = 0L
        var dropEnv = 0.0
        var dropFreq = 900.0
        var dropPhase = 0.0

        try {
            track.play()
            while (running && !Thread.currentThread().isInterrupted) {
                for (i in chunk.indices) {
                    val white = rng.nextDouble() * 2.0 - 1.0
                    val tSec = sampleIdx.toDouble() / sampleRate
                    // Fade-in mượt trong 0.8 giây đầu để không giật tai.
                    val fadeIn = (tSec / 0.8).coerceIn(0.0, 1.0)
                    val s: Double = when (kind) {
                        "brown" -> {
                            brown = (brown + 0.025 * white) / 1.025
                            lp1 += 0.08 * (brown - lp1)
                            lp1 * 2.4
                        }
                        "bamboo" -> {
                            // Gió thở chậm lướt qua tán trúc.
                            b0 = 0.997 * b0 + white * 0.029
                            b1 = 0.985 * b1 + white * 0.032
                            b2 = 0.950 * b2 + white * 0.048
                            val pink = (b0 + b1 + b2 + white * 0.02) * 0.55
                            val gust = 0.52 + 0.48 * sin(2.0 * PI * 0.14 * tSec) * (0.7 + 0.3 * sin(2.0 * PI * 0.05 * tSec))
                            lp1 += (0.04 + 0.09 * gust) * (pink - lp1)
                            lp1 * (0.75 + 0.65 * gust)
                        }
                        "cafe" -> {
                            // Nền quán ấm: trầm dịu + dao động nhẹ rất tự nhiên.
                            brown = (brown + 0.03 * white) / 1.03
                            b0 = 0.995 * b0 + white * 0.035
                            val swell = 0.78 + 0.22 * sin(2.0 * PI * 0.21 * tSec)
                            lp1 += 0.14 * ((brown * 1.2 + b0 * 0.6) - lp1)
                            lp1 * swell * 1.15
                        }
                        else -> {
                            // "rain": mưa rơi đều + hạt nước khẽ tí tách.
                            b0 = 0.996 * b0 + white * 0.032
                            b1 = 0.978 * b1 + white * 0.045
                            val baseRain = (b0 + b1 + white * 0.06) * 0.52
                            lp1 += 0.22 * (baseRain - lp1)
                            if (dropEnv < 0.002 && rng.nextInt(3200) == 0) {
                                dropEnv = 0.16 + rng.nextDouble() * 0.18
                                dropFreq = 680.0 + rng.nextDouble() * 520.0
                                dropPhase = 0.0
                            }
                            var drop = 0.0
                            if (dropEnv > 0.001) {
                                dropPhase += 2.0 * PI * dropFreq / sampleRate
                                drop = sin(dropPhase) * dropEnv
                                dropEnv *= 0.994
                            }
                            lp2 += 0.35 * ((lp1 + drop * 0.45) - lp2)
                            lp2 * 1.05
                        }
                    }
                    val scaled = (s * fadeIn * 0.24 * Short.MAX_VALUE).toInt()
                        .coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
                    chunk[i] = scaled.toShort()
                    sampleIdx++
                }
                track.write(chunk, 0, chunk.size)
            }
        } catch (_: Exception) {
            // Dừng êm khi người dùng tắt hoặc thoát app.
        } finally {
            try {
                track.pause()
                track.flush()
                track.release()
            } catch (_: Exception) {}
        }
    }
}

/**
 * Thông báo đồng hồ đếm ngược trực tiếp (Ongoing Chronometer) khi đang tập trung:
 * hiện mượt trên thanh trạng thái, màn hình khoá và thanh Live Update / Now Bar.
 */
object FocusLiveTimer {
    private const val CHANNEL_ID = "focus_live"
    private const val NOTIF_ID = 94021

    fun show(ctx: Context, endAtMs: Long, title: String, isBreak: Boolean) {
        try {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                if (nm.getNotificationChannel(CHANNEL_ID) == null) {
                    val ch = NotificationChannel(
                        CHANNEL_ID,
                        "Đồng hồ tập trung trực tiếp",
                        NotificationManager.IMPORTANCE_LOW
                    ).apply {
                        description = "Hiển thị thời gian còn lại khi phiên tập trung đang chạy"
                        setShowBadge(false)
                        enableVibration(false)
                        setSound(null, null)
                    }
                    nm.createNotificationChannel(ch)
                }
            }
            val openIntent = Shortcuts.openIntent(ctx, "focus")
            val pi = PendingIntent.getActivity(
                ctx,
                NOTIF_ID,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(ctx, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(ctx)
            }
            b.setSmallIcon(R.drawable.ic_shortcut_focus)
                .setContentTitle(if (isBreak) "Đang nghỉ ngắn" else "Đang tập trung cùng ReminderT")
                .setContentText(if (title.isNotBlank()) title else if (isBreak) "Thư giãn vài phút nhé" else "Chạm để mở đồng hồ")
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setShowWhen(true)
                .setWhen(endAtMs)
                .setUsesChronometer(true)
                .setContentIntent(pi)
                .setCategory(Notification.CATEGORY_PROGRESS)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                b.setChronometerCountDown(true)
            }
            nm.notify(NOTIF_ID, b.build())
        } catch (_: Exception) {
            // Không ảnh hưởng đồng hồ nếu người dùng tắt thông báo.
        }
    }

    fun clear(ctx: Context) {
        try {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(NOTIF_ID)
        } catch (_: Exception) {}
    }
}
