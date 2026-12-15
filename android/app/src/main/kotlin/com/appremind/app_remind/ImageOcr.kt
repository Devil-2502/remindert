package com.appremind.app_remind

import android.content.Context
import android.net.Uri
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.File

/**
 * Quét chữ từ ảnh chụp màn hình / hóa đơn / lịch học 100% trên máy (offline)
 * bằng Google ML Kit Text Recognition. Không gửi ảnh ra ngoài.
 */
object ImageOcr {
    fun recognize(ctx: Context, path: String, onDone: (String?, String?) -> Unit) {
        val file = File(path)
        if (!file.exists()) {
            onDone(null, "Không tìm thấy tệp ảnh.")
            return
        }
        try {
            val image = InputImage.fromFilePath(ctx, Uri.fromFile(file))
            val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
            recognizer.process(image)
                .addOnSuccessListener { visionText ->
                    val lines = visionText.textBlocks
                        .flatMap { it.lines }
                        .map { it.text.trim() }
                        .filter { it.isNotEmpty() }
                    recognizer.close()
                    onDone(lines.joinToString("\n"), null)
                }
                .addOnFailureListener { e ->
                    recognizer.close()
                    onDone(null, e.message ?: "Không đọc được chữ trong ảnh.")
                }
        } catch (e: Exception) {
            onDone(null, e.message ?: "Lỗi mở ảnh.")
        }
    }
}
