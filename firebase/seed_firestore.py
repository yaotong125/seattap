"""Seeds Firestore with the mock dataset in FIREBASE_SETUP_GUIDE.md (sections 3.2, 4 and 5).

    python firebase/seed_firestore.py            preview, writes nothing
    python firebase/seed_firestore.py --apply    write; run just before the demo, current exams last 2 hours
    python firebase/seed_firestore.py --apply --reset
                                                 also delete attendances and messages that testing
                                                 added to the three "current" mock exams

Needs `gcloud auth login` with an account that owns the project. Only the guide's own
documents are written. Accounts must already exist in Authentication; this finds their UIDs.
"""
import json
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

PROJECT = "seattap-8a264"
ROOT = f"projects/{PROJECT}/databases/(default)/documents"
API = "https://firestore.googleapis.com/v1/"
AUTH = f"https://identitytoolkit.googleapis.com/v1/projects/{PROJECT}/"
MYT = timezone(timedelta(hours=8))
APPLY, RESET = "--apply" in sys.argv, "--reset" in sys.argv

TOKEN = subprocess.run("gcloud auth print-access-token", shell=True, capture_output=True,
                       text=True, timeout=90).stdout.strip()
if not TOKEN:
    sys.exit("No gcloud token. Run: gcloud auth login")


def call(url, body=None):
    req = urllib.request.Request(
        url, data=None if body is None else json.dumps(body).encode(),
        headers={"Authorization": f"Bearer {TOKEN}", "Content-Type": "application/json",
                 "X-Goog-User-Project": PROJECT})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        sys.exit(f"HTTP {e.code}: {e.read().decode()[:500]}")


def value(v):
    if v is None:
        return {"nullValue": None}
    if isinstance(v, bool):
        return {"booleanValue": v}
    if isinstance(v, int):
        return {"integerValue": str(v)}
    if isinstance(v, datetime):
        return {"timestampValue": v.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}
    if isinstance(v, list):
        return {"arrayValue": {"values": [value(i) for i in v]}}
    return {"stringValue": v}


# --- 3.2 users -------------------------------------------------------------------------
STAFF = {  # alias: (email, displayName, role, staffId, phone)
    "inv1": ("ahmad@graduate.utm.my", "Dr. Ahmad Faiz", "invigilator", "UTM-INV-1042", "+60 12-345 6789"),
    "inv2": ("joanne@graduate.utm.my", "Ms. Joanne Tan", "invigilator", "UTM-INV-1088", "+60 17-220 4411"),
    "empty": ("newinvigilator@graduate.utm.my", "Mr. Daniel Wong", "invigilator", "UTM-INV-1099", ""),
    "google": ("googleonly@graduate.utm.my", "Dr. Nurul Aina", "invigilator", "UTM-INV-1105", "+60 13-555 2048"),
    "officer": ("examofficer@graduate.utm.my", "Siti Nurhaliza", "examOfficer", "UTM-EO-0001", "+60 19-876 5432"),
}
found = {u["email"]: u["localId"]
         for u in call(AUTH + "accounts:lookup", {"email": [s[0] for s in STAFF.values()]}).get("users", [])}
missing = [s[0] for s in STAFF.values() if s[0] not in found]
if missing:
    sys.exit("Create these accounts in Authentication first: " + ", ".join(missing))
UID = {alias: found[s[0]] for alias, s in STAFF.items()}

DOCS = {}
for alias, (email, name, role, staff_id, phone) in STAFF.items():
    DOCS[f"users/{UID[alias]}"] = {"email": email, "displayName": name, "role": role,
                                   "staffId": staff_id, "phone": phone, "photoUrl": ""}

# --- 4.1 courses -----------------------------------------------------------------------
COURSES = {
    "SECJ3033": "Mobile Application Programming",
    "SECR2043": "Operating Systems",
    "SECP1513": "Technology & Information Systems Lab",
    "SCSD1513": "Technology and Information System",
    "SECV2113": "Human Computer Interaction",
    "SECI1013": "Discrete Structure",
    "SECD2523": "Database",
    "SECJ2203": "Software Engineering",
}
for code, name in COURSES.items():
    DOCS[f"courses/{code}"] = {"code": code, "name": name}

# --- 4.2 venues ------------------------------------------------------------------------
for hall, kind, row, column, aisle in [
    ("Exam Hall A", "classroom", 6, 4, 2),
    ("DK 1", "lecture_hall", 8, 8, [2, 6]),
    ("MPK 1", "classroom", 5, 4, 2),
    ("Seminar 1", "classroom", 1, 2, 1),
]:
    DOCS[f"venues/N28A_{hall}"] = {"building": "N28A", "hall": hall, "type": kind,
                                   "row": row, "column": column, "aisle": aisle}

# --- 4.3 students ----------------------------------------------------------------------
STUDENTS = {
    "2210104": ("Farah Nabila", "+60 12-310 1104"),
    "2210482": ("Aina Sofea", "+60 12-310 1482"),
    "2210915": ("Daniel Lim", "+60 12-310 1915"),
    "2210508": ("Siti Hajar", "+60 17-410 1508"),
    "2210611": ("Kevin Wong", "+60 17-410 1611"),
    "2210843": ("Chloe Teo", "+60 19-510 1843"),
    "2210118": ("Nadia Azman", "+60 12-345 6781"),
    "2210409": ("Jason Lim", "017-892 3104"),
    "2210527": ("Aisyah Karim", "+60 19-410 8823"),
    "2210684": ("Vikram Rao", "+60 16-773 2095"),
    "2210790": ("Rachel Ong", ""),
    "2210999": ("Syafiq Kamarul", "+60 14-220 9999"),
    "2210001": ("Melissa Khoo", "+60 12-900 0001"),
    "2210002": ("Imran Hakim", "+60 13-400 0002"),
    "2210003": ("Nurul Huda", "+60 11-500 0003"),
}
for matric, (name, phone) in STUDENTS.items():
    DOCS[f"students/{matric}"] = {"matric_id": matric, "name": name, "phone_no": phone}

# --- 4.4 enrollments -------------------------------------------------------------------
ENROLLMENTS = {  # code: {section: matric ids}
    "SECJ3033": {"01": ["2210104", "2210482", "2210915", "2210118"],
                 "02": ["2210508", "2210611", "2210409", "2210527"],
                 "03": ["2210843", "2210684", "2210790"],
                 "09": ["2210999"]},
    "SECR2043": {"01": ["2210001", "2210002"], "02": ["2210003"]},
    "SECP1513": {"01": ["2210104", "2210482", "2210118"]},
    "SECV2113": {"01": ["2210104", "2210482"]},
    "SCSD1513": {"01": ["2210104"]},
}
for code, sections in ENROLLMENTS.items():
    for section, matrics in sections.items():
        for matric in matrics:
            DOCS[f"enrollments/{matric}_{code}"] = {"matric_id": matric, "code": code, "section": section}

# --- 5 exams ---------------------------------------------------------------------------
real_now = datetime.now(MYT).replace(second=0, microsecond=0)
today = real_now.replace(hour=0, minute=0)
# Just after midnight, "30 mins ago" would be yesterday and drop out of "Today's exams".
now = max(real_now, today + timedelta(minutes=45))


def ago(minutes):
    return now - timedelta(minutes=minutes)


def at(days, hour, minute=0):
    return today + timedelta(days=days, hours=hour, minutes=minute)


current_end = now + timedelta(hours=2)


def exam(code, hall, sections, invigilators, attendees, start, end):
    DOCS[f"exams/{code}_N28A_{hall}"] = {
        "code": code, "courseName": COURSES[code], "building": "N28A", "hall": hall,
        "sections": sections, "invigilators": [UID[a] for a in invigilators],
        "no_of_attendees": attendees, "startTime": start, "endTime": end}


exam("SECJ3033", "Exam Hall A", ["01", "02", "03"], ["inv1", "inv2"], 6, ago(30), current_end)
exam("SECR2043", "DK 1", ["01", "02"], ["inv1", "inv2"], 2, ago(15), current_end)
exam("SECP1513", "Seminar 1", ["01"], ["inv1"], 2, ago(10), current_end)
exam("SCSD1513", "Exam Hall A", ["01"], ["inv2"], 18, at(0, 8), at(0, 10))
exam("SECV2113", "MPK 1", ["01", "02"], ["inv1"], 0, at(1, 9), at(1, 12))
exam("SECI1013", "Exam Hall A", ["01"], ["inv1", "google"], 0, at(1, 14, 30), at(1, 16, 30))
exam("SECD2523", "DK 1", ["01", "02"], ["inv1"], 0, at(3, 9), at(3, 11, 30))
exam("SECJ2203", "MPK 1", ["01"], ["inv1", "inv2"], 0, at(3, 14, 30), at(3, 16, 30))

# --- 5.3 to 5.5 attendances ------------------------------------------------------------
HALL_A, DK1, SEMINAR = "exams/SECJ3033_N28A_Exam Hall A", "exams/SECR2043_N28A_DK 1", "exams/SECP1513_N28A_Seminar 1"


def attendance(exam_path, matric, section, seat, checked_in, verified=None, checked_out=None):
    DOCS[f"{exam_path}/attendances/{matric}"] = {
        "matric_id": matric, "studentName": STUDENTS[matric][0], "section": section, "seatCode": seat,
        "status": "checkedIn" if checked_out is None else "checkedOut", "isVerified": verified is not None,
        "checkedInAt": ago(checked_in), "verifiedAt": None if verified is None else ago(verified),
        "checkedOutAt": None if checked_out is None else ago(checked_out)}


attendance(HALL_A, "2210104", "01", "A1", 25, 15)
attendance(HALL_A, "2210482", "01", "B2", 22)
attendance(HALL_A, "2210915", "01", "B3", 20)
attendance(HALL_A, "2210508", "02", "C1", 24, 18, 5)
attendance(HALL_A, "2210611", "02", "C3", 19)
attendance(HALL_A, "2210843", "03", "E1", 17)
attendance(DK1, "2210001", "01", "B3", 12, 8)
attendance(DK1, "2210002", "01", "E5", 10)
attendance(SEMINAR, "2210104", "01", "A1", 8, 5)
attendance(SEMINAR, "2210482", "01", "A2", 7)


# --- 5.6 messages ----------------------------------------------------------------------
def message(number, sender, sent_at, text="", **extra):
    DOCS[f"{HALL_A}/messages/msg_{number:02}"] = {
        "senderId": UID[sender], "senderName": STAFF[sender][1], "type": "text", "text": text,
        **extra, "sentAt": sent_at}


message(0, "inv2", at(-1, 16, 30), "Hall A desk numbering and seating layout have been double-checked for tomorrow.")
message(1, "inv2", ago(22), "Paper distribution is complete. Please check late arrivals at Door A.")
message(2, "inv2", ago(21), "Section 03 still has 2 absentees. Checking the Attendance tab now.")
message(3, "inv2", ago(20), type="image", attachmentUrl="https://picsum.photos/800/600",
        fileName="hall_a_entrance.jpg", fileSize=45200, mimeType="image/jpeg")
message(4, "inv2", ago(12), type="file",
        attachmentUrl="https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf",
        fileName="invigilation_brief.pdf", fileSize=13264, mimeType="application/pdf")
message(5, "inv1", ago(8), "Copy that, Row B seat checks are underway.")

# --- write -----------------------------------------------------------------------------
writes = [{"update": {"name": f"{ROOT}/{path}", "fields": {k: value(v) for k, v in fields.items()}}}
          for path, fields in DOCS.items()]
extras = []
if RESET:
    for exam_path in (HALL_A, DK1, SEMINAR):
        for sub in ("attendances", "messages"):
            url = f"{API}{urllib.parse.quote(f'{ROOT}/{exam_path}/{sub}')}?pageSize=300"
            for doc in call(url).get("documents", []):
                path = doc["name"].split("/documents/", 1)[1]
                if path not in DOCS:
                    extras.append(path)
                    writes.append({"delete": doc["name"]})

state = {r["found"]["name"] for r in call(f"{API}{urllib.parse.quote(ROOT)}:batchGet",
                                          {"documents": [f"{ROOT}/{p}" for p in DOCS],
                                           "mask": {"fieldPaths": ["__name__"]}}) if "found" in r}
for path in DOCS:
    print("overwrite" if f"{ROOT}/{path}" in state else "create   ", path)
for path in extras:
    print("DELETE   ", path)
print(f"\n{len(DOCS)} documents, {len(extras)} deletions. Current exams run until {current_end:%d %b %Y %H:%M}.")
if APPLY:
    call(f"{API}{urllib.parse.quote(ROOT)}:commit", {"writes": writes})
    print("Written.")
else:
    print("Preview only. Add --apply to write.")
