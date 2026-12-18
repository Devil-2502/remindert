# ReminderT

An offline-first task reminder, calendar planner, habit tracker, focus timer, and encrypted notes app built with Flutter.

![Flutter](https://img.shields.io/badge/Flutter-3.50+-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-^3.14.2-0175C2?logo=dart&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS-3DDC84?logo=android&logoColor=white)
![Storage](https://img.shields.io/badge/Architecture-Offline--First%20SQLite-4A5568)

**[Download APK (Android, v1.0.0)](https://github.com/Devil-2502/remindert/releases/latest)**

## Screenshots

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/today.png" width="220" alt="Today screen" /><br /><sub><b>Today (Soft Bento)</b></sub></td>
    <td align="center"><img src="docs/screenshots/calendar.png" width="220" alt="Calendar screen" /><br /><sub><b>Calendar &amp; Timeline</b></sub></td>
    <td align="center"><img src="docs/screenshots/notes.png" width="220" alt="Notes screen" /><br /><sub><b>Notes &amp; Checklists</b></sub></td>
    <td align="center"><img src="docs/screenshots/companion.png" width="220" alt="Companion Corner screen" /><br /><sub><b>Companion Corner (3D)</b></sub></td>
  </tr>
</table>

> See [`docs/screenshots/README.md`](docs/screenshots/README.md) for the screenshot checklist.

## Key Features

- **Offline-First Local Storage (SQLite v8)**: All tasks, subtasks, dependencies, notes, habits, focus sessions, and companion state live locally on-device with transactional schema migrations (v1 → v8) and crash logging.
- **Smart Reminders & Reliability**: Natural Vietnamese quick-add parsing (`"họp nhóm mai 9h"`), multi-task Brain Dump, voice input, on-device ML Kit image OCR (Android), recurring rules, up to 4 reminder offsets, full-screen alarms, quiet hours, automatic reschedule after reboot/timezone change, and a built-in reminder diagnostics screen.
- **Calendar, Lunar Dates & Countdowns**: Day timeline with drag-and-drop time blocks, overlap warnings, free-time gaps, 1-tap local auto-scheduling, adaptive tablet Week grid (`>= 600px`), Month grid, Vietnamese lunar calendar dates, solar/lunar countdowns, and device calendar read/write integration.
- **Notes, Privacy & Encryption**: Masonry/list note views with cover images, notebooks, interactive checklists, app lock via PIN or biometrics (`local_auth`), and AES-256-GCM encrypted secret notes and password-protected backups (`cryptography` + `flutter_secure_storage`).
- **Focus Timer, Habits & Gentle Insights**: Timestamp-anchored Pomodoro timer with StandBy fullscreen mode, native ongoing chronometer notification, offline procedural ambient soundscapes (`AudioTrack`), flexible habits without punitive streak resets, Day Review, weekly/monthly statistics, and shareable Week Story cards.
- **Interactive Companion Corner**: Optional, zero-guilt gamification featuring a focus garden (3D potted plants) and 8 adoptable 3D plush pets with GPU Soft-Body mesh interaction (`Canvas.drawVertices`), wearable accessories, and automatic Rive (`.riv`) asset loading.
- **Android Home-Screen Widgets & OS Integration**: 5 Material You home-screen widgets (Today, Bento 2×2/4×2 with direct check-off & undo, Habits, Countdown, and 3D Buddy), app shortcuts, Quick Settings tile, share-sheet intake, and charging/Bluetooth context triggers.
- **Backup, Import/Export & Optional Cloud Sync**: Weekly auto-backups (local or SAF folder), password-encrypted exports, CSV/PDF/ICS export, import from `.ics`/Todoist/Google Tasks/CSV, optional Google Drive (`drive.appdata`) backup, and optional Supabase multi-device sync, shared lists, and AI task breakdown (completely hidden until configured).

## Tech Stack

| Layer | Packages / Native APIs | Purpose |
|---|---|---|
| **Framework & UI** | `flutter`, `material_ui`, `provider`, `intl` | Material 3 UI, reactive state management, localization & date formatting |
| **Local Persistence** | `sqflite`, `sqflite_common_ffi`, `path` | Offline SQLite v8 storage and desktop/CI database tests |
| **Notifications & Time** | `flutter_local_notifications`, `timezone`, `flutter_timezone` | Exact/recurring local notifications, full-screen alarms, timezone handling |
| **Security & Encryption** | `local_auth`, `flutter_secure_storage`, `cryptography` | PIN/biometric app lock, secure key storage, PBKDF2-SHA256 + AES-256-GCM encryption |
| **Media & Files** | `file_picker`, `image_picker`, `pdf` | Backup/import file picking, note images, OCR input, PDF schedule/note export |
| **Animation & Companion** | `rive` (`rive_native`), Flutter `Canvas.drawVertices` | Optional `.riv` skeletal animations and real-time GPU mesh deformation for 3D pets |
| **Optional Cloud** | `google_sign_in`, Supabase REST/Edge Functions (`server/supabase/`) | Optional Google Drive backup, multi-device sync, shared lists, AI breakdown proxy |
| **Android Native (Kotlin)** | `AppWidgetProvider`, `TileService`, `RecognizerIntent`, `AudioTrack`, `com.google.mlkit:text-recognition` | Home widgets + dynamic theming, Quick Settings tile, speech-to-text, offline focus audio, on-device OCR, reboot rescheduling |

## Architecture

ReminderT separates persistence, state, presentation, and platform capabilities cleanly under `lib/`:

- **Data Layer (`lib/data/`)**: Pure Dart domain models, SQLite DAOs and versioned migrations (`database.dart`, `v8_db.dart`, `companion_db.dart`), Vietnamese NLP parser (`quick_parse.dart`), recurrence engine (`recurrence.dart`), local auto-scheduler (`auto_schedule.dart`), encryption/lock (`lock.dart`, `backup_crypto.dart`), notification scheduler (`notifications.dart`), and the Android method-channel bridge (`platform_bridge.dart`).
- **State Layer (`lib/app_state.dart`)**: Central `ChangeNotifier` (`AppState`) exposed via `Provider`, coordinating optimistic UI updates, SQLite transactions, notification rescheduling, and home-widget payloads.
- **Optional Integrations (`lib/google/`, `lib/online/`)**: Feature-gated modules compiled with `--dart-define-from-file`; when omitted, all online UI entry points remain hidden.
- **Design System & UI (`lib/ui/`, `lib/screens/`)**: Tokenized Material 3 theme (`theme.dart` with custom `Brand`, `StatusColors`, `Density`, and `Prefs` extensions), reusable components (`widgets.dart`, `pill_tab_bar.dart`), companion renderers (`pet_visual.dart`, `plant.dart`), and feature screens tested from `320px` width up to `200%` text scaling.

```text
lib/
├── main.dart                  # App entry, deep links, notification launch handling
├── app_state.dart             # Central ChangeNotifier state (Provider)
├── background.dart            # Headless background handlers (widget & notification actions)
├── data/                      # SQLite v8, models, recurrence, NLP parser, crypto, OCR/platform bridge
├── google/                    # Optional Google Sign-In & Drive appdata backup
├── online/                    # Optional Supabase sync, shared lists & AI breakdown client
├── ui/                        # Material 3 tokens, PillTabBar, 3D/Rive companion & plant renderers
└── screens/                   # Feature screens (Today, Tasks, Calendar, Notes, Focus, Habits, Companion, Settings)
android/app/src/main/kotlin/   # Widgets, shortcuts, Quick Settings tile, ML Kit OCR, Focus audio & live timer
server/supabase/               # PostgreSQL schema (RLS) & optional AI Edge Function
test/                          # 40+ unit, database, layout, accessibility & UI test suites
docs/                          # Architecture, privacy, release, online setup & screenshot guides
```

## Getting Started

### Prerequisites

- **Flutter**: `3.50+` (tested on `3.50.2`, channel `stable`)
- **Dart SDK**: `^3.14.2` (defined in `pubspec.yaml`)
- **Android Studio / Xcode** for mobile builds; `sqlite3` shared library available on host for running local database tests.

### Install & Run (Offline Mode — Default)

```bash
git clone https://github.com/Devil-2502/App_Remind.git
cd App_Remind
flutter pub get
flutter run
```

Without extra configuration, the app runs 100% offline with local SQLite storage.

### Optional: Google Drive Backup & Supabase Sync

Configuration templates live in `env/`. Copy the example files and fill in your own credentials:

```bash
# Optional: Google Sign-In & Drive backup (see docs/GOOGLE.md)
cp env/google.example.json env/google.json

# Optional: Supabase sync, shared lists & AI breakdown (see docs/ONLINE.md)
cp env/online.example.json env/online.json
```

Run or build with `--dart-define-from-file`:

```bash
flutter run --dart-define-from-file=env/google.json
flutter run --dart-define-from-file=env/online.json
```

> **Security note**: Both `env/google.json` and `env/online.json` are listed in `.gitignore`. **Never commit real `env/*.json` files**, API keys, OAuth client IDs, or Supabase service keys to version control.

## Testing

The `test/` directory contains 40+ test suites covering SQLite migrations, recurrence rules, Vietnamese quick-add parsing, encryption/backups, accessibility (minimum `48×48` touch targets and WCAG contrast), and responsive layouts (`320px–430px`, Light/Dark mode, `100%–200%` text scaling).

```bash
# Static analysis
flutter analyze

# Run the entire test suite (requires host sqlite3 for database tests)
flutter test

# Run core UI, layout, accessibility, and companion tests
flutter test test/layout_test.dart test/v6_layout_test.dart test/companion_ui_test.dart test/v10_upgrades_test.dart
```

## Changelog

Detailed version history (in Vietnamese) is maintained in [CHANGELOG.md](CHANGELOG.md).

## Roadmap

Items currently tracked in repository docs:

- **English localization** (currently Vietnamese UI; planned for the next minor release per `docs/BAN_GIAO_5_5.md`).
- **iOS Home-Screen Widgets & Share Extension** (Xcode extension targets to match Android widget and share-intake parity).
- **Custom Rive (`.riv`) skeletal character animations** (runtime bridge is ready in `assets/rive/`).

## Author

**Lê Trung Bảo** — GitHub [@Devil-2502](https://github.com/Devil-2502)
