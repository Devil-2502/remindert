package com.appremind.app_remind

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log

/**
 * 5.2: lối tắt khi nhấn giữ biểu tượng app (Thêm việc, Nói việc cần nhớ,
 * Ghi chú mới, Tập trung). Mỗi lối tắt mở MainActivity với
 * remindert://open/<đích>, giống nút trên widget.
 */
object Shortcuts {
    fun openIntent(ctx: Context, target: String): Intent =
        Intent(Intent.ACTION_VIEW, Uri.parse("remindert://open/$target"))
            .setClass(ctx, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)

    fun publish(ctx: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N_MR1) return
        try {
            val sm = ctx.getSystemService(ShortcutManager::class.java) ?: return
            fun item(id: String, target: String, short: Int, long: Int, icon: Int, rank: Int) =
                ShortcutInfo.Builder(ctx, id)
                    .setShortLabel(ctx.getString(short))
                    .setLongLabel(ctx.getString(long))
                    .setIcon(Icon.createWithResource(ctx, icon))
                    .setIntent(openIntent(ctx, target))
                    .setRank(rank)
                    .build()
            val list = listOf(
                item("add", "quickadd", R.string.shortcut_add_short, R.string.shortcut_add_long, R.drawable.ic_shortcut_add, 0),
                item("voice", "voice", R.string.shortcut_voice_short, R.string.shortcut_voice_long, R.drawable.ic_shortcut_voice, 1),
                item("note", "newnote", R.string.shortcut_note_short, R.string.shortcut_note_long, R.drawable.ic_shortcut_note, 2),
                item("focus", "focus", R.string.shortcut_focus_short, R.string.shortcut_focus_long, R.drawable.ic_shortcut_focus, 3),
            )
            // Hệ thống chỉ cho tối đa vài lối tắt (thường là 4 hoặc 5).
            sm.dynamicShortcuts = list.take(sm.maxShortcutCountPerActivity.coerceAtLeast(1))
        } catch (e: Exception) {
            Log.w("ReminderT", "Không tạo được lối tắt", e)
        }
    }
}

/**
 * 5.2: ô "Thêm việc" trong bảng Cài đặt nhanh (kéo thanh thông báo xuống,
 * bấm bút chì để thêm ô). Chạm vào: mở khung thêm nhanh của ReminderT.
 */
class QuickAddTileService : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        qsTile?.let {
            it.state = Tile.STATE_INACTIVE
            it.label = getString(R.string.tile_add_label)
            it.updateTile()
        }
    }

    override fun onClick() {
        super.onClick()
        val open = Runnable {
            val intent = Shortcuts.openIntent(this, "quickadd")
            try {
                if (Build.VERSION.SDK_INT >= 34) {
                    startActivityAndCollapse(
                        PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                    )
                } else {
                    @Suppress("DEPRECATION")
                    startActivityAndCollapse(intent)
                }
            } catch (e: Exception) {
                Log.w("ReminderT", "Không mở được thêm nhanh từ Cài đặt nhanh", e)
            }
        }
        // Máy đang khoá: mở khoá trước rồi mới mở app.
        if (isLocked) unlockAndRun(open) else open.run()
    }
}
