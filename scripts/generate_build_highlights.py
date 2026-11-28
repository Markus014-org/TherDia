#!/usr/bin/env python3
"""Build-scoped, public release notes from commits since last successful TestFlight run.

Uses GitHub Actions' authenticated API only on CI, never on a user's device.
Notes are baked into the app and published separately for the next update notice.
"""
import json
import os
import re
import subprocess
import urllib.request

REPO = os.environ.get("GITHUB_REPOSITORY", "Markus014-org/TherDia")
CURRENT_SHA = os.environ.get("GITHUB_SHA") or subprocess.check_output(
    ["git", "rev-parse", "HEAD"], text=True).strip()
RUN_NUMBER = os.environ.get("GITHUB_RUN_NUMBER", "1")
VERSION = os.environ.get("THERDIA_VERSION", "1.0.0")


def previous_successful_sha():
    token = os.environ.get("GH_TOKEN")
    if not token:
        return None
    url = f"https://api.github.com/repos/{REPO}/actions/workflows/testflight.yml/runs?status=success&per_page=10"
    request = urllib.request.Request(url, headers={
        "Accept": "application/vnd.github+json",
        "Authorization": "Bearer " + token,
        "User-Agent": "TherDia-build-notes",
    })
    with urllib.request.urlopen(request, timeout=20) as response:
        runs = json.load(response).get("workflow_runs", [])
    for run in runs:
        sha = run.get("head_sha")
        if sha and sha != CURRENT_SHA:
            return sha
    return None


def subjects(since):
    if not since:
        # Without a known previous build, do not claim everything in git history is new.
        return []
    try:
        log = subprocess.check_output(
            ["git", "log", "--first-parent", "--format=%B%x00", f"{since}..{CURRENT_SHA}"],
            text=True,
        )
    except subprocess.CalledProcessError:
        return []
    result = []
    for message in reversed(log.split("\x00")):
        lines = [line.strip() for line in message.splitlines() if line.strip()]
        if not lines:
            continue
        subject = lines[0]
        if subject.startswith("Merge pull request") and len(lines) > 1:
            subject = lines[1]
        if any(subject.lower().startswith(word) for word in (
            "update available internal testflight", "chore:", "ci:", "merge branch",
        )):
            continue
        subject = re.sub(r"\s+", " ", subject).strip(" .")
        if not subject or subject in result:
            continue
        result.append(subject[:135])
    return result[-8:]


def main():
    previous = previous_successful_sha()
    notes = subjects(previous)
    # This release has a curated description. This is included only when the
    # specific analysis feature commit is part of the current release range.
    if previous:
        try:
            changed = subprocess.check_output(
                ["git", "diff", "--name-only", previous, CURRENT_SHA], text=True)
            if "ImpactAnalysisView.swift" in changed:
                notes = [
                    "Neuer Verlaufsvergleich: Wohlbefinden und wählbare Ereignisse",
                    "Zeiträume 7/14/30/90 Tage oder Datum, mehrere Linien gleichzeitig",
                    "Diagramm als PDF speichern, teilen und drucken",
                    "Buildnummer und neue TestFlight-Hinweise in Türkis",
                    "Informationen und Neuerungen je Build",
                ]
        except subprocess.CalledProcessError:
            pass
    payload = {
        "availableVersion": VERSION,
        "availableBuild": str(RUN_NUMBER),
        "releaseHighlights": notes,
    }
    with open("testflight-build-notes.json", "w", encoding="utf-8") as file:
        json.dump(payload, file, ensure_ascii=False, indent=2)
        file.write("\n")
    # Keep environment values single-line and avoid untrusted shell evaluation.
    joined = "|".join(notes).replace("\n", " ").replace("\r", " ")
    with open(os.environ["GITHUB_ENV"], "a", encoding="utf-8") as file:
        file.write(f"THERDIA_RELEASE_NOTES={joined}\n")
    print(f"Generated {len(notes)} highlights for TestFlight build {RUN_NUMBER}")


if __name__ == "__main__":
    main()
