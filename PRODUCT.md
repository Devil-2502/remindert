# PRODUCT.md — ReminderT (v5.1)

## Product Overview
ReminderT is an offline-first Vietnamese task reminder, planning, habit, focus, and notes mobile app built with Flutter (Android & iOS). All core data lives locally in SQLite (schema v8); optional online sync, shared lists, and AI task breakdown only appear when configured via `env/online.json`.

## Core Values & Tone
- **Gentle, low-pressure productivity**: Encouraging, non-judgmental Vietnamese copy (e.g., *Ngày nhẹ nhàng*, weekly/monthly stats without harsh streak pressure, companion characters that never die, starve, or punish absence).
- **Fast capture, reliable reminders**: Natural Vietnamese quick-add parsing ("họp nhóm mai 9h"), multiple reminder offsets, loud full-screen alarms for critical tasks, lunar + solar countdowns, and a built-in reminder health check (`Kiểm tra lời nhắc`).
- **Accessible by default**: Minimum 48×48 touch targets, full Light/Dark contrast, system Reduce Motion compliance, and tested layouts from 320px width up to 200% text scaling.

## Primary Surfaces
- **4 Core Tabs (`HomeShell`)**: `Hôm nay` (Today), `Việc` (Tasks), `Lịch` (Calendar: Day/Week/Month + unscheduled tray), `Ghi chú` (Notes: Masonry/List, notebooks, checklists, images, encrypted secret notes).
- **Secondary Tools (grouped in `⋮` menu)**:
  - *Daily*: `Thói quen` (Habits), `Tập trung` (Focus Pomodoro), `Góc đồng hành` (Companion Corner: Garden, Panda/Cat pets, Collection).
  - *Planning & Review*: `Danh sách / dự án` (Lists), `Kế hoạch tuần` (Week Plan), `Kế hoạch mẫu` (Plan Templates), `Đếm ngược` (Countdowns), `Tổng kết ngày` (Day Review), `Thống kê` (Stats).
  - *System*: `Thùng rác` (Trash), `Cài đặt` (Settings).
