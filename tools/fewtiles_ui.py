#!/usr/bin/env python3
"""FewTiles tool core — show a native UI window from an FTML document and
return what the user did.

    python3 fewtiles_ui.py [--timeout SECONDS] < doc.fewt

Writes the document, starts fewtiles.exe with the doc and a result path, waits
for a result file, prints one JSON object:

    {"event":"action","message":"go pressed"}     a button was clicked
    {"event":"closed"}                             window closed / Esc
    {"event":"timeout"}                            nobody touched it
    {"event":"error","error":"..."}                exe missing, doc rejected, ...

The FTML grammar is the same one the web build uses; see FEWTILES_SYSTEM in
~/fewtiles/web/server.py for the full card.
"""
import json
import os
import subprocess
import sys
import time

HOME = os.environ.get("FEWTILES_HOME", "/mnt/c/Users/Fab/AppData/Local/FewTiles")


def win(p: str) -> str:
    """WSL path -> Windows path for the exe's argv."""
    if p.startswith("/mnt/") and len(p) > 6 and p[5].isalpha():
        return p[5].upper() + ":" + p[6:].replace("/", "\\")
    return p.replace("/", "\\")


def show_ui(doc: str, timeout: int = 300) -> dict:
    doc = (doc or "").strip()
    if not doc.startswith("grid"):
        return {"event": "error", "error": "document must start with 'grid <cols>x<rows>'"}
    exe = os.path.join(HOME, "fewtiles.exe")
    if not os.path.exists(exe):
        return {"event": "error", "error": "fewtiles.exe not found at " + exe}
    doc_path = os.path.join(HOME, "doc.fewt")
    res_path = os.path.join(HOME, "result.txt")
    with open(doc_path, "w", encoding="utf-8") as f:
        f.write(doc + "\n")
    try:
        os.remove(res_path)
    except OSError:
        pass
    try:
        proc = subprocess.Popen(
            [exe, win(doc_path), win(res_path)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except OSError as e:
        return {"event": "error", "error": "could not start fewtiles.exe: %s" % e}

    deadline = time.time() + max(5, timeout)
    while time.time() < deadline:
        if os.path.exists(res_path):
            try:
                txt = open(res_path, encoding="utf-8", errors="replace").read().strip()
            except OSError:
                txt = ""
            if txt:
                if proc.poll() is None:
                    proc.terminate()
                if txt.startswith("action:"):
                    return {"event": "action", "message": txt[7:]}
                return {"event": "closed"}
        if proc.poll() is not None and not os.path.exists(res_path):
            # process exited before writing anything
            time.sleep(0.15)
            if os.path.exists(res_path):
                continue
            return {"event": "error", "error": "fewtiles.exe exited without a result (bad document?)"}
        time.sleep(0.1)
    if proc.poll() is None:
        proc.terminate()
    return {"event": "timeout"}


def main(argv):
    timeout = 300
    if "--timeout" in argv:
        timeout = int(argv[argv.index("--timeout") + 1])
    doc = sys.stdin.read()
    print(json.dumps(show_ui(doc, timeout)))


if __name__ == "__main__":
    main(sys.argv[1:])
