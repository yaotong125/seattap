# SeatTap

**SeatTap** is an NFC-powered university examination invigilation and seat allocation mobile application built with **Flutter**, **TypeScript**, **Firebase**, and the **MVVM** architecture pattern.

## Key Features

- **Role-Based Access (`Invigilator` & `Exam Officer`)**: Email/Password and `@graduate.utm.my` Google Sign-In backed by Firebase Authentication and Cloud Firestore.
- **Two-Stage NFC Check-In Verification & Random Seat Allocation (`NTAG215` Type 2)**:
  - **Stage 1**: Reads the student's `matric_id` via `nfc_manager` (with manual entry fallback) and verifies enrollment in the exam's course `code`.
  - **Stage 2**: Verifies that the student's enrolled `section` is assigned to the active exam session before **randomly allocating** an unoccupied seat and displaying an iridescent **Holographic Seat Pass**.
- **Live Web Seat Map (`seatchart` on Vercel + `webview_flutter`)**: Renders venue seating geometry (`row`, `column`, `aisle`) via a TypeScript `seatchart` web app deployed on Vercel and embedded with `webview_flutter` (with offline local grid fallback), supporting single-seat verification & removal and two-seat swapping.
- **Minimal Radial Attendance & Absentee Outreach**: Displays `RadialChartShape` attendance visualizations on **Exam Details** and **Attendance** screens, per-section `RadialChartText` metrics, and section-filtered WhatsApp outreach for absentees.
- **Flyer Chat v2 Invigilator Messaging & Audio Feedback**: Real-time exam hall chat room built with `flutter_chat_ui`, `flutter_chat_core`, `flyer_chat_text_message`, `flyer_chat_image_message`, and `flyer_chat_file_message`, paired with `firebase_in_app_messaging` triggers and normalized `audioplayers` scan cues.

## Project Structure (MVVM)

- `lib/core/` — Theme (`temp/design/brex.DESIGN.md`), router (`go_router`), providers, shared widgets (`radial_charts.dart`), and hardware/platform services (`nfc_service.dart`, `sound_effect_service.dart`, `in_app_messaging_service.dart`, `external_launcher_service.dart`).
- `lib/features/` — Feature modules (`onboarding`, `auth`, `exams`, `current_exam`, `notifications`, `profile`, `settings`), each separated into `model/`, `viewmodel/`, and `view/`.
- `seatmap_web/` — MVVM TypeScript + Vite + `seatchart` + Firebase web seat-map application deployed to Vercel.
- `firebase/` — Firestore & Storage security rules and manual setup guide (`FIREBASE_SETUP_GUIDE.md`).
