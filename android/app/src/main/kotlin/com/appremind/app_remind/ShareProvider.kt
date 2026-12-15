package com.appremind.app_remind

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import java.io.File
import java.io.FileNotFoundException

/**
 * 5.1: chia sẻ ảnh (tổng kết tuần) cho app khác mà không cần quyền bộ nhớ.
 * 5.4: thêm mở / chia sẻ tệp đính kèm, PDF và .ics (chép vào cache/share trước).
 * Chỉ đọc, chỉ các file trong cache/share do chính app vừa ghi.
 */
class ShareProvider : ContentProvider() {
    companion object {
        private val SAFE = Regex("[A-Za-z0-9_.-]+")

        fun dir(ctx: Context) = File(ctx.cacheDir, "share").apply { mkdirs() }

        /** Ghi ảnh rồi mở bảng Chia sẻ của hệ thống. */
        fun shareImage(ctx: Context, bytes: ByteArray, name: String, text: String?): Boolean {
            val safe = if (name.matches(SAFE)) name else "share.png"
            dir(ctx).listFiles()?.forEach { it.delete() } // Chỉ giữ tệp mới nhất.
            File(dir(ctx), safe).writeBytes(bytes)
            val uri = Uri.parse("content://${ctx.packageName}.share/$safe")
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "image/png"
                putExtra(Intent.EXTRA_STREAM, uri)
                if (!text.isNullOrEmpty()) putExtra(Intent.EXTRA_TEXT, text)
                clipData = android.content.ClipData.newRawUri("", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            ctx.startActivity(chooser)
            return true
        }

        /** Tên an toàn để hiện cho app khác (giữ phần mở rộng). */
        private fun safeName(name: String, fallback: String): String {
            val cleaned = name.replace(Regex("[^A-Za-z0-9_.-]"), "_").trim('.', '_').take(80)
            return if (cleaned.isEmpty() || !cleaned.matches(SAFE)) fallback else cleaned
        }

        /** 5.4: chép tệp vào cache/share rồi trả về địa chỉ content:// để app khác đọc. */
        private fun stage(ctx: Context, path: String, name: String): Uri {
            val src = File(path)
            if (!src.exists()) throw FileNotFoundException(path)
            val safe = safeName(name, src.name)
            val out = File(dir(ctx), safe)
            src.copyTo(out, overwrite = true)
            return Uri.parse("content://${ctx.packageName}.share/$safe")
        }

        /** Mở tệp (đính kèm, PDF, .ics) bằng app phù hợp trên máy. */
        fun viewFile(ctx: Context, path: String, mime: String, name: String): Boolean {
            val uri = stage(ctx, path, name)
            val view = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            return try {
                ctx.startActivity(Intent.createChooser(view, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                true
            } catch (e: android.content.ActivityNotFoundException) {
                false
            }
        }

        /** Gửi tệp qua bảng Chia sẻ của hệ thống. */
        fun shareFile(ctx: Context, path: String, mime: String, name: String, text: String?): Boolean {
            val uri = stage(ctx, path, name)
            val send = Intent(Intent.ACTION_SEND).apply {
                type = mime
                putExtra(Intent.EXTRA_STREAM, uri)
                if (!text.isNullOrEmpty()) putExtra(Intent.EXTRA_TEXT, text)
                clipData = android.content.ClipData.newRawUri("", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            ctx.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            return true
        }

        fun mimeOf(name: String): String {
            val ext = name.substringAfterLast('.', "").lowercase()
            return when (ext) {
                "png" -> "image/png"
                "jpg", "jpeg" -> "image/jpeg"
                "webp" -> "image/webp"
                "pdf" -> "application/pdf"
                "ics" -> "text/calendar"
                "m4a", "aac" -> "audio/mp4"
                "mp3" -> "audio/mpeg"
                "txt" -> "text/plain"
                "csv" -> "text/csv"
                "json" -> "application/json"
                else -> android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "application/octet-stream"
            }
        }
    }

    private fun fileFor(uri: Uri): File {
        val name = uri.lastPathSegment ?: throw FileNotFoundException()
        if (!name.matches(SAFE)) throw FileNotFoundException()
        val f = File(dir(context!!), name)
        if (!f.exists()) throw FileNotFoundException()
        return f
    }

    override fun onCreate(): Boolean = true

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor =
        ParcelFileDescriptor.open(fileFor(uri), ParcelFileDescriptor.MODE_READ_ONLY)

    override fun getType(uri: Uri): String = mimeOf(uri.lastPathSegment ?: "")

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?): Cursor {
        val f = fileFor(uri)
        val cols = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val c = MatrixCursor(cols)
        c.addRow(cols.map<String, Any?> { if (it == OpenableColumns.SIZE) f.length() else if (it == OpenableColumns.DISPLAY_NAME) f.name else null }.toTypedArray())
        return c
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int = 0
}
