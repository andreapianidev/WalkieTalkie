#!/usr/bin/env python3
"""Porta su Google Play i testi di store/testi e le immagini di store/immagini/<lingua>/<tipo>/*.png.

    uv run --with 'pyjwt[crypto]' scripts/play_scheda.py            testi
    uv run --with 'pyjwt[crypto]' scripts/play_scheda.py --immagini testi e immagini

Tipi di immagine: icon, featureGraphic, phoneScreenshots, sevenInchScreenshots, tenInchScreenshots.
Tutto passa in una modifica sola: se qualcosa va storto la scheda resta com'era.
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
edit = f"{APP}/edits/{call('POST', f'{APP}/edits', {})['id']}"
details = {"defaultLanguage": "en-US", "contactEmail": "andreapiani.dev@gmail.com", "contactWebsite": "https://www.andreapiani.com"}
call("PUT", f"{edit}/details", details)
for path in sorted((STORE / "testi").glob("*.json")):
    texts, language = json.loads(path.read_text()), path.stem
    call("PUT", f"{edit}/listings/{language}", {"language": language, "title": texts["title"],
                                                "shortDescription": texts["short"], "fullDescription": texts["full"]})
    sent = 0
    if "--immagini" in sys.argv:
        for folder in sorted(p for p in (STORE / "immagini" / language).glob("*") if p.is_dir()):
            call("DELETE", f"{edit}/listings/{language}/{folder.name}")
            for image in sorted(folder.glob("*.png")):
                call("POST", f"upload/{edit}/listings/{language}/{folder.name}?uploadType=media", image.read_bytes(), "image/png")
                sent += 1
    print(language, "testi", f"e {sent} immagini" if sent else "")
call("POST", f"{edit}:commit")
print("pubblicato nella scheda")
