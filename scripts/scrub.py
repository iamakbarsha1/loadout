#!/usr/bin/env python3
"""Redact private values from a publish directory, then fail-closed re-scan.

Usage: scrub.py [--community] [--handle H] <dir>
  --community  git-SHA-length hex and data-URI payloads are left intact and
               reported advisory (non-fatal) instead of fatally redacted.
  --handle H   the contributor's own GitHub handle is preserved as attribution
               (never redacted, never a survivor); other handles still redact.
Exit: 0 clean | 1 secret-shape survivor | 2 unwaived identity survivor
      | 3 .secrets-denylist literal found

Denylist/waiver files are resolved from the repo root (the parent of this
script's directory), NOT the current working directory, so the backstop
works regardless of where the caller runs from. Override with the
LOADOUT_DENYLIST / LOADOUT_WAIVERS environment variables (used by tests).

Known ceilings (hardened over 4 adversarial red-team rounds; residuals are
bounded by the .secrets-denylist backstop AND the mandatory manual publish
gate — this scrubber is defense-in-depth, not the sole control):
  - Pure-numeric secrets (PINs, numeric account/client IDs) are not shape-
    detected: redacting every long number would eat timestamps/counts/ports.
  - Azure-AD-style secrets whose `~`/`.` separators break EVERY alnum run
    under 20 chars can slip the entropy backstop (most are caught by a >=20
    run). Add the real value to .secrets-denylist if you carry one.
  - A secret hand-split into <12-char source string literals (`"ab" + "cd"`)
    is a code construct, not config; not detected.
"""
import math
import os
import re
import sys

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# (name, regex, placeholder, klass) — klass: "secret" always fatal; "identity" waivable.
# Placeholders containing a backreference (\1) redact only the secret VALUE and
# keep surrounding structure (the key, the URL scheme). Order matters: block/
# whole-value patterns run before narrower ones so nothing is half-redacted.
_P = [
    # --- key material: redact the WHOLE armored block, any wrap width (Phase 2 redteam) ---
    ("pem-block",      r"(?s)-----BEGIN[^\n]*?-----.*?-----END[^\n]*?-----", "<REDACTED_PRIVATE_KEY>", "secret"),
    ("pem-header",     r"-----BEGIN[^\n]{0,60}-----",                    "<REDACTED_KEY_HEADER>",  "secret"),
    # key body wrapped/split narrower than the 40-char base64-blob and 20-char
    # entropy floors, with no PEM armor: 3+ consecutive pure-base64 lines.
    ("b64-wrapped",    r"(?m)^(?:[ \t]*[A-Za-z0-9+/]{12,}={0,2}[ \t]*\r?\n){3,}", "<REDACTED_PRIVATE_KEY>\n", "secret"),
    # `openssl rsa -text` / `-pkey -text` dumps: colon-separated hex bytes (8+ bytes,
    # so MAC addresses at 6 bytes don't false-positive). Key material as hex octets.
    ("colon-hex",      r"(?:[0-9a-fA-F]{2}:){7,}[0-9a-fA-F]{2}",          "<REDACTED_HEX>",         "secret"),
    # hexdump / xxd / od key material: space- or comma-separated hex bytes, and
    # C source byte arrays (0xNN, 0xNN, ...). 8+ bytes so short data doesn't trip.
    ("c-byte-array",   r"(?:0x[0-9a-fA-F]{2}[ ,]+){7,}0x[0-9a-fA-F]{2}",  "<REDACTED_HEX>",         "secret"),
    ("spaced-hex",     r"(?:[0-9a-fA-F]{2}[ ,]){7,}[0-9a-fA-F]{2}",       "<REDACTED_HEX>",         "secret"),
    # --- structured, possibly low-entropy secrets ---
    ("uuid",           r"\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b", "<REDACTED_UUID>", "secret"),
    ("aws-akid",       r"\b(?:AKIA|ASIA|AGPA|AIDA|AROA|AIPA|ANPA|ANVA|A3T[A-Z0-9]{2})[0-9A-Z]{12,}\b", "<REDACTED_AWS_KEY>", "secret"),
    ("slack-token",    r"\bxox[baprs]-[0-9A-Za-z-]{10,}\b",              "<REDACTED_TOKEN>",       "secret"),
    ("google-api-key", r"\bAIza[0-9A-Za-z_\-]{35}\b",                    "<REDACTED_API_KEY>",     "secret"),
    ("bearer",         r"(?i)\bbearer\s+[A-Za-z0-9._\-]{16,}",           "Bearer <REDACTED_TOKEN>", "secret"),
    ("http-basic",     r"(?i)\bBasic\s+[A-Za-z0-9+/]{8,}={0,2}",          "Basic <REDACTED_CREDS>", "secret"),
    # username is OPTIONAL so scheme://:password@host (Redis/AMQP AUTH form) is caught,
    # and it is host-format independent (dotless Docker/K8s service names included).
    # scheme is case-insensitive (Redis:// is valid); password runs to the LAST '@'
    # in the run, so passwords containing '/', '.', or a raw '@' are fully redacted.
    ("url-basic-auth", r"\b([A-Za-z][A-Za-z0-9+.\-]*://)[^\s]*?:[^\s]*@",  r"\1<REDACTED_CREDS>@",   "secret"),
    # multi-word phrase secrets (unquoted, space-separated): redact to end of line.
    ("phrase-secret",  r"(?im)^(\s*(?:mnemonic|passphrase|seed[ _]?phrase|recovery[ _]?phrase|secret[ _]?phrase)\s*[:=]\s*)(.+)$", r"\1<REDACTED_SECRET>", "secret"),
    # key may carry an underscore/dot prefix (DB_PASSWORD) and a JSON-quoted key
    # ("password":); value may be a quoted multi-word span (seed phrases) or a bare token.
    ("secret-assign",  r'''(?i)([\w.\-]*(?:passphrase|passcode|password|passwd|credential|apikey|api[_-]?key|access[_-]?key|secret[_-]?key|client[_-]?secret|auth[_-]?token|access[_-]?token|refresh[_-]?token|mnemonic|secret|token|pwd|pass))(["']?\s*[:=]\s*)("[^"\n]{4,}"|'[^'\n]{4,}'|[^\s"',}]{4,})''', r"\1\2<REDACTED_SECRET>", "secret"),
    # credential files (.netrc / .pgpass style): space-separated `password <value>` at line start.
    ("netrc-pass",     r"(?im)^(\s*(?:password|passwd|account)\s+)(\S+)", r"\1<REDACTED_SECRET>",   "secret"),
    # --- high-entropy / well-known token shapes ---
    ("api-key",        r"(?<![A-Za-z0-9])sk-(?:ant-)?[A-Za-z0-9_-]{20,}", "<REDACTED_API_KEY>",    "secret"),
    ("gh-token",       r"\bgh[pousr]_[A-Za-z0-9]{30,}\b",                 "<REDACTED_GH_TOKEN>",    "secret"),
    ("jwt",            r"\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b", "<REDACTED_TOKEN>", "secret"),
    ("base64-blob",    r"\b[A-Za-z0-9+/]{40,}={0,2}\b",                   "<REDACTED_TOKEN>",       "secret"),
    # no word boundaries (a leading '_' as in dop_v1_<64hex> defeats \b), case-
    # insensitive, floor 20: uppercase/20-31-char hex slips the entropy backstop.
    ("long-hex",       r"[0-9a-fA-F]{20,}",                              "<REDACTED_HEX>",         "secret"),
    ("org-email",      r"[A-Za-z0-9._%+-]+@cardioone\.com",              "<ORG_EMAIL>",            "secret"),
    ("email",          r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}", "<EMAIL>",              "secret"),
    # --- identity / project (waivable) ---
    ("gh-host-alias",  r"github\.com-(?:work|personal|cardioone|[A-Za-z0-9._-]+)", "github.com-<CONTEXT>", "identity"),
    ("gh-handle",      r"\biamakbarsha[0-9]\b",                          "<GH_HANDLE>",            "identity"),
    ("home-path",      r"/Users/[^/\"'\s]+",                             "$HOME",                  "identity"),
    ("org-name",       r"(?i)\bcardioone\b",                            "<ORG>",                  "identity"),
    ("cli-proxy",      r"(?i)(?:\brtk\b|rtk-ai/rtk|rust token killer)",  "<CLI_PROXY>",            "identity"),
    ("project-name",   r"(?i)\b(?:cortex|nodeterm|tradingview-mcp-jackson|claude-work|claude-personal)\b", "<PROJECT>", "identity"),
]
# Binary media that is legitimately publishable and cannot hide text secrets to
# scrub. Any OTHER binary (a NUL-framed file that may wrap a readable key —
# SQLite/keyring/.swp/.der/.p12) fails closed, since is_text() can't scan it.
SAFE_BINARY_EXT = {".png", ".jpg", ".jpeg", ".gif", ".ico", ".webp", ".bmp",
                   ".woff", ".woff2", ".ttf", ".otf", ".pdf", ".mp4", ".mov", ".webm"}

PATTERNS = [(n, re.compile(rx), ph, k) for (n, rx, ph, k) in _P]
# Literal placeholders (exclude backref replacements, which contain "\").
PLACEHOLDERS = {ph for (_, _, ph, _) in _P if "\\" not in ph} | {"$HOME"}

# --- community/advisory mode (opt-in; strict mode never touches these) ---
# Two shapes are overwhelmingly legitimate content, not secrets. In --community
# mode they are left INTACT (redacting a git SHA corrupts a real reference) and
# reported as advisory (klass "identity", non-fatal), so the human confirms them
# in submit's diff instead of the run hard-aborting.
GIT_SHA = re.compile(r"\b[0-9a-f]{40}\b|\b[0-9a-f]{64}\b")   # full lowercase SHA-1/256 only
DATA_URI = re.compile(r"data:[^;,\s]*;base64,[A-Za-z0-9+/]+={0,2}")
# ponytail: advisory ceiling — a real 40/64-char lowercase-hex secret, or a
# secret smuggled as a data-URI payload, is left intact client-side. Acceptable
# ONLY because community mode is client-side advisory and strict CI re-scrub
# (Phase 5) redacts them fatally, with a human reviewing every PR.
_MASK = "￿CM{}￿"   # U+FFFF noncharacter: matched by no pattern, breaks runs


def _sub_with(rx, ph, text, preserve):
    """rx.sub(ph, text), but never rewrite a whole match equal to a preserved
    handle. With an empty preserve set this is byte-for-byte the old rx.sub."""
    if not preserve:
        return rx.sub(ph, text)
    return rx.sub(lambda m: m.group(0) if m.group(0) in preserve else m.expand(ph), text)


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


def redact(text, community=False, preserve=frozenset()):
    masks = []
    if community:
        # Mask git-SHAs and data-URI payloads out before redaction so no pattern
        # can rewrite them, then restore verbatim afterwards.
        def _mask(m):
            masks.append(m.group(0))
            return _MASK.format(len(masks) - 1)
        text = GIT_SHA.sub(_mask, DATA_URI.sub(_mask, text))
    for _, rx, ph, _ in PATTERNS:
        text = _sub_with(rx, ph, text, preserve)
    for idx, orig in enumerate(masks):
        text = text.replace(_MASK.format(idx), orig)
    return text


def _is_redacted(s):
    """A rescan match that already contains a redaction marker is not a leak.

    Value-redacting patterns (secret-assign, url-basic-auth) leave the key or
    scheme in place, so their post-redaction text still matches the pattern —
    this stops that from being flagged as a survivor.
    """
    if "<REDACTED" in s:
        return True
    return any(ph in s for ph in PLACEHOLDERS)


def _looks_identifier(tok):
    """Word-joined identifiers/paths (gsd-context-monitor, anthropics/claude-...)
    have entropy just over 4.0 from their separators but are not secrets. A real
    high-entropy secret is never a run of pure-alphabetic dictionary segments."""
    parts = [p for p in re.split(r"[/_.\-]", tok) if p]
    return len(parts) >= 2 and all(p.isalpha() for p in parts)


def rescan(text, community=False, preserve=frozenset()):
    """Return list of (klass, name) survivors."""
    hits = []
    scan = text
    if community:
        # Intact git-SHAs / data-URIs become advisory (identity) findings, and are
        # removed from the text scanned for secrets so long-hex/base64-blob and the
        # entropy backstop don't re-flag them as fatal.
        hits += [("identity", "git-sha")] * len(GIT_SHA.findall(text))
        hits += [("identity", "data-uri")] * len(DATA_URI.findall(text))
        scan = GIT_SHA.sub(" ", DATA_URI.sub(" ", text))
    for name, rx, ph, klass in PATTERNS:
        for m in rx.finditer(scan):
            if _is_redacted(m.group(0)) or m.group(0) in preserve:
                continue
            hits.append((klass, name))
    # entropy backstop: long opaque runs the shape-regexes missed
    for tok in re.findall(r"[A-Za-z0-9_\-+/]{20,}", scan):
        if tok.startswith("<REDACTED") or tok in PLACEHOLDERS or tok in preserve or _looks_identifier(tok):
            continue
        if entropy(tok) > 4.0:
            hits.append(("secret", "high-entropy"))
    return hits


def _load_lines(env_var, default_name):
    path = os.environ.get(env_var) or os.path.join(REPO_ROOT, default_name)
    if os.path.exists(path):
        return [ln.strip() for ln in open(path, encoding="utf-8", errors="replace") if ln.strip()]
    return []


def _usage():
    print("usage: scrub.py [--community] [--handle H] <dir>", file=sys.stderr)


def main():
    community = False
    handle = None
    positional = []
    args = sys.argv[1:]
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--community":
            community = True
        elif a == "--handle":
            i += 1
            if i >= len(args):
                _usage()
                return 3
            handle = args[i]
        elif a.startswith("--handle="):
            handle = a.split("=", 1)[1]
        elif a.startswith("-"):
            _usage()
            return 3
        else:
            positional.append(a)
        i += 1
    if len(positional) != 1:
        _usage()
        return 3
    root = positional[0]
    preserve = frozenset([handle]) if handle else frozenset()
    denylist = _load_lines("LOADOUT_DENYLIST", ".secrets-denylist")
    waivers = set(_load_lines("LOADOUT_WAIVERS", ".scrub-waivers"))

    worst = 0
    for dpath, _, files in os.walk(root):
        for fn in files:
            fp = os.path.join(dpath, fn)
            if not is_text(fp):
                rel = os.path.relpath(fp, root)
                if os.path.splitext(fp)[1].lower() in SAFE_BINARY_EXT:
                    print(f"WARN binary-media-skipped {rel}", file=sys.stderr)
                else:
                    # A NUL-framed file may wrap a readable key (SQLite/.swp/.der);
                    # is_text() can't scan it, so fail closed rather than ship it.
                    print(f"LEAK binary-unscrubbable {rel}", file=sys.stderr)
                    worst = max(worst, 2)
                continue
            text = open(fp, encoding="utf-8", errors="replace").read()
            text = redact(text, community=community, preserve=preserve)
            open(fp, "w", encoding="utf-8").write(text)
            rel = os.path.relpath(fp, root)
            # denylist backstop (real values, out-of-band)
            for val in denylist:
                if val and val in text:
                    print(f"LEAK denylist {rel}", file=sys.stderr)
                    worst = max(worst, 3)
            for klass, name in rescan(text, community=community, preserve=preserve):
                if klass == "identity" and f"{rel}:{name}" in waivers:
                    continue
                print(f"LEAK {klass}:{name} {rel}", file=sys.stderr)
                worst = max(worst, 1 if klass == "secret" else 2)
    return worst


if __name__ == "__main__":
    sys.exit(main())
