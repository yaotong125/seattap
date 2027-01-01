# SeatTap

**SeatTap** is an NFC-powered university examination invigilation and seat allocation mobile application built with **Flutter**, **Firebase**, and the **MVVM** architecture pattern.

## Key Features

- **Role-Based Access (`Invigilator` & `Exam Officer`)**: Email/Password and `@graduate.utm.my` Google Sign-In backed by Firebase Authentication, App Check, and Cloud Firestore.
- **Two-Stage NFC Check-In Verification & Cross-Listed Course Support (`NTAG215` Type 2)**:
  - **Stage 1**: Reads the student's `matric_id` via `nfc_manager` (with manual entry fallback) and verifies enrollment using server-side Firestore `count()` queries across single or cross-listed course codes (`courseCodes`).
  - **Stage 2**: Verifies the student's enrolled `section` (supporting `ALL` and starred `*01` sections) before allocating an unoccupied seat (randomly, or following the manual assignment plan when Random Seat Assignment is toggled off) and displaying an iridescent **Holographic Seat Pass** (single-tap to view seat location).
- **Native Flutter Seat Map, Manual Seat Plan & Read-Only Landscape View**: Renders venue seating geometry (`row`, `column`, `aisle`) natively in Flutter with the `Whiteboard · Invigilator Desk` / `Lectern` placed inside the zoomable seat map, full-hall auto-fit, accurate recentering, seat search highlighting, top-right `⋮` menus (`Allocate Seats Manually` and full-screen `View Map Legend` modal with upper-left `×` close button), single-seat verification/removal, two-seat swapping, an independent manual seat plan (`seat_plans`), and a bar-free read-only landscape viewing mode (zoom & recenter only) on both **Current Exam** and **Allocate Seats**.
- **AI-Powered Exam Import (`CSV`, `Excel`, `PDF`)**: Bottom-right Import FAB on the Exams list validates CSV/XLSX/PDF schedules (rejecting JSON), routes CSV/XLSX/digital PDFs directly to **Firebase AI Logic** (`gemini-3.5-flash-lite` primary with SSE streaming and automatic failover across `gemini-helium`, `gemini-3.8-flash`, and `gemini-4-hydrogen`) and runs `pdfrx` + on-device ML Kit OCR for scanned PDFs first, displays live import progress stages, handles real-world UTM timetable edge cases without resetting live attendance on re-import, and previews extracted exams before committing to Firestore.
- **Server-Side Attendance Aggregations & Absentee Outreach**: Uses Firestore `count()` AggregateQueries for live `AttendancePage` overall/section radial charts (retaining Dart calculations only for cross-exam unique invigilator unions and absentee profile anti-joins), plus section-filtered WhatsApp outreach for absentees.
- **In-App Notifications, Audio Cues & Unread Badges**: Live in-app schedule notifications and exam hall chat (`flutter_chat_ui` v2) with `audioplayers` sound cues for scans, notifications, and chat send/receive, plus unread indicator dots on the bell and chat icons. *(Push notifications, OS banners, and direct reply are scheduled for Sprint 4.)*

## Project Structure (MVVM)

- `lib/core/` — Theme (`AppColors`, `AppTheme`, `AppMotion`), router (`go_router`), providers, shared widgets (`brand_mark.dart`, `common_widgets.dart`, `radial_charts.dart`, `status_view.dart`), and hardware/platform services (`nfc_service.dart`, `sound_effect_service.dart`, `notification_service.dart`, `active_view_tracker.dart`, `in_app_messaging_service.dart`, `external_launcher_service.dart`, `seat_allocation_preference.dart`).
- `lib/features/` — Feature modules (`onboarding`, `auth`, `exams`, `current_exam`, `notifications`, `profile`, `settings`), each separated into `model/`, `viewmodel/`, and `view/`.
- `firebase/` — Firestore & Storage security rules and complete setup guide (`FIREBASE_SETUP_GUIDE.md`).
