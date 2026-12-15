package com.appremind.app_remind

// TỰ SINH bởi tool/gen_widget_theme.py. Đừng sửa tay: sửa layout rồi chạy lại.

object WidgetThemeMap {
    /** layout -> danh sách (id view, kiểu: bg = nền bo góc, bgc = nền màu, text = màu chữ, vai trò màu). */
    val byLayout: Map<Int, List<Triple<Int, String, String>>> = mapOf(
        R.layout.widget_bento_small to listOf(
            Triple(R.id.bento_root, "bg", "bg"),
            Triple(R.id.widget_bento_small_c1, "bg", "tile"),
            Triple(R.id.bento_count, "text", "onTile"),
            Triple(R.id.bento_label, "text", "onTile"),
            Triple(R.id.bento_line1, "bg", "row"),
            Triple(R.id.bento_check1, "text", "accent"),
            Triple(R.id.bento_row1, "text", "text"),
            Triple(R.id.bento_undo, "bg", "row"),
            Triple(R.id.bento_undo, "text", "accent"),
        ),
        R.layout.widget_bento_wide to listOf(
            Triple(R.id.bento_root, "bg", "bg"),
            Triple(R.id.widget_bento_wide_c1, "bg", "tile"),
            Triple(R.id.bento_count, "text", "onTile"),
            Triple(R.id.bento_label, "text", "onTile"),
            Triple(R.id.bento_done, "text", "onTile"),
            Triple(R.id.bento_add, "bg", "accent"),
            Triple(R.id.bento_add, "text", "onAccent"),
            Triple(R.id.bento_line1, "bg", "row"),
            Triple(R.id.bento_check1, "text", "accent"),
            Triple(R.id.bento_row1, "text", "text"),
            Triple(R.id.bento_line2, "bg", "row"),
            Triple(R.id.bento_check2, "text", "accent"),
            Triple(R.id.bento_row2, "text", "text"),
            Triple(R.id.bento_undo, "bg", "row"),
            Triple(R.id.bento_undo, "text", "accent"),
        ),
        R.layout.widget_buddy to listOf(
            Triple(R.id.buddy_root, "bg", "bg"),
            Triple(R.id.buddy_status, "bg", "tile"),
            Triple(R.id.buddy_status, "text", "onTile"),
            Triple(R.id.buddy_line, "text", "subtle"),
        ),
        R.layout.widget_countdown to listOf(
            Triple(R.id.widget_cd_root, "bg", "bg"),
            Triple(R.id.widget_cd_name, "text", "text"),
            Triple(R.id.widget_cd_date, "text", "subtle"),
            Triple(R.id.widget_cd_days, "text", "accent"),
        ),
        R.layout.widget_habits to listOf(
            Triple(R.id.widget_habits_c1, "bg", "bg"),
            Triple(R.id.widget_habits_c2, "text", "text"),
            Triple(R.id.widget_habits_summary, "text", "subtle"),
        ),
        R.layout.widget_today to listOf(
            Triple(R.id.widget_today_c1, "bg", "bg"),
            Triple(R.id.widget_today_c2, "text", "text"),
            Triple(R.id.widget_summary, "text", "subtle"),
            Triple(R.id.widget_add, "bg", "accent"),
            Triple(R.id.widget_add, "text", "onAccent"),
            Triple(R.id.widget_line1, "bg", "row"),
            Triple(R.id.widget_check1, "text", "accent"),
            Triple(R.id.widget_row1, "text", "text"),
            Triple(R.id.widget_line2, "bg", "row"),
            Triple(R.id.widget_check2, "text", "accent"),
            Triple(R.id.widget_row2, "text", "text"),
            Triple(R.id.widget_line3, "bg", "row"),
            Triple(R.id.widget_check3, "text", "accent"),
            Triple(R.id.widget_row3, "text", "text"),
            Triple(R.id.widget_line4, "bg", "row"),
            Triple(R.id.widget_check4, "text", "accent"),
            Triple(R.id.widget_row4, "text", "text"),
            Triple(R.id.widget_undo, "bg", "row"),
            Triple(R.id.widget_undo, "text", "accent"),
            Triple(R.id.widget_empty, "text", "subtle"),
            Triple(R.id.widget_focus, "text", "accent"),
        ),
    )
}
