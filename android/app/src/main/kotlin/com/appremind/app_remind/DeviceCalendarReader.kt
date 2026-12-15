package com.appremind.app_remind

import android.content.ContentUris
import android.content.Context
import android.provider.CalendarContract

/**
 * 5.2: đọc sự kiện trong lịch của điện thoại (Google Calendar và các lịch đã
 * đồng bộ trên máy) qua CalendarContract. Chỉ đọc, cần quyền READ_CALENDAR.
 * Không ghi, không gửi dữ liệu ra khỏi máy.
 */
object DeviceCalendarReader {
    private const val MAX_ROWS = 2000

    fun read(ctx: Context, from: Long, to: Long): List<Map<String, Any?>> {
        val uri = CalendarContract.Instances.CONTENT_URI.buildUpon().also {
            ContentUris.appendId(it, from)
            ContentUris.appendId(it, to)
        }.build()
        val projection = arrayOf(
            CalendarContract.Instances.EVENT_ID,
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.END,
            CalendarContract.Instances.ALL_DAY,
            CalendarContract.Instances.DISPLAY_COLOR,
            CalendarContract.Instances.CALENDAR_DISPLAY_NAME,
            CalendarContract.Instances.EVENT_LOCATION,
            CalendarContract.Instances.STATUS,
        )
        // Chỉ lịch đang bật hiển thị, bỏ sự kiện đã huỷ.
        val selection = "${CalendarContract.Instances.VISIBLE} = 1 AND " +
            "(${CalendarContract.Instances.STATUS} IS NULL OR ${CalendarContract.Instances.STATUS} != ${CalendarContract.Instances.STATUS_CANCELED})"
        val out = ArrayList<Map<String, Any?>>()
        ctx.contentResolver.query(uri, projection, selection, null, "${CalendarContract.Instances.BEGIN} ASC")?.use { c ->
            while (c.moveToNext() && out.size < MAX_ROWS) {
                out.add(
                    mapOf(
                        "id" to c.getLong(0),
                        "title" to (c.getString(1) ?: ""),
                        "begin" to c.getLong(2),
                        "end" to c.getLong(3),
                        "allDay" to (c.getInt(4) == 1),
                        "color" to (if (c.isNull(5)) null else c.getInt(5)),
                        "calendar" to (c.getString(6) ?: ""),
                        "location" to (c.getString(7) ?: ""),
                    )
                )
            }
        }
        return out
    }
}
