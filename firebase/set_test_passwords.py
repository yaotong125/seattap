"""Gives the mock accounts the passwords listed in FIREBASE_SETUP_GUIDE.md, section 3.1.

    python firebase/set_test_passwords.py

Needs `gcloud auth login` with an account that owns the project. Accounts that already have
a password are skipped, and googleonly@ stays without one, as the guide asks.
"""
import json
import pathlib
import re
import subprocess
import sys
import urllib.error
import urllib.request

PROJECT = "seattap-8a264"
AUTH = f"https://identitytoolkit.googleapis.com/v1/projects/{PROJECT}/accounts:"
GUIDE = pathlib.Path(__file__).with_name("FIREBASE_SETUP_GUIDE.md").read_text(encoding="utf-8")
ROWS = re.findall(r"^\| `<[\w-]+-uid>` \| `([^`]+@graduate\.utm\.my)` \| `([^`]+)` \|", GUIDE.split("### 3.2")[0], re.M)
TOKEN = subprocess.run("gcloud auth print-access-token", shell=True, capture_output=True,
                       text=True, timeout=90).stdout.strip()
if not TOKEN:
    sys.exit("No gcloud token. Run: gcloud auth login")


def call(action, body):
    req = urllib.request.Request(AUTH + action, data=json.dumps(body).encode(), headers={
        "Authorization": f"Bearer {TOKEN}", "Content-Type": "application/json", "X-Goog-User-Project": PROJECT})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        sys.exit(f"HTTP {e.code}: {e.read().decode()[:300]}")


for email, password in ROWS:
    users = call("lookup", {"email": [email]}).get("users")
    if not users:
        print("no account  ", email)
    elif users[0].get("passwordHash"):
        print("already set ", email)
    else:
        call("update", {"localId": users[0]["localId"], "password": password})
        print("password set", email)
