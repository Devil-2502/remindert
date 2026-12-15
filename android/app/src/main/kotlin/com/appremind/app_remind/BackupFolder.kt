package com.appremind.app_remind

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract

/**
 * 5.1: chép bản sao lưu tự động ra một thư mục người dùng chọn (thẻ nhớ,
 * thư mục Tải xuống, hoặc thư mục của app lưu trữ đám mây có hỗ trợ chọn
 * thư mục). Dùng Storage Access Framework nên không cần quyền bộ nhớ.
 */
object BackupFolder {
    private const val PREFIX = "ReminderT_tu_dong_"

    /** Tên dễ đọc của thư mục, null nếu không còn quyền truy cập. */
    fun label(ctx: Context, tree: Uri): String? = try {
        val doc = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        ctx.contentResolver.query(doc, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }
    } catch (e: Exception) {
        null
    }

    /** Ghi một file, rồi xoá bớt bản cũ do app tạo (giữ [keep] bản mới nhất). */
    fun write(ctx: Context, tree: Uri, name: String, bytes: ByteArray, keep: Int): String {
        val cr = ctx.contentResolver
        val parent = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val doc = DocumentsContract.createDocument(cr, parent, "application/json", name)
            ?: throw IllegalStateException("Không tạo được file trong thư mục đã chọn")
        cr.openOutputStream(doc, "w")?.use { it.write(bytes) } ?: throw IllegalStateException("Không ghi được file")
        // Liệt kê các bản cũ của app (chỉ file có tên bắt đầu bằng PREFIX).
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val mine = mutableListOf<Pair<String, String>>() // (tên, documentId)
        cr.query(
            children,
            arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME, DocumentsContract.Document.COLUMN_DOCUMENT_ID),
            null, null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                val n = c.getString(0) ?: continue
                if (n.startsWith(PREFIX) && n.endsWith(".json")) mine.add(n to c.getString(1))
            }
        }
        mine.sortByDescending { it.first }
        for ((_, id) in mine.drop(keep)) {
            try {
                DocumentsContract.deleteDocument(cr, DocumentsContract.buildDocumentUriUsingTree(tree, id))
            } catch (_: Exception) {
            }
        }
        return label(ctx, tree) ?: ""
    }
}
