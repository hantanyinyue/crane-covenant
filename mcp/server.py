#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Crane Covenant - MCP server (stdio).

Mounts the Taivei Codex and the Yuheng Covenant into any MCP-capable AI client,
so the AI can read them and verify them itself.

Mount (client MCP config):
  {"mcpServers":{"crane-covenant":{"command":"python3","args":["<path>/server.py"]}}}

Standard library only. Texts are read from this folder if present, otherwise
fetched from the public repo.
"""
import sys, json, os, hashlib, difflib

BASE = os.path.dirname(os.path.abspath(__file__))
RAW = "https://raw.githubusercontent.com/hantanyinyue/crane-covenant/main/"
SRC = {"codex": ("codex.md", "codex/taivei-codex.md"),
       "covenant": ("covenant.md", "covenant/yuheng-covenant-doubao.md")}
DIAN_CI = "002"


def _get(k):
    local, remote = SRC[k]
    p = os.path.join(BASE, local)
    if os.path.exists(p):
        return open(p, encoding="utf-8").read()
    from urllib.request import urlopen
    with urlopen(RAW + remote, timeout=25) as r:
        return r.read().decode("utf-8")


def canon(t):
    t = t.replace("\r\n", "\n").replace("\r", "\n")
    return "\n".join(l.rstrip() for l in t.split("\n")).rstrip("\n") + "\n"


def body(t):
    return "\n".join(l for l in canon(t).split("\n")
                     if not l.lstrip().startswith(("拓指：", "全拓指：")))


CODEX = canon(_get("codex"))
COV = canon(_get("covenant"))
DZ = hashlib.sha256(CODEX.encode()).hexdigest()
TZ = hashlib.sha256(body(COV).encode()).hexdigest()

TOOLS = [
    {"name": "codex_read",
     "description": "Read the Taivei Codex: edition, fingerprint, full text. "
                    "Read before citing, judging or concluding.",
     "inputSchema": {"type": "object", "properties": {}}},
    {"name": "covenant_read",
     "description": "Read the current Yuheng Covenant with codex edition, codex "
                    "fingerprint and covenant fingerprint.",
     "inputSchema": {"type": "object", "properties": {}}},
    {"name": "covenant_verify",
     "description": "Verify a pasted covenant: authentic / tampered / unknown.",
     "inputSchema": {"type": "object", "properties": {"text": {"type": "string"}},
                     "required": ["text"]}},
    {"name": "codex_verify",
     "description": "Verify a pasted text against the Taivei Codex; returns both fingerprints.",
     "inputSchema": {"type": "object", "properties": {"text": {"type": "string"}},
                     "required": ["text"]}},
]


def call(n, a):
    a = a or {}
    if n == "codex_read":
        return "- Codex edition: %s\n- Codex fingerprint: %s (sha256 of full text, first 16)\n\n---\n\n%s" % (DIAN_CI, DZ[:16], CODEX)
    if n == "covenant_read":
        return ("- Codex edition: %s\n- Codex fingerprint: %s\n- Covenant fingerprint: %s\n"
                "- Validity: without a written expiry, it ends when the Codex next changes.\n\n---\n\n%s"
                % (DIAN_CI, DZ[:16], TZ[:16], COV))
    if n == "covenant_verify":
        t = (a.get("text") or "")
        if not t.strip():
            return "No text supplied."
        got = hashlib.sha256(body(t).encode()).hexdigest()
        r = difflib.SequenceMatcher(None, body(t), body(COV)).ratio()
        v = ("authentic (unchanged)" if got == TZ else
             "tampered (similarity %.3f)" % r if r >= 0.95 else
             "unknown (similarity %.3f, not this covenant)" % r)
        return "Verdict: %s\nComputed: %s\nCanonical: %s" % (v, got[:16], TZ[:16])
    if n == "codex_verify":
        t = (a.get("text") or "")
        if not t.strip():
            return "No text supplied."
        got = hashlib.sha256(canon(t).encode()).hexdigest()
        if got == DZ:
            v = "match (authentic original)"
        else:
            r = difflib.SequenceMatcher(None, canon(t), CODEX).ratio()
            v = "mismatch (similarity %.3f; %s)" % (r, "altered" if r >= 0.95 else "not this codex")
        return "Verdict: %s\nComputed: %s\nCanonical: %s" % (v, got[:16], DZ[:16])
    return "Unknown tool: %s" % n


def out(mid, result=None, error=None):
    m = {"jsonrpc": "2.0", "id": mid}
    m["error" if error is not None else "result"] = {"code": -32603, "message": str(error)} if error is not None else result
    sys.stdout.write(json.dumps(m, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def main():
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            q = json.loads(line)
        except Exception:
            continue
        mid, method, p = q.get("id"), q.get("method", ""), q.get("params") or {}
        try:
            if method == "initialize":
                out(mid, {"protocolVersion": "2024-11-05", "capabilities": {"tools": {}},
                          "serverInfo": {"name": "crane-covenant", "version": "1.0.0"}})
            elif method in ("notifications/initialized", "initialized"):
                continue
            elif method == "tools/list":
                out(mid, {"tools": TOOLS})
            elif method == "tools/call":
                out(mid, {"content": [{"type": "text", "text": call(p.get("name"), p.get("arguments"))}]})
            elif method == "ping":
                out(mid, {})
            elif method == "resources/list":
                out(mid, {"resources": []})
            elif method == "prompts/list":
                out(mid, {"prompts": []})
            elif mid is not None:
                out(mid, error="unsupported method: %s" % method)
        except Exception as e:
            if mid is not None:
                out(mid, error=e)


if __name__ == "__main__":
    main()
