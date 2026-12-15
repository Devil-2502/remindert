package com.appremind.app_remind

import android.app.Application

/**
 * 5.2: lớp ứng dụng. Chạy mỗi khi tiến trình của app khởi động, kể cả khi
 * chỉ để xử lý nút trên thông báo hay lời nhắc ở nền:
 *  - theo dõi tệp dữ liệu widget do Dart ghi ở nền (xem [WidgetFileWatcher]);
 *  - bảo đảm lần nạp lời nhắc hằng ngày đã được hẹn (xem [DailyRefill]).
 */
class ReminderTApp : Application() {
    override fun onCreate() {
        super.onCreate()
        CrashFile.install(this)
        WidgetFileWatcher.start(this)
        DailyRefill.ensure(this)
    }
}
