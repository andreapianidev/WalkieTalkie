"""Mette una versione gia' caricata su un canale di Google Play, con le note di store/testi in 18 lingue.

    uv run --quiet --with 'pyjwt[crypto]' scripts/play_versione.py <canale> <versionCode> <nome> [draft|completed] [pacchetto.aab da caricare]

Canali: internal, production. Finche' l'app non e' mai stata pubblicata Google accetta solo draft.
"""
import json, os, sys, time, urllib.error, urllib.parse, urllib.request
from pathlib import Path

import jwt

STORE = Path(__file__).resolve().parent.parent / "store"
APP = "androidpublisher/v3/applications/com.immaginet.talky.android"
HOST = "https://androidpublisher.googleapis.com/"
KEY = json.loads(Path(os.environ.get("PLAY_SERVICE_ACCOUNT", Path.home() / "google-play-mcp/secrets/service-account.json")).read_text())


def token():
    now = int(time.time())
    claim = jwt.encode({"iss": KEY["client_email"], "scope": "https://www.googleapis.com/auth/androidpublisher",
                        "aud": KEY["token_uri"], "iat": now, "exp": now + 3600}, KEY["private_key"], algorithm="RS256")
    body = urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer", "assertion": claim}).encode()
    return json.load(urllib.request.urlopen(KEY["token_uri"], body))["access_token"]


def call(method, url, body=None, kind="application/json"):
    payload = json.dumps(body).encode() if isinstance(body, dict) else body
    request = urllib.request.Request(HOST + url, payload, {"Authorization": "Bearer " + TOKEN, "Content-Type": kind}, method=method)
    try:
        return json.loads(urllib.request.urlopen(request, timeout=120).read() or b"{}")
    except urllib.error.HTTPError as error:
        sys.exit(f"{method} {url}: {error.code} {error.read().decode()[:1200]}")


TOKEN = token()
track, code, name = sys.argv[1:4]
status = sys.argv[4] if len(sys.argv) > 4 else "draft"
notes = [{"language": p.stem, "text": json.loads(p.read_text())["notes"]} for p in sorted((STORE / "testi").glob("*.json"))]
edit = f"{APP}/edits/{call('POST', f'{APP}/edits', {})['id']}"
if len(sys.argv) > 5:
    sent = call("POST", f"upload/{edit}/bundles?uploadType=media", Path(sys.argv[5]).read_bytes(), "application/octet-stream")
    if str(sent["versionCode"]) != code: sys.exit(f"il pacchetto e' il {sent['versionCode']}, non il {code}")
release = {"name": name, "versionCodes": [code], "status": status, "releaseNotes": notes}
call("PUT", f"{edit}/tracks/{track}", {"track": track, "releases": [release]})
call("POST", f"{edit}:commit")
print(track, name, status, len(notes), "lingue")
