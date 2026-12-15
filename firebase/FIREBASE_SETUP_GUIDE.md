# SeatTap — Firebase Console Setup & Complete Mock Data Guide

This guide covers registering Firebase services for SeatTap and populating a **comprehensive mock dataset** in Cloud Firestore so you can demonstrate and test **every app screen, state, and edge case end-to-end** across both **Invigilator** and **Exam Officer** roles without missing any screen.

---

## 1. Register the Android App & Download `google-services.json`
1. In the [Firebase Console](https://console.firebase.google.com/), open your project and go to **Project Settings → General → Your apps → Add app → Android**.
2. Set **Android package name** to:
   ```text
   com.utm.seattap
   ```
3. Enter your **Debug signing certificate fingerprints** (required for Google Sign-In):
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
   - Open **Engage → In-App Messaging** and create a campaign targeting the event `exam_session_opened` (triggered automatically when an invigilator opens **Manage Current Exam**).

---

## 3. Firebase Authentication & `users/{uid}` Mock Accounts

SeatTap has no self sign-up. Create the staff accounts below in **Authentication → Users → Add user** (or sign in once via Google for Google-only accounts), copy each generated **User UID**, and create matching documents in Firestore collection `users`.

### 3.1 Authentication Users

| Alias in This Guide | Email | Password | Expected Role / Flow Covered |
|---|---|---|---|
| `<invigilator1-uid>` | `ahmad@graduate.utm.my` | `SeatTap123!` | **Primary Invigilator** — Populated Home (Classroom, Lecture Hall, Hall Full, 4 Upcoming exams), Manage Exam, Attendance, Absentees, Chat, Profile, Change Password |
| `<invigilator2-uid>` | `joanne@graduate.utm.my` | `SeatTap123!` | **Co-Invigilator** — Tests chat member avatars, 5-minute bubble grouping, and unique daily invigilator counts |
| `<invigilator-empty-uid>` | `newinvigilator@graduate.utm.my` | `SeatTap123!` | **Unassigned Invigilator** — Tests empty states (`No exam in progress`, `No upcoming exams`, `No exams scheduled`) |
| `<googleonly-uid>` | `googleonly@graduate.utm.my` | *(Google Sign-In only)* | **Google-Only Staff** — Tests **Settings → Change password → "No password set"** dialog |
| `<examofficer-uid>` | `examofficer@graduate.utm.my` | `SeatTap123!` | **Exam Officer** — Dashboard (`Today's exams`, `Current`, `Invigilators`), `All exams`, read-only `Exam details` |
| *(No Firestore doc)* | `unregistered@graduate.utm.my` | *(Google Sign-In)* | Tests **Account not registered (IT Contact)** screen (`itsupport@utm.my` copy button) |
| *(Any external Gmail)* | `outsider@gmail.com` | *(Google Sign-In)* | Tests **Access denied** (`@graduate.utm.my` domain guard) |

> **Important Notes:**
> - Do **not** create a `users/{uid}` document for `unregistered@graduate.utm.my` so you can demonstrate the **IT Department Contact** screen.
> - For `googleonly@graduate.utm.my`, sign in with Google once (so the Auth provider is Google-only without a password), then copy its UID into Firestore `users/{uid}`.

### 3.2 Firestore `users/{uid}` Documents

Create each document in collection `users` using the exact **Auth UID** as the Document ID:

| Document ID | `email` (`string`) | `displayName` (`string`) | `role` (`string`) | `staffId` (`string`) | `phone` (`string`) | `photoUrl` (`string`) |
|---|---|---|---|---|---|---|
| `<invigilator1-uid>` | `ahmad@graduate.utm.my` | `Dr. Ahmad Faiz` | `invigilator` | `UTM-INV-1042` | `+60 12-345 6789` | `""` *(or valid HTTPS avatar URL)* |
| `<invigilator2-uid>` | `joanne@graduate.utm.my` | `Ms. Joanne Tan` | `invigilator` | `UTM-INV-1088` | `+60 17-220 4411` | `""` *(or valid HTTPS avatar URL)* |
| `<invigilator-empty-uid>` | `newinvigilator@graduate.utm.my` | `Mr. Daniel Wong` | `invigilator` | `UTM-INV-1099` | `""` *(tests `Not set` on Profile)* | `""` |
| `<googleonly-uid>` | `googleonly@graduate.utm.my` | `Dr. Nurul Aina` | `invigilator` | `UTM-INV-1105` | `+60 13-555 2048` | `""` |
| `<examofficer-uid>` | `examofficer@graduate.utm.my` | `Siti Nurhaliza` | `examOfficer` | `UTM-EO-0001` | `+60 19-876 5432` | `""` |

---

## 4. Reference Collections (`courses`, `venues`, `students`, `enrollments`)

### 4.1 `courses/{code}`

| Document ID | `code` (`string`) | `name` (`string`) | Demo Role |
|---|---|---|---|
| `SECJ3033` | `SECJ3033` | `Mobile Application Programming` | **Current Exam 1** (Classroom, rich attendance, absentees, & populated chat) |
| `SECR2043` | `SECR2043` | `Operating Systems` | **Current Exam 2** (Lecture Hall custom zoom, 100% green section, empty chat, Stage 1 mismatch) |
| `SECP1513` | `SECP1513` | `Technology & Information Systems Lab` | **Current Exam 3** (`Seminar 1`, 2/2 seats — triggers **No Seats Available / Hall Full** in 1 scan) |
| `SCSD1513` | `SCSD1513` | `Technology and Information System` | **Completed Exam Today** (read-only incremental radial chart at 75%) |
| `SECV2113` | `SECV2113` | `Human Computer Interaction` | **Upcoming Exam 1** (Tomorrow 9:00 AM) |
| `SECI1013` | `SECI1013` | `Discrete Structure` | **Upcoming Exam 2** (Tomorrow 2:30 PM) |
| `SECD2523` | `SECD2523` | `Database` | **Upcoming Exam 3** (3 days from now, 9:00 AM — tests multi-day date header) |
| `SECJ2203` | `SECJ2203` | `Software Engineering` | **Upcoming Exam 4** (3 days from now, 2:30 PM — triggers `upcomingPreviewLimit = 3` + `View All`) |

### 4.2 `venues/{building}_{hall}`

The `type` field (`"classroom"` or `"lecture_hall"`) controls the `seatchart` cinema-chair layout, auto-fit scaling, custom zoom, and offline fallback grid.

| Document ID | `building` (`string`) | `hall` (`string`) | `type` (`string`) | `row` (`number`) | `column` (`number`) | `aisle` (`number` or `array<number>`) | Capacity & Layout |
|---|---|---|---|---|---|---|---|
| `N28A_Exam Hall A` | `N28A` | `Exam Hall A` | `classroom` | `6` | `4` | `2` | 24 seats (`A1`–`F4`, 1 center aisle, flat whiteboard bar) |
| `N28A_DK 1` | `N28A` | `DK 1` | `lecture_hall` | `8` | `8` | `[2, 6]` | 64 seats (`A1`–`H8`, 3-wing aisles, curved lectern arc, mid-hall walkway, auto-fitted with custom zoom) |
| `N28A_MPK 1` | `N28A` | `MPK 1` | `classroom` | `5` | `4` | `2` | 20 seats (`A1`–`E4`, upcoming exams) |
| `N28A_Seminar 1` | `N28A` | `Seminar 1` | `classroom` | `1` | `2` | `1` | 2 seats (`A1`–`A2`, **Hall Full** demo) |

### 4.3 `students/{matric_id}`

Document ID must match `matric_id` (and the NDEF Text or URI payload written to Type 2 `NTAG215` NFC cards).

| Document ID | `matric_id` (`string`) | `name` (`string`) | `phone_no` (`string`) | Demo Flow Role |
|---|---|---|---|---|
| `2210104` | `2210104` | `Farah Nabila` | `+60 12-310 1104` | `SECJ3033` (Sec 01) — Checked-in & **Verified** (`A1`); also `SECP1513` (`A1`) |
| `2210482` | `2210482` | `Aina Sofea` | `+60 12-310 1482` | `SECJ3033` (Sec 01) — Checked-in, **Pending** (`B2`) — Verify Match, Duplicate Check-In, Check-Out, Swap; also `SECP1513` (`A2`) |
| `2210915` | `2210915` | `Daniel Lim` | `+60 12-310 1915` | `SECJ3033` (Sec 01) — Checked-in (`B3`) — Swap partner & Verify Mismatch test |
| `2210508` | `2210508` | `Siti Hajar` | `+60 17-410 1508` | `SECJ3033` (Sec 02) — Pre-**Checked Out** & Verified (`C1`) — tests Already Checked Out |
| `2210611` | `2210611` | `Kevin Wong` | `+60 17-410 1611` | `SECJ3033` (Sec 02) — Checked-in (`C3`) |
| `2210843` | `2210843` | `Chloe Teo` | `+60 19-510 1843` | `SECJ3033` (Sec 03) — Checked-in (`E1`) — Remove Student test |
| `2210118` | `2210118` | `Nadia Azman` | `+60 12-345 6781` | `SECJ3033` (Sec 01) — **Absentee** (Take Attendance → Holographic Ticket, Check-Out/Verify Not Found, WhatsApp `+60`); also `SECP1513` (**Hall Full** trigger) |
| `2210409` | `2210409` | `Jason Lim` | `017-892 3104` | `SECJ3033` (Sec 02) — **Absentee** (tests local `01x` → `601x` WhatsApp normalization) |
| `2210527` | `2210527` | `Aisyah Karim` | `+60 19-410 8823` | `SECJ3033` (Sec 02) — **Absentee** |
| `2210684` | `2210684` | `Vikram Rao` | `+60 16-773 2095` | `SECJ3033` (Sec 03) — **Absentee** |
| `2210790` | `2210790` | `Rachel Ong` | `""` *(empty)* | `SECJ3033` (Sec 03) — **Absentee** (tests missing phone number SnackBar) |
| `2210999` | `2210999` | `Syafiq Kamarul` | `+60 14-220 9999` | `SECJ3033` (Sec `09`) — **Stage 2 Wrong Section** test (`Info Mismatched`) |
| `2210001` | `2210001` | `Melissa Khoo` | `+60 12-900 0001` | `SECR2043` (Sec `01`) — Checked-in & Verified (`B3`) in `DK 1`; **Stage 1 Wrong Course** on `SECJ3033` |
| `2210002` | `2210002` | `Imran Hakim` | `+60 13-400 0002` | `SECR2043` (Sec `01`) — Checked-in (`E5`) in `DK 1` (completes 100% present green Section `01`) |
| `2210003` | `2210003` | `Nurul Huda` | `+60 11-500 0003` | `SECR2043` (Sec `02`) — Lecture Hall (`DK 1`) **Absentee** |

> **NTAG215 NFC Card Tip:** To test physical NFC scanning, write an NDEF **Text** record (e.g., `2210118`) or **URI** record (`https://seattap.utm.my/checkin?matric_id=2210118`) onto a Type 2 `NTAG215` tag.

### 4.4 `enrollments/{matric_id}_{code}`

| Document ID | `matric_id` (`string`) | `code` (`string`) | `section` (`string`) |
|---|---|---|---|
| `2210104_SECJ3033` | `2210104` | `SECJ3033` | `01` |
| `2210482_SECJ3033` | `2210482` | `SECJ3033` | `01` |
| `2210915_SECJ3033` | `2210915` | `SECJ3033` | `01` |
| `2210118_SECJ3033` | `2210118` | `SECJ3033` | `01` |
| `2210508_SECJ3033` | `2210508` | `SECJ3033` | `02` |
| `2210611_SECJ3033` | `2210611` | `SECJ3033` | `02` |
| `2210409_SECJ3033` | `2210409` | `SECJ3033` | `02` |
| `2210527_SECJ3033` | `2210527` | `SECJ3033` | `02` |
| `2210843_SECJ3033` | `2210843` | `SECJ3033` | `03` |
| `2210684_SECJ3033` | `2210684` | `SECJ3033` | `03` |
| `2210790_SECJ3033` | `2210790` | `SECJ3033` | `03` |
| `2210999_SECJ3033` | `2210999` | `SECJ3033` | `09` |
| `2210001_SECR2043` | `2210001` | `SECR2043` | `01` |
| `2210002_SECR2043` | `2210002` | `SECR2043` | `01` |
| `2210003_SECR2043` | `2210003` | `SECR2043` | `02` |
| `2210104_SECP1513` | `2210104` | `SECP1513` | `01` |
| `2210482_SECP1513` | `2210482` | `SECP1513` | `01` |
| `2210118_SECP1513` | `2210118` | `SECP1513` | `01` |
| `2210104_SECV2113` | `2210104` | `SECV2113` | `01` |
| `2210482_SECV2113` | `2210482` | `SECV2113` | `01` |
| `2210104_SCSD1513` | `2210104` | `SCSD1513` | `01` |

---

## 5. `exams/{examId}` Documents & Subcollections

Create the following documents in collection `exams`. Adjust `startTime` and `endTime` relative to the time of your demo.

### 5.1 Today's Exams (3 Current + 1 Completed)

| Field | Type | `SECJ3033_N28A_Exam Hall A` *(Current Classroom)* | `SECR2043_N28A_DK 1` *(Current Lecture Hall)* | `SECP1513_N28A_Seminar 1` *(Current Hall Full)* | `SCSD1513_N28A_Exam Hall A` *(Completed Today)* |
|---|---|---|---|---|---|
| `code` | `string` | `SECJ3033` | `SECR2043` | `SECP1513` | `SCSD1513` |
| `courseName` | `string` | `Mobile Application Programming` | `Operating Systems` | `Technology & Information Systems Lab` | `Technology and Information System` |
| `building` | `string` | `N28A` | `N28A` | `N28A` | `N28A` |
| `hall` | `string` | `Exam Hall A` | `DK 1` | `Seminar 1` | `Exam Hall A` |
| `sections` | `array<string>` | `["01", "02", "03"]` | `["01", "02"]` | `["01"]` | `["01"]` |
| `invigilators` | `array<string>` | `["<invigilator1-uid>", "<invigilator2-uid>"]` | `["<invigilator1-uid>", "<invigilator2-uid>"]` | `["<invigilator1-uid>"]` | `["<invigilator2-uid>"]` |
| `no_of_attendees` | `number` | `6` | `2` | `2` | `18` |
| `startTime` | `timestamp` | *30 mins ago (today)* | *15 mins ago (today)* | *10 mins ago (today)* | *Today 8:00 AM (past)* |
| `endTime` | `timestamp` | *2 hours from now (today)* | *2 hours from now (today)* | *2 hours from now (today)* | *Today 10:00 AM (past)* |

### 5.2 Upcoming Exams (4 Sessions Across 2 Future Days)

Seeding 4 upcoming exams for `<invigilator1-uid>` demonstrates the 3-card preview limit + `View All` button on **Invigilator Home** and multi-day relative headers (`Today`, `Tomorrow`, and future date) on **My exams** / **All exams**.

| Field | Type | `SECV2113_N28A_MPK 1` | `SECI1013_N28A_Exam Hall A` | `SECD2523_N28A_DK 1` | `SECJ2203_N28A_MPK 1` |
|---|---|---|---|---|---|
| `code` | `string` | `SECV2113` | `SECI1013` | `SECD2523` | `SECJ2203` |
| `courseName` | `string` | `Human Computer Interaction` | `Discrete Structure` | `Database` | `Software Engineering` |
| `building` | `string` | `N28A` | `N28A` | `N28A` | `N28A` |
| `hall` | `string` | `MPK 1` | `Exam Hall A` | `DK 1` | `MPK 1` |
| `sections` | `array<string>` | `["01", "02"]` | `["01"]` | `["01", "02"]` | `["01"]` |
| `invigilators` | `array<string>` | `["<invigilator1-uid>"]` | `["<invigilator1-uid>", "<googleonly-uid>"]` | `["<invigilator1-uid>"]` | `["<invigilator1-uid>", "<invigilator2-uid>"]` |
| `no_of_attendees` | `number` | `0` | `0` | `0` | `0` |
| `startTime` | `timestamp` | *Tomorrow 9:00 AM* | *Tomorrow 2:30 PM* | *3 days from now, 9:00 AM* | *3 days from now, 2:30 PM* |
| `endTime` | `timestamp` | *Tomorrow 12:00 PM* | *Tomorrow 4:30 PM* | *3 days from now, 11:30 AM* | *3 days from now, 4:30 PM* |

### 5.3 Subcollection: `exams/SECJ3033_N28A_Exam Hall A/attendances/{matric_id}`

Pre-seeding these 6 records renders occupied, verified (`✓`), checked-out, and empty cinema chairs immediately upon opening **Manage Current Exam**:

| Document ID | `matric_id` (`string`) | `studentName` (`string`) | `section` (`string`) | `seatCode` (`string`) | `status` (`string`) | `isVerified` (`boolean`) | `checkedInAt` (`timestamp`) | `verifiedAt` (`timestamp` / `null`) | `checkedOutAt` (`timestamp` / `null`) |
|---|---|---|---|---|---|---|---|---|---|
| `2210104` | `2210104` | `Farah Nabila` | `01` | `A1` | `checkedIn` | `true` | *25 mins ago* | *15 mins ago* | `null` |
| `2210482` | `2210482` | `Aina Sofea` | `01` | `B2` | `checkedIn` | `false` | *22 mins ago* | `null` | `null` |
| `2210915` | `2210915` | `Daniel Lim` | `01` | `B3` | `checkedIn` | `false` | *20 mins ago* | `null` | `null` |
| `2210508` | `2210508` | `Siti Hajar` | `02` | `C1` | `checkedOut` | `true` | *24 mins ago* | *18 mins ago* | *5 mins ago* |
| `2210611` | `2210611` | `Kevin Wong` | `02` | `C3` | `checkedIn` | `false` | *19 mins ago* | `null` | `null` |
| `2210843` | `2210843` | `Chloe Teo` | `03` | `E1` | `checkedIn` | `false` | *17 mins ago* | `null` | `null` |

### 5.4 Subcollection: `exams/SECR2043_N28A_DK 1/attendances/{matric_id}`

Pre-seeding these 2 records populates the **Lecture Hall (`DK 1`, 8×8)** seat map and creates a **100% present** Section `01` (green radial ring + `"No absentees"` tab state) alongside an absentee in Section `02`:

| Document ID | `matric_id` (`string`) | `studentName` (`string`) | `section` (`string`) | `seatCode` (`string`) | `status` (`string`) | `isVerified` (`boolean`) | `checkedInAt` (`timestamp`) | `verifiedAt` (`timestamp` / `null`) | `checkedOutAt` (`timestamp` / `null`) |
|---|---|---|---|---|---|---|---|---|---|
| `2210001` | `2210001` | `Melissa Khoo` | `01` | `B3` | `checkedIn` | `true` | *12 mins ago* | *8 mins ago* | `null` |
| `2210002` | `2210002` | `Imran Hakim` | `01` | `E5` | `checkedIn` | `false` | *10 mins ago* | `null` | `null` |

> **Tip:** Leave `exams/SECR2043_N28A_DK 1/messages` empty so opening Chat inside `SECR2043` demonstrates the **empty chat room** state.

### 5.5 Subcollection: `exams/SECP1513_N28A_Seminar 1/attendances/{matric_id}`

Pre-seeding both seats (`A1` & `A2`) fills `N28A_Seminar 1` (capacity `2`) to 100%, allowing you to demonstrate **No Seats Available (Hall Full)** in a single scan using `2210118`:

| Document ID | `matric_id` (`string`) | `studentName` (`string`) | `section` (`string`) | `seatCode` (`string`) | `status` (`string`) | `isVerified` (`boolean`) | `checkedInAt` (`timestamp`) | `verifiedAt` (`timestamp` / `null`) | `checkedOutAt` (`timestamp` / `null`) |
|---|---|---|---|---|---|---|---|---|---|
| `2210104` | `2210104` | `Farah Nabila` | `01` | `A1` | `checkedIn` | `true` | *8 mins ago* | *5 mins ago* | `null` |
| `2210482` | `2210482` | `Aina Sofea` | `01` | `A2` | `checkedIn` | `false` | *7 mins ago* | `null` | `null` |

### 5.6 Subcollection: `exams/SECJ3033_N28A_Exam Hall A/messages/{messageId}`

Pre-seeding these 6 messages lets you immediately demonstrate **calendar day dividers** (`Yesterday` / `Today`), **WhatsApp-style member avatars**, **5-minute bubble grouping**, **full-screen zoomable + downloadable images**, and **downloadable file attachments** when signed in as `<invigilator1-uid>`:

1. **`msg_00`** *(Previous-day message — triggers the calendar day divider pill)*
   - `senderId` (`string`): `<invigilator2-uid>`
   - `senderName` (`string`): `"Ms. Joanne Tan"`
   - `type` (`string`): `"text"`
   - `text` (`string`): `"Hall A desk numbering and seating layout have been double-checked for tomorrow."`
   - `sentAt` (`timestamp`): *Yesterday 4:30 PM*
2. **`msg_01`** *(Co-invigilator group head #1 — shows avatar & name under Today divider)*
   - `senderId` (`string`): `<invigilator2-uid>`
   - `senderName` (`string`): `"Ms. Joanne Tan"`
   - `type` (`string`): `"text"`
   - `text` (`string`): `"Paper distribution is complete. Please check late arrivals at Door A."`
   - `sentAt` (`timestamp`): *22 mins ago (today)*
3. **`msg_02`** *(Co-invigilator grouped message #2 — grouped under `msg_01`, hides duplicate avatar/name)*
   - `senderId` (`string`): `<invigilator2-uid>`
   - `senderName` (`string`): `"Ms. Joanne Tan"`
   - `type` (`string`): `"text"`
   - `text` (`string`): `"Section 03 still has 2 absentees. Checking the Attendance tab now."`
   - `sentAt` (`timestamp`): *21 mins ago (today)*
4. **`msg_03`** *(Co-invigilator image attachment — tap to open full-screen zoomable viewer & download)*
   - `senderId` (`string`): `<invigilator2-uid>`
   - `senderName` (`string`): `"Ms. Joanne Tan"`
   - `type` (`string`): `"image"`
   - `text` (`string`): `""`
   - `attachmentUrl` (`string`): `"https://picsum.photos/800/600"` *(or any uploaded Firebase Storage image URL)*
   - `fileName` (`string`): `"hall_a_entrance.jpg"`
   - `fileSize` (`number`): `45200`
   - `mimeType` (`string`): `"image/jpeg"`
   - `sentAt` (`timestamp`): *20 mins ago (today)*
5. **`msg_04`** *(Co-invigilator file attachment — >5-minute gap starts a fresh group with avatar; tap to save)*
   - `senderId` (`string`): `<invigilator2-uid>`
   - `senderName` (`string`): `"Ms. Joanne Tan"`
   - `type` (`string`): `"file"`
   - `text` (`string`): `""`
   - `attachmentUrl` (`string`): `"https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf"` *(or any uploaded PDF URL)*
   - `fileName` (`string`): `"invigilation_brief.pdf"`
   - `fileSize` (`number`): `13264`
   - `mimeType` (`string`): `"application/pdf"`
   - `sentAt` (`timestamp`): *12 mins ago (today)*
6. **`msg_05`** *(Current user's sent message)*
   - `senderId` (`string`): `<invigilator1-uid>`
   - `senderName` (`string`): `"Dr. Ahmad Faiz"`
   - `type` (`string`): `"text"`
   - `text` (`string`): `"Copy that, Row B seat checks are underway."`
   - `sentAt` (`timestamp`): *8 mins ago (today)*

---

## 6. Complete Screen-by-Screen Demo Matrix

Every screen and outcome state in SeatTap is covered by the seeded data above:

| # | Screen / Flow | Account / Action / Input | Expected Result |
|---|---|---|---|
| 1 | **Splash, Welcome & Onboarding** | Fresh install → Splash → `Next` / swipe 3 slides / `Skip` / `Get Started` | Transitions smoothly from Splash → Welcome → 3-slide Onboarding → **Sign In** and persists onboarding state. |
| 2 | **Email Sign-In (Error & Success)** | Wrong password → then `ahmad@graduate.utm.my` / `SeatTap123!` | Shows inline error banner on invalid password; signs in cleanly to **Invigilator Home** on valid credentials. |
| 3 | **Forgot Password & Reset Sent** | Tap `Forgot password?` → enter `ahmad@graduate.utm.my` → `Submit` | Sends Firebase reset email and displays **Check your email** (`ResetLinkSentPage`) with top-left close (`×`). |
| 4 | **Access Denied (Google Guard)** | `Sign in with Google` → `outsider@gmail.com` | Routes to **Access denied** (`@graduate.utm.my` accounts only). |
| 5 | **Account Not Registered (IT Contact)** | `Sign in with Google` → `unregistered@graduate.utm.my` | Routes to **Account not registered** (`ItContactPage`) with one-tap `itsupport@utm.my` copy button. |
| 6 | **Google Sign-In Failed** | `Sign in with Google` while offline / interrupted verification | Routes to **Google sign-in failed** (`AuthFailedPage`). |
| 7 | **Invigilator Home (Populated)** | Signed in as `ahmad@graduate.utm.my` | Shows 3 `Current exam` cards (`SECJ3033` `6 / 24`, `SECR2043` `2 / 64`, `SECP1513` `2 / 2`) and 3 of 4 `Upcoming exams` with `View All`. |
| 8 | **Invigilator Home & My Exams (Empty)** | Signed in as `newinvigilator@graduate.utm.my` | Shows `No exam in progress`, `No upcoming exams`, and `No exams scheduled` on the **Exams** tab. |
| 9 | **My Exams / All Exams (Multi-Day)** | Tap `Exams` tab (`ahmad` vs `examofficer`) | Groups exams chronologically under `Today`, `Tomorrow`, and the future date header (`3 days from now`), with pull-to-refresh. |
| 10 | **Exam Officer Dashboard** | Signed in as `examofficer@graduate.utm.my` | Displays `Today's exams: 4`, `Current: 3`, `Invigilators: 2`, `View All`, and today's exam list. |
| 11 | **Notifications** | Tap Bell icon on Invigilator Home or Exam Officer Dashboard | Opens **Notifications** (`You're all caught up`). |
| 12 | **Exam Details (Current / Upcoming / Completed)** | Open `SECJ3033`, `SECV2113`, and `SCSD1513` from `Exams` | Loads the **Attendance** `RadialChartShape` incrementally (`0 → target` arc, count, and `% Checked In` badge). Shows `Manage Current Exam` only for ongoing exams as an Invigilator (read-only for Exam Officers and non-ongoing exams). |
| 13 | **Manage Exam — Classroom & FIAM** | Open `SECJ3033` (`Exam Hall A`) | Triggers FIAM event `exam_session_opened`, renders `Classroom` cinema-chair seat map (`A1`–`F4`), zero student names on chairs, flat Scan button. |
| 14 | **Manage Exam — Lecture Hall, Custom Zoom & Reset View** | Open `SECR2043` (`DK 1`) → pinch-zoom & pan → tap Reset View button | Auto-fits all 8 columns (`A1`–`H8`, 3-wing aisles `[2, 6]`, curved stage arc, mid-hall walkway) with **zero left/right trimming**; custom pinch-to-zoom & pan reveal the semi-opaque black **Reset View** icon in the top-right below the Lectern bar, which smoothly recenters and hides on tap. |
| 15 | **Manage Exam — Offline Fallback Grid** | Enable Airplane Mode → reopen `SECR2043` (`DK 1`) | Automatically falls back to the local cinema-chair `InteractiveViewer` grid with auto-fit scaling and the matching Smart Reveal Reset View button. |
| 16 | **Seat Search** | Tap search icon → type `Aina`, `2210482`, or `B2` | Highlights chair `B2` with an orange accent ring. |
| 17 | **Bottom Sheet (1 Occupied Seat)** | Tap `B2` (`Aina Sofea`) → drag/tap handle up → collapse → swipe down | Smoothly slides up compact sheet, expands to full student details (`Pending`), collapses, and dismisses cleanly. |
| 18 | **Move Student (Empty + Occupied Seat)** | Tap empty `B4` → inspect blue helper banner → tap `B2` → `Swap` → `Confirm` | Shows helper banner, opens Move confirmation dialog, moves student to `B4`, and shows **Swap Successful** (single-student variant). |
| 19 | **Swap Two Students** | Tap `B2` then `B3` → `Swap` → `Confirm` | Swaps `Aina Sofea` and `Daniel Lim` → plays success cue (`assets/audios/scan_success.wav`) → **Swap Successful** (two-student variant). |
| 20 | **Remove Student** | Tap `E1` (`Chloe Teo`) → `Remove` → `Confirm` | Clears seat `E1`, decrements `no_of_attendees`, shows **Student Removed**. |
| 21 | **Verify Seat (All 3 Outcomes)** | Tap `B2` → `Verify` → scan/enter `2210482` / `2210915` / `2210118` | `2210482` → **Info Matched** (`✓` badge on `B2`), `2210915` → **Info Mismatched**, `2210118` → **Student Not Found**. |
| 22 | **Select Action & Take Attendance (All 4 Outcomes)** | Scan FAB → `Take Attendance` → enter `2210118` / `2210482` / `2210001` / `2210999` | `2210118` → random empty seat + **Holographic Seat Pass** (`TicketInfoPage`); `2210482` → **Already Checked In**; `2210001` → **Info Mismatched (Stage 1)**; `2210999` → **Info Mismatched (Stage 2)**. |
| 23 | **Take Attendance — Hall Full** | Open `SECP1513_N28A_Seminar 1` → `Take Attendance` → enter `2210118` | Plays error cue and shows **No Seats Available** (`All seats in N28A · Seminar 1 are currently occupied.`). |
| 24 | **Check Out (All 3 Outcomes)** | Scan FAB → `Check Out` → enter `2210482` / `2210508` / `2210118` | `2210482` → **Check Out Successful**, `2210508` → **Already Checked Out**, `2210118` → **Student Not Found**. |
| 25 | **Attendance (Incremental Charts & 100% Green Ring)** | Open `Attendance` on `SECJ3033` and `SECR2043` | Overall `RadialChartShape` and staggered section `RadialChartText` cards load incrementally from `0`. `SECJ3033` shows 3 partial blue section rings; `SECR2043` shows a **100% green** ring for `Section 01` and a blue ring for `Section 02`. |
| 26 | **Contact Absentees (Tabs, Search, Empty & WhatsApp)** | Tap `View Absentees` on `SECJ3033` & `SECR2043` | Filter by `All` / `Section 01`–`03`, test search + `No matching absentees`, tap `Section 01` in `SECR2043` for `No absentees`, launch WhatsApp on `2210118` (`+60`) & `2210409` (`01x` → `601x`), and tap `2210790` for missing-phone SnackBar. |
| 27 | **Chat Room & Full-Screen Media Viewer** | Open `Chat` on `SECJ3033` (populated) and `SECR2043` (empty) | `SECJ3033`: shows `Yesterday` / `Today` day dividers (`msg_00` → `msg_01`), avatars on group heads (`msg_01`, `msg_04`), grouped bubbles (`msg_01` + `msg_02`), full-screen zoomable image + download to `Pictures/SeatTap` (`msg_03`), PDF download to `Downloads/SeatTap` (`msg_04`), and `Share Attachment` sheet (Gallery, Camera, Document/File). `SECR2043`: displays empty chat room state. |
| 28 | **Profile & Edit Profile** | Avatar → `Profile` → `Edit profile` | Edit display name/phone/photo, press Back before saving to verify **Discard changes?** dialog, then save changes cleanly. (Check `newinvigilator@graduate.utm.my` to verify `Not set` phone fallback.) |
| 29 | **Settings, Sound Toggle & Password Flows** | `Profile` → `Settings` | Toggle **Sound effects** (`assets/audios/scan_*.wav`), test **Change password** Step 1 (wrong current password) → Step 2 (new password validation) → **Password updated** (`PasswordUpdatedPage`), sign in as `googleonly@graduate.utm.my` to verify **No password set** dialog, and test **Sign out?** confirmation modal. |
