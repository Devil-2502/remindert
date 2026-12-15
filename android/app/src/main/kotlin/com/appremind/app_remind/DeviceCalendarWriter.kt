package com.appremind.app_remind

import android.content.ContentProviderOperation
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.provider.CalendarContract
import java.util.TimeZone

/**
 * 5.4: ghi việc của ReminderT vào một lịch trên điện thoại (thường là lịch
 * Google của người dùng). Lịch đó tự đồng bộ lên Google Calendar qua tài
 * khoản Google trên máy, nên app không cần đăng nhập hay xin quyền Google.
 * Cần quyền READ_CALENDAR + WRITE_CALENDAR. App chỉ sửa / xoá sự kiện do
 * chính nó tạo (mã sự kiện lưu trong cài đặt của app).
 */
object DeviceCalendarWriter {
    /** Các lịch ghi được (quyền từ Người đóng góp trở lên), lịch Google trước. */
    fun calendars(ctx: Context): List<Map<String, Any?>> {
        val projection = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            CalendarContract.Calendars.ACCOUNT_NAME,
            CalendarContract.Calendars.ACCOUNT_TYPE,
            CalendarContract.Calendars.CALENDAR_COLOR,
            CalendarContract.Calendars.IS_PRIMARY,
        )
        val sel = "${CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL} >= ${CalendarContract.Calendars.CAL_ACCESS_CONTRIBUTOR} AND " +
            "${CalendarContract.Calendars.VISIBLE} = 1"
        val out = ArrayList<Map<String, Any?>>()
        ctx.contentResolver.query(CalendarContract.Calendars.CONTENT_URI, projection, sel, null, null)?.use { c ->
            while (c.moveToNext()) {
                out.add(
                    mapOf(
                        "id" to c.getLong(0),
                        "name" to (c.getString(1) ?: ""),
                        "account" to (c.getString(2) ?: ""),
                        "google" to (c.getString(3) == "com.google"),
                        "color" to (if (c.isNull(4)) null else c.getInt(4)),
                        "primary" to (!c.isNull(5) && c.getInt(5) == 1),
                    )
                )
            }
        }
        return out.sortedWith(compareBy({ it["google"] != true }, { it["primary"] != true }))
    }

    /**
     * Áp một lượt thay đổi. [upserts]: key (mã việc), eventId (có thể null),
     * title, description, begin, end. [deletes]: mã sự kiện cần xoá.
     * Trả về key → mã sự kiện (sự kiện đã bị người dùng xoá ở lịch thì tạo lại).
     */
    fun apply(ctx: Context, calendarId: Long, upserts: List<Map<String, Any?>>, deletes: List<Long>): Map<String, Long> {
        val cr = ctx.contentResolver
        val result = HashMap<String, Long>()
        for (id in deletes) {
            try {
                cr.delete(ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id), null, null)
            } catch (_: Exception) {
            }
        }
        val tz = TimeZone.getDefault().id
        for (u in upserts) {
            val key = u["key"] as? String ?: continue
            val values = ContentValues().apply {
                put(CalendarContract.Events.CALENDAR_ID, calendarId)
                put(CalendarContract.Events.TITLE, u["title"] as? String ?: "")
                put(CalendarContract.Events.DESCRIPTION, u["description"] as? String ?: "")
                put(CalendarContract.Events.DTSTART, (u["begin"] as Number).toLong())
                put(CalendarContract.Events.DTEND, (u["end"] as Number).toLong())
                put(CalendarContract.Events.EVENT_TIMEZONE, tz)
                put(CalendarContract.Events.HAS_ALARM, 0)
            }
            val existing = (u["eventId"] as? Number)?.toLong()
            var id: Long? = null
            if (existing != null) {
                val n = try {
                    cr.update(ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, existing), values, null, null)
                } catch (_: Exception) {
                    0
                }
                if (n > 0 && isAlive(ctx, existing)) id = existing
            }
            if (id == null) {
                val uri = cr.insert(CalendarContract.Events.CONTENT_URI, values) ?: continue
                id = ContentUris.parseId(uri)
            }
            result[key] = id
        }
        return result
    }

    /** Sự kiện còn tồn tại và chưa bị đánh dấu xoá (người dùng xoá trong Google Calendar). */
    private fun isAlive(ctx: Context, id: Long): Boolean {
        ctx.contentResolver.query(
            ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id),
            arrayOf(CalendarContract.Events.DELETED), null, null, null,
        )?.use { c -> return c.moveToFirst() && c.getInt(0) == 0 }
        return false
    }
}
