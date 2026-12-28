"""Envoie un AAB en production sur Google Play (API Android Publisher), lancé par .github/workflows/play.yml.

Lit ACCESS_TOKEN, BUILD (le versionCode) et IN_REVIEW dans l'environnement, les nouveautés dans play/<langue>.txt.
"""

import json
import os
import pathlib
import sys
import urllib.error
import urllib.parse
import urllib.request

APP = "applications/com.snibaw.fishingevolved"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/{APP}"
UPLOAD = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/{APP}"
LIMIT = 500  # caractères de nouveautés par langue, imposé par Google


class Refused(Exception):
    pass


def call(method, url, body=None, kind="application/json"):
    if body is not None and kind == "application/json":
        body = json.dumps(body).encode()
    request = urllib.request.Request(url, data=body, method=method)
    request.add_header("Authorization", "Bearer " + os.environ["ACCESS_TOKEN"])
    if body is not None:
        request.add_header("Content-Type", kind)
    try:
        with urllib.request.urlopen(request, timeout=900) as response:
            return json.loads(response.read() or b"{}")
    except urllib.error.HTTPError as error:
        raise Refused(f"{error.code} : {error.read().decode(errors='replace')}") from None


def notes():
    found = []
    for language in ("fr-FR", "en-US"):
        path = pathlib.Path("play") / f"{language}.txt"
        if not path.exists():
            continue
        text = path.read_text(encoding="utf-8").strip()
        # Trop long : on garde les lignes entières qui tiennent.
        while len(text) > LIMIT and "\n" in text:
            text = text.rsplit("\n", 1)[0].rstrip()
        if text:
            found.append({"language": language, "text": text[:LIMIT]})
    return found


def main():
    build = int(os.environ["BUILD"])
    edit = f"edits/{call('POST', f'{API}/edits', {})['id']}"

    track = call("GET", f"{API}/{edit}/tracks/production")
    live = [int(c) for r in track.get("releases", []) if r.get("status") != "draft" for c in r.get("versionCodes", [])]
    if build in live:
        print(f"La version {build} est déjà en production : rien à faire.")
        return
    if live and max(live) > build:
        raise Refused(f"La production a déjà la version {max(live)}, plus récente que {build}.")

    bundles = call("GET", f"{API}/{edit}/bundles").get("bundles", [])
    if build not in [b["versionCode"] for b in bundles]:
        data = pathlib.Path(sys.argv[1]).read_bytes()
        sent = call("POST", f"{UPLOAD}/{edit}/bundles?uploadType=media", data, "application/octet-stream")
        if sent["versionCode"] != build:
            raise Refused(f"L'AAB porte le numéro {sent['versionCode']}, pas {build}.")

    release = {"name": f"build-{build}", "versionCodes": [str(build)], "status": "completed", "releaseNotes": notes()}
    call("PUT", f"{API}/{edit}/tracks/production", {"track": "production", "releases": [release]})

    query = {"changesInReviewBehavior": os.environ["IN_REVIEW"]}
    try:
        call("POST", f"{API}/{edit}:commit?{urllib.parse.urlencode(query)}")
    except Refused as error:
        if "changesNotSentForReview" not in str(error):
            raise
        # Après un refus de Google, l'envoi à l'examen ne peut se faire que depuis la console.
        call("POST", f"{API}/{edit}:commit?changesNotSentForReview=true")
        raise Refused(
            f"La version {build} est déposée dans la console, mais il faut appuyer sur « Envoyer pour examen » "
            f"(Vue d'ensemble de la publication). Raison : {error}"
        ) from None
    print(f"Version {build} envoyée en production.")


if __name__ == "__main__":
    try:
        main()
    except Refused as error:
        print(f"::error::Envoi au Play Store refusé. {' '.join(str(error).split())}")
        sys.exit(1)
