#!/usr/bin/env python3
"""Redact private values from a publish directory, then fail-closed re-scan.

Usage: scrub.py <dir>
Exit: 0 clean | 1 secret-shape survivor | 2 unwaived identity survivor
      | 3 .secrets-denylist literal found
"""
import math
import os
import re
import sys

# (name, compiled, placeholder, klass) — klass: "secret" always fatal; "identity" waivable.
_P = [
    ("api-key",        r"(?<![A-Za-z0-9])sk-(?:ant-)?[A-Za-z0-9_-]{20,}", "<REDACTED_API_KEY>", "secret"),
    ("gh-token",       r"\bgh[pousr]_[A-Za-z0-9]{30,}\b",                 "<REDACTED_GH_TOKEN>", "secret"),
    ("jwt",            r"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b", "<REDACTED_TOKEN>", "secret"),
    ("base64-blob",    r"\b[A-Za-z0-9+/]{40,}={0,2}\b",                   "<REDACTED_TOKEN>", "secret"),
    ("long-hex",       r"\b[0-9a-f]{32,}\b",                             "<REDACTED_HEX>",   "secret"),
    ("org-email",      r"[A-Za-z0-9._%+-]+@cardioone\.com",              "<ORG_EMAIL>",      "secret"),
    ("email",          r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}", "<EMAIL>",         "secret"),
    ("gh-host-alias",  r"github\.com-(?:work|personal|cardioone|[A-Za-z0-9._-]+)", "github.com-<CONTEXT>", "identity"),
    ("gh-handle",      r"\biamakbarsha[0-9]\b",                          "<GH_HANDLE>",      "identity"),
    ("home-path",      r"/Users/[^/\"'\s]+",                             "$HOME",            "identity"),
    ("org-name",       r"(?i)\bcardioone\b",                            "<ORG>",            "identity"),
    ("cli-proxy",      r"(?i)(?:\brtk\b|rtk-ai/rtk|rust token killer)",  "<CLI_PROXY>",      "identity"),
    ("project-name",   r"(?i)\b(?:cortex|nodeterm|tradingview-mcp-jackson|claude-work|claude-personal)\b", "<PROJECT>", "identity"),
]
PATTERNS = [(n, re.compile(rx), ph, k) for (n, rx, ph, k) in _P]
PLACEHOLDERS = {ph for (_, _, ph, _) in _P} | {"$HOME"}


def is_text(path):
    try:
        with open(path, "rb") as f:
            return b"\0" not in f.read(4096)
    except OSError:
        return False


def entropy(s):
    if not s:
        return 0.0
    from collections import Counter
    n = len(s)
    return -sum((c / n) * math.log2(c / n) for c in Counter(s).values())


def redact(text):
    for _, rx, ph, _ in PATTERNS:
        text = rx.sub(ph, text)
    return text


def rescan(text):
    """Return list of (klass, name) survivors."""
    hits = []
    for name, rx, ph, klass in PATTERNS:
        for m in rx.finditer(text):
            if m.group(0) in PLACEHOLDERS:
                continue
            hits.append((klass, name))
    # entropy backstop: long opaque runs the shape-regexes missed
    for tok in re.findall(r"[A-Za-z0-9_\-+/]{20,}", text):
        if tok in PLACEHOLDERS or tok.startswith("<REDACTED"):
            continue
        if entropy(tok) > 4.0:
            hits.append(("secret", "high-entropy"))
    return hits


def main():
    if len(sys.argv) != 2:
        print("usage: scrub.py <dir>", file=sys.stderr)
        return 3
    root = sys.argv[1]
    denylist = []
    dfile = os.path.join(os.getcwd(), ".secrets-denylist")
    if os.path.exists(dfile):
        denylist = [ln.strip() for ln in open(dfile) if ln.strip()]
    waivers = set()
    wfile = os.path.join(os.getcwd(), ".scrub-waivers")
    if os.path.exists(wfile):
        waivers = {ln.strip() for ln in open(wfile) if ln.strip()}

    worst = 0
    for dpath, _, files in os.walk(root):
        for fn in files:
            fp = os.path.join(dpath, fn)
            if not is_text(fp):
                continue
            text = open(fp, encoding="utf-8", errors="replace").read()
            text = redact(text)
            open(fp, "w", encoding="utf-8").write(text)
            rel = os.path.relpath(fp, root)
            # denylist backstop (real values, out-of-band)
            for val in denylist:
                if val and val in text:
                    print(f"LEAK denylist {rel}", file=sys.stderr)
                    worst = max(worst, 3)
            for klass, name in rescan(text):
                if klass == "identity" and f"{rel}:{name}" in waivers:
                    continue
                print(f"LEAK {klass}:{name} {rel}", file=sys.stderr)
                worst = max(worst, 1 if klass == "secret" else 2)
    return worst


if __name__ == "__main__":
    sys.exit(main())
