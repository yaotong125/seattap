# SeatTap — Firebase Console Setup & Manual Data Entry Guide

## 1. Register the Android App & Download `google-services.json`
1. In the [Firebase Console](https://console.firebase.google.com/), open your project and go to **Project Settings → General → Your apps → Add app → Android**.
2. Set **Android package name** to:
   ```
   com.utm.seattap
   ```
3. Enter your **Debug signing certificate SHA-1** (required for Google Sign-In):
   - **SHA-1:** `95:21:9E:56:3C:2C:A3:5A:58:B5:D3:F5:5E:6F:55:6B:51:22:AD:D1`
   - **SHA-256:** `BE:77:66:39:F2:1B:91:64:28:25:5E:25:12:A4:DB:58:D4:DE:AD:74:6D:8A:A5:6A:C6:81:58:F2:2A:FE:65:B8`
4. Download `google-services.json` and place it at:
   ```
   android/app/google-services.json
   ```

## 2. Enable Firebase Services
1. **Authentication → Sign-in method**:
   - Enable **Email/Password**.
   - Enable **Google** (select a support email and save).
2. **Firestore Database**:
   - Create database (Production mode) and paste the contents of [`firebase/firestore.rules`](firestore.rules) into the **Rules** tab, then click **Publish**.
3. **Storage**:
   - Enable Storage and paste the contents of [`firebase/storage.rules`](storage.rules) into the **Rules** tab, then click **Publish**.

## 3. Create Accounts & `users/{uid}` Documents
SeatTap has no self sign-up; exam officers provision accounts in Authentication and create a matching document in the `users` collection using the user's **Auth UID** as the document ID.

### Step A — Create User in Firebase Authentication
Go to **Authentication → Users → Add user**:
- Example Invigilator: `ahmad@graduate.utm.my` / temporary password (e.g. `SeatTap123`)
- Example Exam Officer: `examofficer@graduate.utm.my` / temporary password (e.g. `SeatTap123`)
- Copy each user's **User UID**.

> **Note for Google Sign-In:** When a `@graduate.utm.my` user signs in with Google for the first time, Firebase Auth links/creates their Auth entry with that email. Make sure a `users/{uid}` document exists for their UID; otherwise SeatTap routes them to the **IT Department Contact** screen.

### Step B — Create `users/{uid}` Document in Firestore
In **Firestore Database → Data → Start collection**:
- Collection ID: `users`
- Document ID: `<paste the user's Firebase Auth UID>`

| Field | Type | Invigilator Example | Exam Officer Example |
|---|---|---|---|
| `email` | `string` | `ahmad@graduate.utm.my` | `examofficer@graduate.utm.my` |
| `displayName` | `string` | `Dr. Ahmad Faiz` | `Siti Nurhaliza` |
| `role` | `string` | `invigilator` | `examOfficer` |
| `staffId` | `string` | `UTM-INV-1042` | `UTM-EO-0001` |
| `phone` | `string` | `+60 12-345 6789` | `+60 19-876 5432` |
| `photoUrl` | `string` | *(leave empty `""` or omit)* | *(leave empty `""` or omit)* |

## 4. Create Sample `exams/{examId}` Documents in Firestore
Create collection `exams` with Auto-ID documents:

| Field | Type | Ongoing Exam Example | Upcoming Exam Example |
|---|---|---|---|
| `courseCode` | `string` | `SECJ3033` | `SECR2043` |
| `courseName` | `string` | `Mobile Application Programming` | `Operating Systems` |
| `venue` | `string` | `Dewan Sultan Iskandar (DSI)` | `N28A MPK 1` |
| `startAt` | `timestamp` | *(30 mins ago today)* | *(Tomorrow 9:00 AM)* |
| `endAt` | `timestamp` | *(2 hours from now today)* | *(Tomorrow 12:00 PM)* |
| `totalSeats` | `number` | `120` | `85` |
| `checkedIn` | `number` | `94` | `0` |
| `invigilatorIds` | `array` of `string` | `["<invigilator-uid>"]` | `["<invigilator-uid>"]` |

> Exam status (`upcoming`, `ongoing`, `completed`) is calculated automatically from `startAt` and `endAt`.
