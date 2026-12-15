package com.appremind.app_remind

import android.content.Context
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import android.os.SystemClock
import java.io.File

/**
 * 5.4: ghi âm ghi nhớ cho việc (AAC trong .m4a) và phát lại ngay trong app.
 * Chỉ một bản ghi / một bản phát cùng lúc. Tệp nằm trong thư mục dữ liệu của app.
 */
object AudioMemo {
    private var recorder: MediaRecorder? = null
    private var recordFile: File? = null
    private var startedAt = 0L
    private var player: MediaPlayer? = null
    private var playingPath: String? = null

    /** Bắt đầu ghi vào [path]. Trả về false nếu không mở được micro. */
    fun start(ctx: Context, path: String): Boolean {
        cancel()
        val f = File(path)
        f.parentFile?.mkdirs()
        val r = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) MediaRecorder(ctx) else @Suppress("DEPRECATION") MediaRecorder()
        return try {
            r.setAudioSource(MediaRecorder.AudioSource.MIC)
            r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            r.setAudioEncodingBitRate(64000)
            r.setAudioSamplingRate(44100)
            r.setMaxDuration(10 * 60 * 1000) // Tối đa 10 phút.
            r.setOutputFile(f.absolutePath)
            r.prepare()
            r.start()
            recorder = r
            recordFile = f
            startedAt = SystemClock.elapsedRealtime()
            true
        } catch (e: Exception) {
            try { r.release() } catch (_: Exception) {}
            f.delete()
            false
        }
    }

    /** Số mili giây đã ghi (0 nếu không ghi). */
    fun elapsed(): Long = if (recorder == null) 0 else SystemClock.elapsedRealtime() - startedAt

    /** Dừng và giữ tệp. Trả về thời lượng (ms) hoặc null nếu bản ghi hỏng / quá ngắn. */
    fun stop(): Long? {
        val r = recorder ?: return null
        val f = recordFile
        val ms = elapsed()
        recorder = null
        recordFile = null
        return try {
            r.stop()
            r.release()
            if (ms < 500) { f?.delete(); null } else ms
        } catch (e: Exception) {
            try { r.release() } catch (_: Exception) {}
            f?.delete()
            null
        }
    }

    /** Dừng và xoá tệp đang ghi. */
    fun cancel() {
        val r = recorder ?: return
        val f = recordFile
        recorder = null
        recordFile = null
        try { r.stop() } catch (_: Exception) {}
        try { r.release() } catch (_: Exception) {}
        f?.delete()
    }

    fun play(path: String): Boolean {
        stopPlay()
        val p = MediaPlayer()
        return try {
            p.setDataSource(path)
            p.setOnCompletionListener { stopPlay() }
            p.prepare()
            p.start()
            player = p
            playingPath = path
            true
        } catch (e: Exception) {
            try { p.release() } catch (_: Exception) {}
            false
        }
    }

    fun stopPlay() {
        val p = player ?: return
        player = null
        playingPath = null
        try { p.stop() } catch (_: Exception) {}
        try { p.release() } catch (_: Exception) {}
    }

    fun playState(): Map<String, Any?> {
        val p = player ?: return mapOf("playing" to false)
        return try {
            mapOf("playing" to true, "path" to playingPath, "pos" to p.currentPosition, "dur" to p.duration)
        } catch (e: Exception) {
            mapOf("playing" to false)
        }
    }
}
