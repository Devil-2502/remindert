package com.appremind.app_remind

import android.content.Context
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Color
import android.os.Build
import android.widget.RemoteViews

/**
 * 5.5: tô widget theo màu của app (khi người dùng bật "Widget dùng màu của
 * app"). Dữ liệu màu nằm trong khối "theme" của dữ liệu widget do Dart gửi:
 * {"light": {"bg": "#FFxxxxxx", …}, "dark": {…}}. Vị trí cần tô lấy từ
 * [WidgetThemeMap] (tự sinh từ layout). Chỉ chạy trên Android 12+, nơi
 * RemoteViews tô được nền bo góc; máy cũ giữ màu mặc định.
 */
object WidgetTheme {
    fun views(ctx: Context, layout: Int): RemoteViews {
        val v = RemoteViews(ctx.packageName, layout)
        try {
            apply(ctx, v, layout)
        } catch (_: Exception) {
        }
        return v
    }

    fun apply(ctx: Context, v: RemoteViews, layout: Int) {
        if (Build.VERSION.SDK_INT < 31) return
        val theme = WidgetData.load(ctx)?.optJSONObject("theme") ?: return
        val night = (ctx.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        val set = theme.optJSONObject(if (night) "dark" else "light") ?: return
        val items = WidgetThemeMap.byLayout[layout] ?: return
        for ((id, kind, role) in items) {
            val hex = set.optString(role, "")
            if (hex.isEmpty()) continue
            val c = try {
                Color.parseColor(hex)
            } catch (_: IllegalArgumentException) {
                continue
            }
            when (kind) {
                "text" -> v.setTextColor(id, c)
                "bg" -> v.setColorStateList(id, "setBackgroundTintList", ColorStateList.valueOf(c))
                "bgc" -> v.setInt(id, "setBackgroundColor", c)
            }
        }
    }
}
