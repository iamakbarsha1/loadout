#!/usr/bin/env python3
"""loadout CI gate — annotate a PR; never merge. Human review is required.

On every PR the workflow runs `gate.py check`, which over the changed files:
  - STRICT re-scrubs each touched contributors/<handle>/ (fail-closed): a
    secret survivor fails the check. The client scrub is advisory and
    skippable; this is the boundary.
  - own-dir-only: a contributor PR may touch ONLY its author's
    contributors/<author>/ (editing anyone else's namespace fails).
  - typosquat: the new handle must not be confusingly close to an existing one.
  - capability report: flags network / eval / secret-path / permission-bypass
    shapes in submitted hooks & config (advisory annotations for the reviewer).

Hard failures (exit 1): strict scrub survivor, own-dir violation.
Advisory (warnings/notices, exit unaffected): typosquat, capability findings,
and "strict would redact" spans (git-SHA / data-URI-shaped values).

Subcommands (also used by test/test-gate.sh):
  gate.py check [--author LOGIN] [--base-ref main]
  gate.py own-dir --author LOGIN <file>...
  gate.py typosquat <handle> --against a,b,c
  gate.py capability <path>...
  gate.py scrub <dir>            # strict re-scrub, fail-closed

Env: LOADOUT_ROOT (repo root), PR_AUTHOR, GATE_CHANGED_FILES (newline list;
tests inject this to avoid git). Stdlib only.
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
SCRUB = os.path.join(SCRIPT_DIR, "scrub.py")
CONTRIB = "contributors/"


def repo_root():
    return os.environ.get("LOADOUT_ROOT") or os.path.dirname(SCRIPT_DIR)


def _run(argv, cwd=None):
    p = subprocess.run(argv, cwd=cwd, capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr


# --- GitHub Actions annotations (also readable in plain logs) ---
def _ann(level, msg, file=None, line=None):
    loc = ""
    if file:
        loc = f" file={file}"
        if line:
            loc += f",line={line}"
    print(f"::{level}{loc}::{msg}")


# --------------------------------------------------------------------------
# pure helpers
# --------------------------------------------------------------------------
def changed_handles(files):
    """Set of <handle> for paths under contributors/<handle>/..."""
    out = set()
    for f in files:
        if f.startswith(CONTRIB):
            rest = f[len(CONTRIB):].split("/", 1)
            if rest and rest[0]:
                out.add(rest[0])
    return out


def own_dir_violations(author, files):
    """A PR that touches contributors/ at all must touch ONLY the author's own
    dir. Returns the offending paths (empty = clean). Infra PRs that touch no
    contributors/ path are exempt (the rule is for contributor submissions)."""
    if not any(f.startswith(CONTRIB) for f in files):
        return []
    prefix = f"{CONTRIB}{author}/"
    return [f for f in files if not f.startswith(prefix)]


def levenshtein(a, b):
    if a == b:
        return 0
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i]
        for j, cb in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca != cb)))
        prev = cur
    return prev[-1]


_CONFUSE = str.maketrans({"0": "o", "1": "l", "3": "e", "4": "a", "5": "s",
                          "7": "t", "8": "b", "i": "l", "|": "l"})


def _norm_confusable(s):
    return s.lower().translate(_CONFUSE)


def typosquat_matches(handle, existing):
    """Existing handles the new one is confusingly close to (edit distance <=1,
    or identical after confusable-character normalization)."""
    out = []
    for e in existing:
        if e == handle:
            continue
        d = levenshtein(handle.lower(), e.lower())
        if d <= 1:
            out.append((e, f"edit distance {d} from existing handle '{e}'"))
        elif _norm_confusable(handle) == _norm_confusable(e):
            out.append((e, f"confusable with existing handle '{e}' (lookalike chars)"))
    return out


# submitted hooks/config are the executable/instruction surface — flag risky shapes.
_CAP = [
    ("network", re.compile(r"\b(curl|wget|ncat|nc)\b|/dev/tcp/|\burllib\b|requests\.(get|post)|\bfetch\s*\(|Invoke-WebRequest|\bscp\b", re.I)),
    ("eval", re.compile(r"\beval\b|\bexec\b|base64\s+(-d|--decode)|\|\s*(ba)?sh\b|\bpython[0-9]?\s+-c\b|\bnode\s+-e\b|\bperl\s+-e\b", re.I)),
    ("secret-path", re.compile(r"\.ssh/|\bid_rsa\b|\.aws/credentials|\.netrc\b|\.pgpass\b|\.claude/\.credentials|credentials\.json|GITHUB_TOKEN|AWS_SECRET|security\s+find-generic-password|(?<![\w.])\.env\b", re.I)),
    ("permission-bypass", re.compile(r"\bsudo\b|chmod\s+777|--dangerously|--no-verify|bypassPermissions|rm\s+-rf\s+/|disable.{0,12}hook", re.I)),
]


def scan_capabilities(text, filename):
    """List of (category, matched, lineno) risky shapes in one file's text."""
    hits = []
    for lineno, line in enumerate(text.splitlines(), 1):
        for cat, rx in _CAP:
            m = rx.search(line)
            if m:
                hits.append((cat, m.group(0), lineno))
    return hits


def strict_scrub_check(path):
    """Strict-scrub a COPY of `path`. Returns (rc, changed_rel_files).
    rc != 0  -> a secret survived (hard fail).
    changed  -> strict redacted something the submitter kept (git-SHA / data-URI
                shaped); advisory for the human. Never mutates the real tree."""
    tmp = tempfile.mkdtemp(prefix="loadout-gate-")
    dst = os.path.join(tmp, "t")
    shutil.copytree(path, dst)
    before = _snapshot(dst)
    rc, _, _ = _run([sys.executable, SCRUB, dst])
    after = _snapshot(dst)
    changed = sorted(k for k in before if before[k] != after.get(k))
    shutil.rmtree(tmp)
    return rc, changed


def _snapshot(root):
    out = {}
    for dpath, _, files in os.walk(root):
        for fn in files:
            fp = os.path.join(dpath, fn)
            try:
                with open(fp, encoding="utf-8", errors="replace") as f:
                    out[os.path.relpath(fp, root)] = f.read()
            except OSError:
                out[os.path.relpath(fp, root)] = None
    return out


def _text_files(root):
    for dpath, _, files in os.walk(root):
        for fn in files:
            fp = os.path.join(dpath, fn)
            try:
                with open(fp, "rb") as f:
                    if b"\0" in f.read(4096):
                        continue
                yield fp
            except OSError:
                continue


# --------------------------------------------------------------------------
# subcommands
# --------------------------------------------------------------------------
def _changed_files(base_ref):
    env = os.environ.get("GATE_CHANGED_FILES")
    if env is not None:
        return [ln.strip() for ln in env.splitlines() if ln.strip()]
    root = repo_root()
    rc, out, _ = _run(["git", "-C", root, "diff", "--name-only", f"origin/{base_ref}...HEAD"])
    if rc != 0:
        rc, out, _ = _run(["git", "-C", root, "diff", "--name-only", f"{base_ref}...HEAD"])
    return [ln.strip() for ln in out.splitlines() if ln.strip()]


def cmd_check(opts):
    root = repo_root()
    author = opts.get("author") or os.environ.get("PR_AUTHOR")
    if not author:
        _ann("error", "gate: PR author unknown (pass --author or set PR_AUTHOR)")
        return 1
    base_ref = opts.get("base-ref") or os.environ.get("GITHUB_BASE_REF") or "main"
    files = _changed_files(base_ref)
    hard_fail = False

    # 1) own-dir-only
    violations = own_dir_violations(author, files)
    for f in violations:
        _ann("error", f"own-dir-only: PR by '{author}' must not touch '{f}' "
                      f"(only contributors/{author}/ is allowed)", file=f)
    if violations:
        hard_fail = True

    handles = changed_handles(files)
    # 2) typosquat (only for the author's own new dir vs other existing handles)
    existing = [d for d in _existing_handles(root) if d != author]
    for e, why in typosquat_matches(author, existing):
        _ann("warning", f"possible typosquat: handle '{author}' is {why}. Review before merge.")

    # 3) strict re-scrub + 4) capability, per touched handle dir present in the tree
    for h in sorted(handles) if handles else ([author] if os.path.isdir(os.path.join(root, CONTRIB, author)) else []):
        hdir = os.path.join(root, CONTRIB, h)
        if not os.path.isdir(hdir):
            continue
        rc, redacted = strict_scrub_check(hdir)
        if rc != 0:
            _ann("error", f"strict scrub found a secret survivor under "
                          f"contributors/{h}/ (rc={rc}). This must be fixed before merge.")
            hard_fail = True
        for rel in redacted:
            _ann("notice", f"strict scrub would redact content in "
                           f"contributors/{h}/{rel} (git-SHA / data-URI shaped) — "
                           f"confirm it is a real reference, not a secret.")
        for fp in _text_files(hdir):
            rel = os.path.relpath(fp, root)
            with open(fp, encoding="utf-8", errors="replace") as f:
                for cat, matched, lineno in scan_capabilities(f.read(), rel):
                    _ann("warning", f"capability[{cat}]: '{matched}' — review this "
                                    f"before merge.", file=rel, line=lineno)

    _ann("notice", "loadout gate is advisory + fail-closed on secrets. It never "
                   "merges — a human must review and merge every PR.")
    if hard_fail:
        print("GATE: FAIL (hard failures above must be resolved).")
        return 1
    print("GATE: PASS (advisory findings, if any, need human review — no auto-merge).")
    return 0


def _existing_handles(root):
    base = os.path.join(root, "contributors")
    if not os.path.isdir(base):
        return []
    return [d for d in os.listdir(base) if os.path.isdir(os.path.join(base, d))]


def cmd_own_dir(opts, pos):
    author = opts.get("author")
    if not author:
        raise SystemExit("usage: gate.py own-dir --author LOGIN <file>...")
    v = own_dir_violations(author, pos)
    for f in v:
        print(f"VIOLATION {f}")
    return 1 if v else 0


def cmd_typosquat(opts, pos):
    if not pos:
        raise SystemExit("usage: gate.py typosquat <handle> --against a,b,c")
    existing = [x for x in (opts.get("against") or "").split(",") if x]
    m = typosquat_matches(pos[0], existing)
    for e, why in m:
        print(f"TYPOSQUAT {e} :: {why}")
    return 1 if m else 0


def cmd_capability(pos):
    n = 0
    for path in pos:
        targets = [path] if os.path.isfile(path) else list(_text_files(path))
        for fp in targets:
            with open(fp, encoding="utf-8", errors="replace") as f:
                for cat, matched, lineno in scan_capabilities(f.read(), fp):
                    print(f"CAP {cat} {fp}:{lineno} {matched}")
                    n += 1
    return 0 if n == 0 else 0        # advisory: reports, never fails


def cmd_scrub(pos):
    if not pos:
        raise SystemExit("usage: gate.py scrub <dir>")
    rc, redacted = strict_scrub_check(pos[0])
    for rel in redacted:
        print(f"REDACTED {rel}")
    print(f"SCRUB rc={rc}")
    return 1 if rc != 0 else 0


def _parse_opts(args, flags=()):
    out, pos = {}, []
    i = 0
    while i < len(args):
        a = args[i]
        if a.startswith("--"):
            key = a[2:]
            if "=" in key:
                k, v = key.split("=", 1)
                out[k] = v
            elif key in flags:
                i += 1
                out[key] = args[i] if i < len(args) else ""
            else:
                raise SystemExit(f"gate: unknown option --{key}")
        else:
            pos.append(a)
        i += 1
    return out, pos


def main(argv):
    if not argv or argv[0] in ("-h", "--help", "help"):
        print(__doc__)
        return 0
    cmd, rest = argv[0], argv[1:]
    if cmd == "check":
        opts, _ = _parse_opts(rest, flags={"author", "base-ref"})
        return cmd_check(opts)
    if cmd == "own-dir":
        opts, pos = _parse_opts(rest, flags={"author"})
        return cmd_own_dir(opts, pos)
    if cmd == "typosquat":
        opts, pos = _parse_opts(rest, flags={"against"})
        return cmd_typosquat(opts, pos)
    if cmd == "capability":
        _, pos = _parse_opts(rest)
        return cmd_capability(pos)
    if cmd == "scrub":
        _, pos = _parse_opts(rest)
        return cmd_scrub(pos)
    raise SystemExit(f"gate: unknown command {cmd!r}")


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
