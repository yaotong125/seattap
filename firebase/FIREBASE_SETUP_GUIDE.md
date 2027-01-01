# SeatTap — Firebase Console Setup & Supporting Data Guide

This guide covers configuring Firebase for SeatTap and seeding the **minimum necessary supporting data** in Cloud Firestore aligned with the official UTM examination timetable (`temp/documents/THE_UNDERGRADUATE_FINAL_EXAMINATION_TIMETABLE_SEMESTER_I,20262027 (6).pdf`).

> **Exams Are NOT Mocked:** Do **not** manually create `exams`, `courses`, `notifications`, `attendances`, `seat_plans`, or `messages` documents. All exam sessions, course records, and schedule notifications are created automatically when an **Exam Officer** imports the timetable PDF through the app's AI Import flow.

---

## 1. Register the Android App & Download `google-services.json`

SeatTap runs directly against live Cloud Firestore with offline persistence enabled (`Settings(persistenceEnabled: true)`). Empty collections show clean empty states, and all check-ins, manual seat plans, swaps, removals, profile updates, and chat messages persist across sign-out and re-login.

1. In the [Firebase Console](https://console.firebase.google.com/), open your project and go to **Project Settings → General → Your apps → Add app → Android**.
2. Set **Android package name** to:
   ```text
   com.utm.seattap
   ```
3. Add your **Debug signing certificate fingerprints** (required for Google Sign-In):
   - **SHA-1:** `95:21:9E:56:3C:2C:A3:5A:58:B5:D3:F5:5E:6F:55:6B:51:22:AD:D1`
   - **SHA-256:** `BE:77:66:39:F2:1B:91:64:28:25:5E:25:12:A4:DB:58:D4:DE:AD:74:6D:8A:A5:6A:C6:81:58:F2:2A:FE:65:B8`
4. Download `google-services.json` and place it at:
   ```text
   android/app/google-services.json
   ```

---

## 2. Enable Firebase Services & Security Rules

1. **Authentication → Sign-in method**:
   - Enable **Email/Password**.
   - Enable **Google** (select a project support email and save).
2. **Firestore Database**:
   - Create the database in **Production mode**.
   - Paste the contents of [`firebase/firestore.rules`](firestore.rules) into **Firestore Database → Rules** and click **Publish**.
3. **Storage**:
   - Enable **Firebase Storage**.
   - Paste the contents of [`firebase/storage.rules`](storage.rules) into **Storage → Rules** and click **Publish**.
4. **In-App Messaging (FIAM)**:
   - Open **Engage → In-App Messaging** and create a campaign targeting the event `exam_session_opened` (triggered automatically when an invigilator opens **Current Exam**).

### 2.1 How Firestore & Storage Security Rules Protect SeatTap

Because exams are imported directly from the official timetable PDF (which lists lecturer names rather than Firebase Auth UIDs), SeatTap handles authorization in two layers:

- **Automatic resolution during import (`ExamRepository.importExams`)**: When an Exam Officer imports a schedule, the app reads `/users` (permitted for `isExamOfficer()`), matches each cleaned lecturer name against `displayName` / `officialName` / `staffId` / `email` (ignoring `(P)`, leading `*`, curly apostrophes, and honorific prefixes), and stores matched `uid`, `staffId`, and `officialName` values inside `exams.invigilatorIds` while keeping `exams.invigilators` as the clean lecturer display-name list (so invigilator counts stay accurate).
- **Rules fallback (`isAssignedToExam`)**: In [`firebase/firestore.rules`](firestore.rules), an authenticated user is authorized for an exam's attendance updates, `attendances`, `seat_plans`, and `messages` if they are an `examOfficer`, or if any of `request.auth.uid`, `users/{uid}.staffId`, or Console-provisioned `users/{uid}.officialName` appears in `exams.invigilators` or `exams.invigilatorIds`.

#### Collection-by-Collection Rules Summary (`firebase/firestore.rules`)

| Collection / Subcollection | `read` | `create` / `delete` | `update` |
|---|---|---|---|
| `/users/{userId}` | Owner (`request.auth.uid == userId`) or `isExamOfficer()` (protects staff directory privacy while allowing import-time lecturer matching) | Denied (`false`) | Owner only; `affectedKeys().hasOnly(['displayName', 'phone', 'photoUrl', 'updatedAt'])` and `1 <= displayName.size() <= 80` (`role`, `staffId`, `officialName` stay immutable) |
| `/notifications/{notificationId}` | `signedIn()` | `isExamOfficer()` | `signedIn()`, `affectedKeys().hasOnly(['readBy'])` |
| `/students/{matricId}` | `signedIn()` | `isExamOfficer()` | `isExamOfficer()` |
| `/courses/{code}` | `signedIn()` | `isExamOfficer()` | `isExamOfficer()` |
| `/enrollments/{enrollmentId}` | `signedIn()` | `isExamOfficer()` | `isExamOfficer()` |
| `/venues/{venueId}` | `signedIn()` | `isExamOfficer()` | `isExamOfficer()` |
| `/exams/{examId}` | `signedIn()` | `isExamOfficer()` | `isExamOfficer()`, or `isAssignedToExam(resource.data)` with `affectedKeys().hasOnly(['no_of_attendees', 'checkedIn', 'updatedAt'])` |
| `/exams/{examId}/attendances/{matricId}` | `signedIn()` | `isAssignedToExam(...)` | `isAssignedToExam(...)` |
| `/exams/{examId}/seat_plans/{matricId}` | `signedIn()` | `isAssignedToExam(...)` | `isAssignedToExam(...)` |
| `/exams/{examId}/messages/{messageId}` | `signedIn()` | `create`: `isAssignedToExam(...)`, `senderId == request.auth.uid`, `1 <= senderName.size() <= 120`, optional `senderPhotoUrl <= 125,000` chars, plus valid text (`<= 1,000` chars) **or** `image`/`file` attachment (`attachmentUrl <= 950,000` chars, `fileName <= 255`, `fileSize <= 10 MB`). `delete`: Denied (`false`) | Denied (`false`, messages are immutable) |

#### Firebase Storage Rules (`firebase/storage.rules`) & Inline Fallback

- `profile_photos/{fileName}`: `read` for authenticated users; `write` only when `fileName == request.auth.uid + '.jpg'`, size `< 5 MB`, and `contentType` matches `image/*`.
- `chat_attachments/{examId}/{fileName}`: `read` for authenticated users; `write` when `1 <= fileName.size() <= 200` and size `< 10 MB`.
- If Firebase Storage is not provisioned yet or an upload times out (`3–6s`), `ProfilePhotoRepository` and `ChatAttachmentRepository` fall back to compact inline `data:` base64 URIs stored in Firestore (chat attachments capped at **650 KB** raw bytes so `attachmentUrl` stays within the `950,000`-char rules guard and Firestore's 1 MB document limit).

### 2.2 Firebase AI Logic, Quota/Latency Resolution & App Check Setup (Exam Import)

Exam Import sends **CSV, XLSX, and digital PDF** files directly to **Firebase AI Logic** (`FirebaseAI.googleAI()`) over **SSE streaming (`generateContentStream`)** with `maxOutputTokens: 65536`, a `45s` per-chunk inactivity timeout, a `90s` per-attempt deadline, and a dedicated `http.Client` closed in `finally`. Scanned PDFs run through `pdfrx` + on-device ML Kit OCR first. JSON files and files over **20 MB** are rejected.

#### Root-Cause Findings (Sprint 3 Exam Import Investigation)

1. **Connection & API Key Healthy**: Live `countTokens` probes against `firebasevertexai.googleapis.com` (`seattap-8a264`, package `com.utm.seattap`, debug SHA-1) returned `HTTP 200` in ~1.2s, confirming Firebase AI Logic, API key setup, and opt-in `ENABLE_APP_CHECK` in `lib/main.dart` are healthy.
2. **Free-Tier Per-Model Daily Cap & Latency on `gemini-4-hydrogen`**: On the Gemini Developer API Free Tier, `gemini-4-hydrogen` enforces a **20 requests/day per-model cap** (`GenerateRequestsPerDayPerProjectPerModel-FreeTier`, resetting at midnight Pacific Time). Meanwhile, the 10-page UTM timetable PDF (`145.8 KB`, `6,295` input tokens) contains **73 distinct exam rows** producing **`~11,500–12,076` JSON output tokens**. Because `gemini-4-hydrogen` does not support `ThinkingLevel.minimal`, unary `generateContent` calls took 75–120+s and repeatedly hit `429 QuotaExceeded` / idle socket drops with zero failover.
3. **Fix Applied (Multi-Model Streaming Failover)**: SeatTap now uses **`gemini-3.5-flash-lite` (`ThinkingLevel.minimal`)** as its primary model (extracts all **73/73 rows** in ~21–23s via SSE streaming) and automatically fails over across distinct Free-Tier `PerModel` quota buckets on `429 QuotaExceeded`, transient `GEMINI_DEVELOPER_OVERLOADED` / `5xx`, timeouts, or dropped sockets:
   1. `gemini-3.5-flash-lite` (`ThinkingLevel.minimal`)
   2. `gemini-helium` (`ThinkingLevel.minimal`)
   3. `gemini-3.8-flash` (`ThinkingLevel.low`)
   4. `gemini-4-hydrogen` (`ThinkingLevel.low`)
   Auth/config/TLS/validation errors (`InvalidApiKey`, `ServiceApiNotEnabled`, `UnsupportedUserLocation`, `HandshakeException`, >20 MB, `FinishReason.maxTokens`) fail fast without burning fallback quota. You can override the primary model at build time with `--dart-define=GEMINI_MODEL=<model-name>`.

> **Production Billing Recommendation:** Free-Tier daily limits apply per project and per model. Link **Blaze (pay-as-you-go)** billing in Google Cloud / AI Studio for higher throughput and production SLAs.

1. **Enable Firebase AI Logic**:
   - Run `npx -y firebase-tools@latest init ailogic`, or open Firebase Console → **AI → AI Logic** (or **Build → AI Logic**) and select **Gemini Developer API**.
2. **Verify & Restrict the API Key in Google Cloud Console**:
   - Open [Google Cloud Console → APIs & Services → Library](https://console.cloud.google.com/apis/library) for your Firebase project (`seattap-8a264`).
   - Confirm **Firebase AI Logic API** / **Vertex AI in Firebase API** (`firebasevertexai.googleapis.com`) and **Generative Language API** are **Enabled**.
   - Restrict the Android API key under **Credentials** to package `com.utm.seattap` and your debug/release SHA-1 fingerprints, and allow **Firebase AI Logic API**, **Generative Language API**, **Firebase Installations API**, and **Identity Toolkit API**.
3. **App Check (Opt-In via `--dart-define`)**:
   - `FirebaseAppCheck.instance.activate(...)` is gated behind `--dart-define=ENABLE_APP_CHECK=true` so sideloaded debug-signed release APKs never throw inside `firebase_ai`'s `getToken()` call before inference.
   - For Play Store releases, configure **Play Integrity** and build with `--dart-define=ENABLE_APP_CHECK=true`.
   - For debug/emulator builds with App Check enabled, register the debug token printed in Logcat under **App Check → Apps → ⋮ → Manage debug tokens**.

### 2.3 In-App Notifications & Audio Cues

- `notifications` documents are created automatically on every exam import (`type: "schedule_import"`, `targetRole: "all"`, `readBy: []`, `createdAt: serverTimestamp()`).
- Pagination streams the latest **20** notifications ordered by `createdAt desc` and loads older pages with `where('createdAt', isLessThan: <oldest>)` using Firestore's automatic single-field index.
- In-app sound cues play once per incoming snapshot batch (toggleable in **Settings → Sound effects**). Exam Officers skip per-exam hall chat listeners to avoid opening dozens of idle subcollection streams after full-timetable import.

---

## 3. Firebase Authentication & `users/{uid}` Supporting Accounts

SeatTap has no self sign-up. Delete any old placeholder accounts/documents from earlier sprints, then create the accounts below in **Authentication → Users → Add user** (sign in once via Google for Google-only accounts), copy each generated **User UID**, and create matching documents in Firestore collection `users`.

### 3.1 Authentication Users

- **2 Exam Officer Accounts** *(do not need to appear in the timetable)*
- **6 Invigilator Accounts** *(every name matches an actual lecturer in the Semester I, 2026/2027 PDF timetable)*

| Alias | Email | Password | Role | Timetable Presence / Demo Purpose |
|---|---|---|---|---|
| `<eo1-uid>` | `nurul.huda.eo@graduate.utm.my` | `SeatTap123!` | `examOfficer` | **Primary Exam Officer** (not in timetable) — imports PDF, views Dashboard (`Today`, `Current`, `Invigilators`) & all exams |
| `<eo2-uid>` | `hafiz.rahman.eo@graduate.utm.my` | `SeatTap123!` | `examOfficer` | **Secondary Exam Officer** (not in timetable) — backup officer account for verifying multi-officer access & re-login persistence |
| `<inv-lizawati-uid>` | `lizawati@graduate.utm.my` | `SeatTap123!` | `invigilator` | **Primary Invigilator** — `SECJ1023` (`DK 8`, co-invigilates with Norizam), `SECJ1023 LAB *01` (`MPK 2`), `SCSR2043` (`KTDI`) *(note: on PDF Page 4, cross-listed `SCSE3203/SECJ3303` `DK 2` Sec `02,03` lists `Dr. Nor Azizah binti Sa'adon (P)` while `DK 3` Sec `01,04` lists `Mr. Norizam bin Katmon`)* |
| `<inv-norizam-uid>` | `norizam@graduate.utm.my` | `SeatTap123!` | `invigilator` | **Co-Invigilator** — shares `SECJ1023` (`DK 8`) with `Ms. Lizawati` for 2-user live Chat, avatars, 5-min bubble grouping & unread badges; also `SECJ1023 LAB *02` (`MPK 4`) & cross-listed `SCSE3203/SECJ3303` (`DK 3`, Sec `01,04`) |
| `<inv-jumail-uid>` | `jumail@graduate.utm.my` | `SeatTap123!` | `invigilator` | **Invigilator** — `SECJ3623 Mobile Application Programming` (`DK 8`), `SECJ1013 LAB *05` (`MPK 7`), `SECJ1013` (`DK 2`, Sec `02,05`) |
| `<inv-fazliaty-uid>` | `fazliaty@graduate.utm.my` | `SeatTap123!` | `invigilator` | **Invigilator** — `SECV2213` (`BK 4`, small 2×2 classroom for rapid **Hall Full** demo), `SECJ2013` (`BK 1-6`), `SECV2113 *08` (`DK 3`) |
| `<inv-chan-uid>` | `chanwenghowe@graduate.utm.my` | `SeatTap123!` | `invigilator` | **Single-Session Invigilator** — appears only once in the timetable (`SECB3103 Bioinformatics II`, `DK 8`), `phone: ""` to test `Not set` on Profile, Completed-only empty Home states |
| `<inv-sharin-uid>` | `sharinhazlin@graduate.utm.my` | *(Google Sign-In only)* | `invigilator` | **Google-Only Invigilator** — tests **Settings → Change password → "No password set"** dialog & cross-listed `SECI2143 and SECI1143` (`BK 1`) |
| *(No Firestore doc)* | `unregistered@graduate.utm.my` | *(Google Sign-In)* | — | Tests **Account not registered (IT Contact)** screen |
| *(External Gmail)* | `outsider@gmail.com` | *(Google Sign-In)* | — | Tests **Access denied** (`@graduate.utm.my` domain guard) |

### 3.2 Firestore `users/{uid}` Documents

Create each document in `users` using the exact Auth UID as the Document ID. Include `officialName` matching the clean lecturer name from the timetable (without `*` or `(P)`).

| Document ID | `email` | `displayName` | `officialName` | `role` | `staffId` | `phone` | `photoUrl` |
|---|---|---|---|---|---|---|---|
| `<eo1-uid>` | `nurul.huda.eo@graduate.utm.my` | `Pn. Nurul Huda binti Othman` | `Pn. Nurul Huda binti Othman` | `examOfficer` | `UTM-EO-0001` | `+60 19-774 1101` | `""` |
| `<eo2-uid>` | `hafiz.rahman.eo@graduate.utm.my` | `En. Mohd Hafiz bin Abdul Rahman` | `En. Mohd Hafiz bin Abdul Rahman` | `examOfficer` | `UTM-EO-0002` | `+60 12-751 2202` | `""` |
| `<inv-lizawati-uid>` | `lizawati@graduate.utm.my` | `Ms. Lizawati binti Mi Yusuf` | `Ms. Lizawati binti Mi Yusuf` | `invigilator` | `UTM-INV-2001` | `+60 12-710 4412` | `""` |
| `<inv-norizam-uid>` | `norizam@graduate.utm.my` | `Mr. Norizam bin Katmon` | `Mr. Norizam bin Katmon` | `invigilator` | `UTM-INV-2002` | `+60 17-728 3309` | `""` |
| `<inv-jumail-uid>` | `jumail@graduate.utm.my` | `Dr. Jumail bin Taliba` | `Dr. Jumail bin Taliba` | `invigilator` | `UTM-INV-2003` | `+60 19-755 1820` | `""` |
| `<inv-fazliaty-uid>` | `fazliaty@graduate.utm.my` | `Dr. Fazliaty Edora binti Fadzli` | `Dr. Fazliaty Edora binti Fadzli` | `invigilator` | `UTM-INV-2004` | `+60 13-790 6154` | `""` |
| `<inv-chan-uid>` | `chanwenghowe@graduate.utm.my` | `Ts. Dr. Chan Weng Howe` | `Ts. Dr. Chan Weng Howe` | `invigilator` | `UTM-INV-2005` | `""` | `""` |
| `<inv-sharin-uid>` | `sharinhazlin@graduate.utm.my` | `Dr. Sharin Hazlin binti Huspi` | `Dr. Sharin Hazlin binti Huspi` | `invigilator` | `UTM-INV-2006` | `+60 16-742 9081` | `""` |

> **Greeting & Initials Verification:** With honorific stripping enabled, `Dr. Jumail bin Taliba` greets as `"Good morning, Jumail"` (initials `JT`), `Ms. Lizawati binti Mi Yusuf` greets as `"Good morning, Lizawati"` (initials `LY`), and `Pn. Nurul Huda binti Othman` greets as `"Good morning, Nurul"` (initials `NO`).

---

## 4. Supporting Reference Collections (`venues`, `students`, `enrollments`)

Before importing the timetable PDF, seed these three reference collections. **Do NOT manually seed `courses`, `exams`, or `notifications`.**

### 4.1 `venues/{building}_{hall}`

Venue lookup automatically handles timetable spelling variations (`BK1` ↔ `BK 1`, `MPK I` ↔ `MPK 1`, and college halls with parenthetical names like `KTHO (Kolej Tun Hussein Onn)` → `KTHO`). When a matching venue document exists, `Exam.totalSeats` on Home, Exam Details, and Current Exam all hydrate from `row × column`.

| Document ID | `building` | `hall` | `type` | `row` | `column` | `aisle` | Capacity & Layout |
|---|---|---|---|---|---|---|---|
| `N24_DK 8` | `N24` | `DK 8` | `lecture_hall` | `6` | `8` | `[2, 6]` | 48 seats (3-wing lecture hall — `SECJ1023`, `SECJ3623`, `SECB3103`) |
| `N24_DK 9` | `N24` | `DK 9` | `lecture_hall` | `8` | `8` | `[2, 6]` | 64 seats (mid-hall walkway) |
| `N24_BK 1-6` | `N24` | `BK 1-6` | `lecture_hall` | `10` | `10` | `[3, 7]` | 100 seats (combined hall) |
| `N28_BK 1` | `N28` | `BK 1` | `classroom` | `5` | `4` | `2` | 20 seats (`BK1` alias resolves here automatically) |
| `N28_BK 2` | `N28` | `BK 2` | `classroom` | `5` | `4` | `2` | 20 seats |
| `N28_BK 4` | `N28` | `BK 4` | `classroom` | `2` | `2` | `1` | **4 seats** (compact room for quick live **Hall Full** demo on `SECV2213`) |
| `N28_MPK 1` | `N28` | `MPK 1` | `classroom` | `6` | `4` | `2` | 24 seats (`MPK I` alias resolves here automatically) |
| `N28_MPK 2` | `N28` | `MPK 2` | `classroom` | `6` | `4` | `2` | 24 seats (`SECJ1023 LAB *01`) |
| `N28_MPK 4` | `N28` | `MPK 4` | `classroom` | `6` | `4` | `2` | 24 seats (`SECJ1023 LAB *02`) |
| `N28_MPK 5` | `N28` | `MPK 5` | `classroom` | `6` | `4` | `2` | 24 seats |
| `N28_MPK 6` | `N28` | `MPK 6` | `classroom` | `6` | `4` | `2` | 24 seats |
| `N28_MPK 7` | `N28` | `MPK 7` | `classroom` | `6` | `5` | `2` | 30 seats (`SECJ1013 LAB *05`) |
| `N28_MPK 8` | `N28` | `MPK 8` | `classroom` | `6` | `5` | `2` | 30 seats |
| `N28_MPK 10` | `N28` | `MPK 10` | `classroom` | `6` | `6` | `3` | 36 seats |
| `N28_ACADEMIC OFFICE, Level 3` | `N28` | `ACADEMIC OFFICE, Level 3` | `classroom` | `1` | `2` | `1` | 2 seats (special single-student exam `SECI1113`) |
| `L50_DK 1` | `L50` | `DK 1` | `lecture_hall` | `8` | `8` | `[2, 6]` | 64 seats |
| `L50_DK 2` | `L50` | `DK 2` | `lecture_hall` | `8` | `8` | `[2, 6]` | 64 seats (`SCSE3203/SECJ3303` Sec `02,03`) |
| `L50_DK 3` | `L50` | `DK 3` | `lecture_hall` | `8` | `8` | `[2, 6]` | 64 seats (`SCSE3203/SECJ3303` Sec `01,04` & `SECV2113 *08`) |
| `P19_DK 4` | `P19` | `DK 4` | `lecture_hall` | `8` | `8` | `[2, 6]` | 64 seats |
| `P19_DK 5` | `P19` | `DK 5` | `lecture_hall` | `8` | `8` | `[2, 6]` | 64 seats |
| `P19_DK 6` | `P19` | `DK 6` | `lecture_hall` | `8` | `8` | `[2, 6]` | 64 seats |
| `L01_KTHO` | `L01` | `KTHO` | `lecture_hall` | `10` | `10` | `[3, 7]` | 100 seats (Kolej Tun Hussein Onn) |
| `K27_KTR` | `K27` | `KTR` | `lecture_hall` | `10` | `10` | `[3, 7]` | 100 seats (Kolej Tun Razak) |
| `H01_KTF` | `H01` | `KTF` | `lecture_hall` | `10` | `10` | `[3, 7]` | 100 seats (Kolej Tun Fatimah, Blok H01) |
| `K01_KTF` | `K01` | `KTF` | `lecture_hall` | `10` | `10` | `[3, 7]` | 100 seats (Kolej Tun Fatimah, Block K01) |
| `M01_KTDI` | `M01` | `KTDI` | `lecture_hall` | `10` | `10` | `[3, 7]` | 100 seats (Kolej Tun Dr. Ismail — `SCSR2043`) |
| `G01_KRP` | `G01` | `KRP` | `lecture_hall` | `10` | `10` | `[3, 7]` | 100 seats (Kolej Rahman Putra) |
| `T04_DK PRZS` | `T04` | `DK PRZS` | `lecture_hall` | `12` | `12` | `[3, 9]` | 144 seats (Perpustakaan Raja Zarith Sofiah) |
| `FKT` | `""` | `FKT` | `classroom` | `5` | `4` | `2` | 20 seats (`SECP1013`, no block code) |

### 4.2 `students/{matric_id}`

Document ID must equal `matric_id` (and the NDEF Text or URI payload written onto Type 2 `NTAG215` NFC cards).

| Document ID | `matric_id` | `name` | `phone_no` | Demo Flow Role |
|---|---|---|---|---|
| `A23CS0001` | `A23CS0001` | `Nur Aisyah binti Mohd Salleh` | `+60 12-710 0001` | `SECJ1023` (Sec `01`), `SCSE3203` (Sec `02` — primary cross-listed code) |
| `A23CS0002` | `A23CS0002` | `Muhammad Danial bin Roslan` | `+60 17-710 0002` | `SECJ1023` (Sec `01`), `SCSE3203` (Sec `02` — complete 100% green Sec `02`) |
| `A23CS0003` | `A23CS0003` | `Chong Wei Ming` | `+60 16-710 0003` | `SECJ1023` (Sec `01`), `SECJ3303` (Sec `03` — secondary cross-listed code) |
| `A23CS0004` | `A23CS0004` | `Priya a/p Subramaniam` | `017-892 3104` | `SECJ1023` (Sec `02` — tests local `01x` → `601x` WhatsApp normalization), `SECJ3303` (Sec `03`) |
| `A23CS0005` | `A23CS0005` | `Adam Harith bin Ismail` | `+60 19-710 0005` | `SECJ1023` (Sec `02`), `SECJ3303` (Sec `01` — **Stage 2 Wrong Section** inside `DK 2` hosting `02,03`) |
| `A23CS0006` | `A23CS0006` | `Tan Jia Yi` | `""` *(empty)* | `SECJ1023` (Sec `02` — tests missing phone number SnackBar), `SECV2213` |
| `A23CS0007` | `A23CS0007` | `Hafizuddin bin Zulkifli` | `+60 13-710 0007` | `SECJ3623` (Sec `01`, `ALL`), `SECV2213` (fill `BK 4`) |
| `A23CS0008` | `A23CS0008` | `Lim Mei Shan` | `+60 14-710 0008` | `SECJ3623` (Sec `01`, `ALL`), `SECV2213` (fill `BK 4`) |
| `A23CS0009` | `A23CS0009` | `Kavinesh a/l Ganesan` | `+60 18-710 0009` | `SECJ3623` (Sec `02`, `ALL`), `SECV2213` (fill `BK 4`) |
| `A23CS0010` | `A23CS0010` | `Farah Diyanah binti Azhar` | `+60 11-2340 0010` | `SECV2213` (4th seat — fills `N28_BK 4` to 4/4) |
| `A23CS0011` | `A23CS0011` | `Syafiqah binti Kamarudin` | `+60 12-720 0011` | `SECV2213` (5th student — **Hall Full** trigger in `BK 4`!), `SECI2143` (Sec `01`) |
| `A23CS0012` | `A23CS0012` | `Lee Zhe Hao` | `+60 16-720 0012` | `SECI1143` (Sec `02` — cross-listed secondary code for `SECI2143 and SECI1143`), `SECB3103` |
| `A23CS0013` | `A23CS0013` | `Siti Sarah binti Hassan` | `+60 19-720 0013` | `SECB3103` (Sec `01`), **Stage 1 Wrong Course** when scanned in `SECJ1023` or `SECJ3623` |
| `A23CS0014` | `A23CS0014` | `Wong Kai Jie` | `+60 17-720 0014` | `SCSR2043` (Sec `01`), `SECJ1023` (Sec `01` — starred LAB `*01` → `01`) |
| `A23CS0015` | `A23CS0015` | `Devinda Weerasinghe Dolapihillege` | `+60 14-720 0015` | `SECI1113` (named single-student section `1. DEVINDA WEERASINGHE DOLAPIHILLEGE`) |

> **NTAG215 NFC Card Tip:** Write an NDEF **Text** record (e.g., `A23CS0001`) or **URI** record (`https://seattap.utm.my/checkin?matric_id=A23CS0001`) onto a Type 2 `NTAG215` tag.

### 4.3 `enrollments/{matric_id}_{code}`

| Document ID | `matric_id` | `code` | `section` |
|---|---|---|---|
| `A23CS0001_SECJ1023` | `A23CS0001` | `SECJ1023` | `01` |
| `A23CS0002_SECJ1023` | `A23CS0002` | `SECJ1023` | `01` |
| `A23CS0003_SECJ1023` | `A23CS0003` | `SECJ1023` | `01` |
| `A23CS0014_SECJ1023` | `A23CS0014` | `SECJ1023` | `01` |
| `A23CS0004_SECJ1023` | `A23CS0004` | `SECJ1023` | `02` |
| `A23CS0005_SECJ1023` | `A23CS0005` | `SECJ1023` | `02` |
| `A23CS0006_SECJ1023` | `A23CS0006` | `SECJ1023` | `02` |
| `A23CS0001_SCSE3203` | `A23CS0001` | `SCSE3203` | `02` |
| `A23CS0002_SCSE3203` | `A23CS0002` | `SCSE3203` | `02` |
| `A23CS0003_SECJ3303` | `A23CS0003` | `SECJ3303` | `03` |
| `A23CS0004_SECJ3303` | `A23CS0004` | `SECJ3303` | `03` |
| `A23CS0005_SECJ3303` | `A23CS0005` | `SECJ3303` | `01` |
| `A23CS0007_SECJ3623` | `A23CS0007` | `SECJ3623` | `01` |
| `A23CS0008_SECJ3623` | `A23CS0008` | `SECJ3623` | `01` |
| `A23CS0009_SECJ3623` | `A23CS0009` | `SECJ3623` | `02` |
| `A23CS0006_SECV2213` | `A23CS0006` | `SECV2213` | `01` |
| `A23CS0007_SECV2213` | `A23CS0007` | `SECV2213` | `01` |
| `A23CS0008_SECV2213` | `A23CS0008` | `SECV2213` | `01` |
| `A23CS0009_SECV2213` | `A23CS0009` | `SECV2213` | `01` |
| `A23CS0010_SECV2213` | `A23CS0010` | `SECV2213` | `01` |
| `A23CS0011_SECV2213` | `A23CS0011` | `SECV2213` | `01` |
| `A23CS0011_SECI2143` | `A23CS0011` | `SECI2143` | `01` |
| `A23CS0012_SECI1143` | `A23CS0012` | `SECI1143` | `02` |
| `A23CS0012_SECB3103` | `A23CS0012` | `SECB3103` | `01` |
| `A23CS0013_SECB3103` | `A23CS0013` | `SECB3103` | `01` |
| `A23CS0014_SCSR2043` | `A23CS0014` | `SCSR2043` | `01` |
| `A23CS0015_SECI1113` | `A23CS0015` | `SECI1113` | `1. DEVINDA WEERASINGHE DOLAPIHILLEGE` |

---

## 5. Importing the Actual Timetable & Activating Live Today Sessions

1. Sign in as **Exam Officer** (`nurul.huda.eo@graduate.utm.my` / `SeatTap123!`).
2. Open the **Exams** tab and tap the coral **Upload FAB** in the bottom-right corner.
3. Pick `THE_UNDERGRADUATE_FINAL_EXAMINATION_TIMETABLE_SEMESTER_I,20262027 (6).pdf`.
4. Review the paginated **Import Preview** (cross-listed courses display as `SECI2143 / SECI1143`, `SCSE3203 / SECJ3303`, `SCSR1033 / SECR1033`; named student section `1. DEVINDA WEERASINGHE DOLAPIHILLEGE` renders without a redundant `"Section "` prefix; duplicate `(P)` chief markers are stripped and deduplicated).
5. Tap **Confirm**. This creates all `exams` docs, upserts all `courses` docs, links matching `users` UIDs/`staffId`/`officialName` tokens into `invigilatorIds`, and writes a `schedule_import` notification.
6. **To demo `Current`, `Completed`, and `Upcoming` flows on today's real clock** *(without changing your Android OS clock, which breaks TLS & Google Sign-In)*, edit `startTime`/`startAt` and `endTime`/`endAt` in Firestore Console for these 4 imported sessions only:
   - **Current #1 (Lecture Hall, 2-Invigilator Chat & `ALL` Sections):** `SECJ1023` (`N24 · DK 8`, `Ms. Lizawati` + `Mr. Norizam`) → set `startTime` to 30 mins ago, `endTime` to 2 hours from now.
   - **Current #2 (Cross-Listed Multi-Section & Stage 2 Check):** `SCSE3203 / SECJ3303` (`L50 · DK 2`, Sec `02, 03`) → set `startTime` to 15 mins ago, `endTime` to 2 hours from now. Because PDF Page 4 lists `Dr. Nor Azizah binti Sa'adon (P)` on `DK 2` (`02, 03`), either add `Ms. Lizawati binti Mi Yusuf` (and/or `<inv-lizawati-uid>`) to that doc's `invigilators`/`invigilatorIds` in Console when demoing as `lizawati@graduate.utm.my`, or demo `L50 · DK 3` (Sec `01, 04`) directly under `norizam@graduate.utm.my`.
   - **Current #3 (Hall Full Demo, 4 Seats):** `SECV2213` (`N28 · BK 4`, `Dr. Fazliaty`) → set `startTime` to 10 mins ago, `endTime` to 2 hours from now.
   - **Completed Today (Single-Session Empty Home States):** `SECB3103` (`N24 · DK 8`, `Ts. Dr. Chan Weng Howe`) → set `startTime` to earlier today (e.g., 8:00 AM), `endTime` to 10:00 AM today.
   - Leave all remaining imported sessions on their real **2027** dates so **Upcoming exams**, multi-day headers, `View All`, and top-sheet date/venue filters work automatically.

---

## 6. Screen-by-Screen Demo Matrix

| # | Screen / Flow | Account / Action / Input | Expected Result |
|---|---|---|---|
| 1 | **Splash, Welcome & Onboarding** | Fresh install → Splash → `Next` / `Skip` / `Get Started` | Transitions cleanly to **Sign In** and persists onboarding state. |
| 2 | **Email Sign-In (Error & Success)** | Wrong password → then `lizawati@graduate.utm.my` / `SeatTap123!` | Inline error on invalid password; signs in to **Invigilator Home** (`Good ..., Lizawati`). |
| 3 | **Forgot Password & Reset Sent** | `Forgot password?` → `lizawati@graduate.utm.my` → `Submit` | Sends reset email and shows **Check your email** with close (`×`). |
| 4 | **Access Denied** | Google Sign-In → `outsider@gmail.com` | Shows **Access denied** (`@graduate.utm.my` only). |
| 5 | **Account Not Registered** | Google Sign-In → `unregistered@graduate.utm.my` | Shows **Account not registered** with `itsupport@utm.my` copy button. |
| 6 | **Google Sign-In Failed** | Google Sign-In offline / interrupted | Shows **Google sign-in failed**. |
| 7 | **Invigilator Home (Populated)** | `lizawati@graduate.utm.my` | Greeting skips `Ms.`; shows `Current` cards (`SECJ1023`, plus `SCSE3203 / SECJ3303` if assigned in Console per Section 5) with traffic-light bars + upcoming sessions. |
| 8 | **Invigilator Home (Completed-Only)** | `chanwenghowe@graduate.utm.my` | Greeting skips `Ts. Dr.`; shows `No exam in progress` & `No upcoming exams`; `SECB3103` appears under `Today` on **Exams**; Profile phone shows `Not set`. |
| 9 | **Exams (Search, Filter Top Sheet & Pagination)** | `nurul.huda.eo@graduate.utm.my` → **Exams** | Search by code/name/venue/section; top-sheet filter chips (Status, Date, Venue, Sort) with live `Apply (N)` and 20-item pagination. |
| 10 | **Exam Officer Dashboard** | `nurul.huda.eo@graduate.utm.my` (also verifiable with `hafiz.rahman.eo@graduate.utm.my`) | Live `Today`, `Current`, and deduplicated `Invigilators` counts + capped preview list. |
| 11 | **Notifications & Badges** | Bell icon after importing PDF | Unread coral dot appears; `Mark all read` clears dot; cursor pagination (20/page). |
| 12 | **Exam Details** | Open `SCSE3203 / SECJ3303`, `SECB3103`, or `SECI1113` | Displays cross-listed codes (`SCSE3203 / SECJ3303`), deduplicated invigilator count, `RadialChartShape`, and overflow menu for invigilators. |
| 13 | **Current Exam — Lecture Hall (`DK 8`) & Classroom (`BK 4`)** | Open `SECJ1023` (`DK 8`) & `SECV2213` (`BK 4`) | Auto-fitted seat map with in-map `LECTERN · FRONT STAGE` / `WHITEBOARD · INVIGILATOR DESK`, pill search bar, `⋮` → **View Map Legend**. |
| 14 | **Ticket Info & Seat Location Modal** | Check in `A23CS0001` → single-tap holographic pass | Displays `SCSE3203 / SECJ3303` (for cross-listed) and pops in read-only Seat Location dialog with coral highlight box. |
| 15 | **Two-Stage NFC Check-In & Cross-Listed Support** | On `SCSE3203 / SECJ3303` (`DK 2`, Sec `02, 03`), scan `A23CS0001` (`SCSE3203` Sec `02`), `A23CS0003` (`SECJ3303` Sec `03`), `A23CS0005` (`SECJ3303` Sec `01`), `A23CS0013` (`SECB3103`) | `A23CS0001` & `A23CS0003` succeed (both cross-listed codes); `A23CS0005` → Stage 2 **Info Mismatched**; `A23CS0013` → Stage 1 **Info Mismatched**. |
| 16 | **Hall Full (4/4 Seats)** | As `fazliaty@graduate.utm.my` on `SECV2213` (`BK 4`, 2×2), check in `A23CS0006`–`A23CS0010`, then `A23CS0011` | `A23CS0011` triggers **No Seats Available** (`All seats in BK 4 are currently occupied.`). |
| 17 | **Verify, Swap, Move, Remove & Check Out** | Inside `SECJ1023` (`DK 8`), tap seats and use `Verify`, `Swap`, `Remove`, and `Check Out` | Covers **Info Matched**, **Info Mismatched**, **Student Not Found**, **Move Student?**, **Swap Seats?**, **Student Removed**, **Check Out Successful**, **Already Checked Out**. |
| 18 | **Manual Seat Allocation Plan** | `⋮` → **Allocate Seats Manually** → assign seats, toggle **Settings → Random seat assignment = OFF**, scan student | Follows manual `seat_plans` assignment without altering live attendance while planning. |
| 19 | **Attendance & 100% Green Section** | On `SCSE3203 / SECJ3303`, check in `A23CS0001` & `A23CS0002` (all of Sec `02`), leave `A23CS0003` & `A23CS0004` absent (Sec `03`) | Sec `02` ring turns green (`100%`), Sec `03` ring turns red (`0%`), overall yellow (`50%`). |
| 20 | **Absentees & WhatsApp Outreach** | `SECJ1023` → **View Absentees** | Tests `A23CS0004` (`017-892 3104` → `60178923104`), `A23CS0006` (missing phone SnackBar), and `A23CS0001` (`+60`). |
| 21 | **2-Invigilator Live Chat** | `lizawati@graduate.utm.my` & `norizam@graduate.utm.my` in `SECJ1023` (`DK 8`) | Both can send text, images, and files; demonstrates grouped avatars, day dividers, zoomable viewer, downloads, and unread chat dot. |
| 22 | **Google-Only Account (`No password set`)** | Sign in with Google as `sharinhazlin@graduate.utm.my` → **Settings → Change password** | Displays **No password set** dialog. |
| 23 | **Landscape Read-Only Seat Map** | Rotate device on **Current Exam** or **Allocate Seats** | Shows centered read-only seat map with zoom & recenter only (taps disabled, no top/bottom bars). |
| 24 | **Live Persistence Across Re-Logins** | Mutate attendance / seat plan / chat / profile → Sign out → Sign in again | All changes persist directly in live Cloud Firestore. |
