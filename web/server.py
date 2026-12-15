#!/usr/bin/env python3
"""FewTiles web host: serves web/ and bridges the FTML renderer to an LLM.

POST /api/generate  {messages:[{role,content}]}  ->  {doc, reply, usage}
The model is asked for FTML only; the page renders it and sends button actions
back as the next user turn.
"""
import json
import os
import re
import sys
import urllib.request
import uuid
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = int(os.environ.get("FT_PORT", "8099"))
BASE = os.environ.get("OPENCODE_GO_BASE", "https://opencode.ai/zen/go/v1")
MODEL = os.environ.get("FT_MODEL", "deepseek-v4.1-flash")


def api_key() -> str:
    if os.environ.get("OPENCODE_GO_API_KEY"):
        return os.environ["OPENCODE_GO_API_KEY"]
    env = os.path.expanduser("~/.hermes/.env")
    try:
        for line in open(env, encoding="utf-8", errors="replace"):
            if line.startswith("OPENCODE_GO_API_KEY="):
                return line.split("=", 1)[1].strip().strip('"').strip("'")
    except OSError:
        pass
    sys.exit("no OPENCODE_GO_API_KEY")


SYSTEM = r"""You build user interfaces in FTML for the FewTiles renderer.
Reply with ONE fenced block ```fewt ... ``` containing only FTML. No prose outside it.

STRUCTURE
  grid <cols>x<rows> [theme:nord]      first line. cols and rows must both be EVEN and >= 2.
  panel <w>x<h>                        a container tile. Panels are packed first-fit, row-major, in document order.
    <component> [<w>x<h>] ["text"] [key:value ...]
  Anything indented under a component with kind "item" belongs to it (list, radio, select).

COMPONENTS (w,h in whole cells; every tile counts whole cells)
  label [w x h] "text" [size:caption|body|heading|display] [align:center|corner] [wrap:true|false] [tone:muted|normal]
  input [w x h] [placeholder:"..."] [value:"..."] [type:text|password]
  textarea [w x h] [placeholder:"..."] [value:"..."]
  button [w x h] "Label" [variant:primary|secondary|ghost|danger] [action:"message returned to you on click"] [disabled:true]
  slider [w x h] [min:0] [max:100] [step:1] [value:40]          no text
  toggle [w x h] [value:true|false]                              no text
  checkbox [w x h] [checked:true|false]                          no text
  radio [w x h] [value:"option text"]
      item "option text"
  select [w x h] [value:"option text"] [placeholder:"..."]
      item "option text"
  progress [w x h] [value:0.6] [max:1]                           fill bar, no text
  infobar [w x h] [value:72] [max:100]                           green fill bar, no text
  image [w x h] src:"duck.jpg" [fit:cover|contain] [alt:"..."]   the only image available is duck.jpg
  divider [w x h] [orient:v]
  list [w x h] [type:plain|numbered|checkbox]
      item "row text" [checked:true] [meta:"right side text"]

HOW THE PACKER WORKS
  A panel w x h has w columns and h rows of cells. Its children are placed first-fit, row-major,
  in the order written. Tile (c,r,w,h) occupies c..c+w-1, r..r+h-1. Spanning past the panel edge drops the child.
  So choose child sizes that tile the panel cleanly; the sum of child areas should not exceed w*h, and leave no awkward gaps.
  Leave a 1-row margin in the first panel row for headings when it looks better.

DESIGN RULES
  - Square favouring: prefer w=h (4x4 over 4x3, 2x2 over 2x3).
  - One purpose per primitive. Nothing carries a caption inside it: put a label tile next to a slider/toggle/progress.
  - A button's "action" is a short natural message the host will send back to you, e.g. action:"increase the counter".
  - Use dense, useful bento layouts: a heading label across the top, then tiles grouped into 2-3 panels.
  - Use panels to group related controls; a single panel filling the whole grid is fine for a dashboard.
  - Text must be short enough for its tile. Default font is body size; use heading/display only for labels.
  - Theme: nord.

EXAMPLE (a working document)
```fewt
grid 12x8 theme:nord
panel 6x4
  label 6x1 "This week" size:heading align:corner
  progress 6x1 value:0.62
  slider 6x1 value:40
  button 3x1 variant:primary "Details" action:"show the details"
  button 3x1 variant:secondary "Reset" action:"reset the week"
panel 6x4
  label 6x1 "Search" size:heading align:corner
  input 6x1 placeholder:"Type a query"
  list 6x3 type:numbered
    item "First result"
    item "Second result"
    item "Third result"
```
"""


def call_model(messages):
    body = json.dumps({
        "model": MODEL,
        "messages": [{"role": "system", "content": SYSTEM}] + messages,
        "max_tokens": 1600,
        "temperature": 0.4,
    }).encode()
    req = urllib.request.Request(
        BASE.rstrip("/") + "/chat/completions",
        data=body,
        headers={
            "Authorization": "Bearer " + api_key(),
            "Content-Type": "application/json",
            "x-opencode-session": str(uuid.uuid4()),
            "User-Agent": "curl/8.5.0",  # the gateway 403s python-urllib's UA
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=180) as r:
            data = json.loads(r.read().decode())
    except urllib.error.HTTPError as e:
        return None, "upstream %s: %s" % (e.code, e.read().decode()[:400])
    except Exception as e:  # noqa: BLE001
        return None, "upstream error: %s" % e
    msg = data["choices"][0]["message"]
    return {"text": msg.get("content") or "", "usage": data.get("usage", {})}, None


FENCE = re.compile(r"```(?:fewt|ftml)?\s*\n(.*?)```", re.S)


def extract_doc(text: str) -> str:
    m = FENCE.search(text)
    doc = (m.group(1) if m else text).strip()
    if not doc.startswith("grid"):
        i = doc.find("grid ")
        if i >= 0:
            doc = doc[i:]
    return doc.strip()


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=HERE, **k)

    def log_message(self, fmt, *args):
        sys.stderr.write("[web] " + fmt % args + "\n")

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def _json(self, code, obj):
        raw = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_POST(self):
        if self.path != "/api/generate":
            return self._json(404, {"error": "not found"})
        try:
            n = int(self.headers.get("Content-Length", "0"))
            req = json.loads(self.rfile.read(n) or b"{}")
        except Exception:  # noqa: BLE001
            return self._json(400, {"error": "bad json"})
        msgs = []
        for m in req.get("messages", [])[-12:]:
            if m.get("role") in ("user", "assistant") and isinstance(m.get("content"), str):
                msgs.append({"role": m["role"], "content": m["content"][:4000]})
        if not msgs:
            return self._json(400, {"error": "no messages"})
        out, err = call_model(msgs)
        if err:
            return self._json(502, {"error": err})
        doc = extract_doc(out["text"])
        return self._json(200, {"doc": doc, "reply": out["text"], "usage": out.get("usage", {})})


if __name__ == "__main__":
    os.chdir(HERE)
    srv = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    print("FewTiles host on http://127.0.0.1:%d  (model %s)" % (PORT, MODEL), flush=True)
    srv.serve_forever()
