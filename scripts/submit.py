#!/usr/bin/env python3
"""loadout submit — publish your Claude Code setup safely, in one flow.

  pick items from ~/.claude -> scrub a COPY (never in place) -> show the
  redaction diff -> confirm -> land under contributors/<handle>/ -> open a PR.

Client-side scrub is ADVISORY UX, not the security boundary: the strict CI
re-scrub (Phase 5) plus human review is. Re-running updates the same
branch/PR, never a duplicate.

  python3 scripts/submit.py [--handle H] [--print] [--yes] [--bundle NAME]
  python3 scripts/submit.py add <src> --category CAT --id ID [--handle H]
          [--staging DIR] [--event E] [--matcher M] [--bundle NAME]
  python3 scripts/submit.py --help

Env (tests): LOADOUT_ROOT (repo root), CLAUDE_HOME (source of items),
GH (path to gh / a mock), SUBMIT_STAGING (fixed staging dir),
SUBMIT_NONINTERACTIVE=1 (skip the picker; operate on existing staging).
Stdlib only — no pip deps.
"""
import difflib
import json
import os
import shutil
import subprocess
import sys
import tempfile

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
SCRUB = os.path.join(SCRIPT_DIR, "scrub.py")
CATEGORIES = ("config", "skills", "hooks", "mcp", "plugins")
# Never READ these for publishing (secrets / churn / noise). Mirrors sources.json.
CONFIG_EXCLUDE = {".credentials.json", ".claude.json", "history.jsonl"}


def repo_root():
    return os.environ.get("LOADOUT_ROOT") or os.path.dirname(SCRIPT_DIR)


def claude_home():
    return os.environ.get("CLAUDE_HOME") or os.path.expanduser("~/.claude")


def _run(argv, cwd=None):
    """Run a command, return (rc, stdout, stderr). Never raises on non-zero."""
    p = subprocess.run(argv, cwd=cwd, capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr


# --------------------------------------------------------------------------
# pure, testable core
# --------------------------------------------------------------------------
def resolve_handle(explicit, gh):
    """--handle H, else `gh api user`, else error. Must be the GitHub login:
    it names contributors/<handle>/ and (Phase 5) must equal the PR author."""
    if explicit:
        return explicit
    if gh and shutil.which(gh):
        rc, out, _ = _run([gh, "api", "user", "--jq", ".login"])
        if rc == 0 and out.strip():
            return out.strip()
    raise SystemExit("submit: cannot resolve handle — pass --handle <your-github-login>")


def parse_owner_repo(url):
    """git@host:owner/repo.git or https://host/owner/repo.git -> 'owner/repo'."""
    url = url.strip()
    if url.endswith(".git"):
        url = url[:-4]
    if "://" in url:
        path = url.split("://", 1)[1].split("/", 1)[1] if "/" in url.split("://", 1)[1] else ""
    elif ":" in url:                      # scp-style git@host:owner/repo
        path = url.split(":", 1)[1]
    else:
        path = url
    parts = [p for p in path.strip("/").split("/") if p]
    return "/".join(parts[-2:]) if len(parts) >= 2 else path


def plan_pr(handle, upstream, gh_ok, print_mode, pr_exists):
    """Pure PR planner. Returns {'mode', and 'argv' or 'url'}.

    gh + auth + no PR  -> create.   gh + existing PR -> update (push only, no
    second PR = idempotency).   --print or no gh -> print a compare URL.
    """
    head = f"submit/{handle}"
    compare_url = f"https://github.com/{upstream}/compare/main...{head}?expand=1"
    if print_mode or not gh_ok:
        return {"mode": "print", "url": compare_url}
    if pr_exists:
        return {"mode": "update", "url": compare_url}
    return {"mode": "create", "argv": [
        "pr", "create", "--base", "main", "--head", head,
        "--title", f"submit: {handle} Claude Code setup",
        "--body", (f"Adds `contributors/{handle}/`. Client-scrubbed (advisory); "
                   "CI re-scrubs strict and a human reviews before merge."),
    ]}


def parse_findings(stderr):
    """scrub stderr `LEAK <klass>:<name> <file>` / `LEAK <kind> <file>` lines
    -> (secret_findings, advisory_findings). denylist/binary/secret block;
    identity is advisory (confirm-only)."""
    secret, advisory = [], []
    for ln in stderr.splitlines():
        if not ln.startswith("LEAK "):
            continue
        rest = ln[5:]
        if rest.startswith("identity:"):
            advisory.append(rest)
        else:                              # secret:*, denylist, binary-unscrubbable
            secret.append(rest)
    return secret, advisory


# --------------------------------------------------------------------------
# staging (into a temp tree that mirrors contributors/<handle>/)
# --------------------------------------------------------------------------
def _item_dir(stg, handle, category, item_id):
    return os.path.join(stg, "contributors", handle, "catalog", category, item_id)


def write_stub_item_md(dest, item_id, category):
    body = (
        "---\n"
        f"name: {item_id}\n"
        f"category: {category}\n"
        "source-url: self\n"
        "---\n\n"
        "## Why I use it\n"
        "<!-- one line: why this earns a slot in your loadout -->\n\n"
        "## Payload\n"
        "See the files in this folder.\n"
    )
    with open(os.path.join(dest, "item.md"), "w", encoding="utf-8") as f:
        f.write(body)


def stage_item(stg, handle, category, item_id, src, event=None, matcher=None):
    """Copy ONE item from a ~/.claude path into the staging tree. Read-only on
    the source. Writes a stub item.md + category-specific scaffold."""
    if category not in CATEGORIES:
        raise SystemExit(f"submit: unknown category {category!r} (want {'/'.join(CATEGORIES)})")
    dest = _item_dir(stg, handle, category, item_id)
    os.makedirs(dest, exist_ok=True)
    payload_name = os.path.basename(os.path.normpath(src))
    if os.path.isdir(src):
        shutil.copytree(src, dest, dirs_exist_ok=True)      # contents into the item dir
    elif os.path.isfile(src):
        shutil.copy2(src, os.path.join(dest, payload_name))  # copy, never move
    else:
        raise SystemExit(f"submit: no such source: {src}")
    write_stub_item_md(dest, item_id, category)

    if category == "config" and os.path.isfile(src):
        # snippet.md = the text a user appends to their CLAUDE.md / config.
        with open(src, encoding="utf-8", errors="replace") as f:
            payload = f.read()
        with open(os.path.join(dest, "snippet.md"), "w", encoding="utf-8") as f:
            f.write(payload if payload.endswith("\n") else payload + "\n")
    elif category == "hooks" and os.path.isfile(src):
        # snippet.json the installer understands (see test-catalog.sh rules).
        snippet = {
            "event": event or "PreToolUse",
            "marker": payload_name,
            "script": payload_name,
            "group": {
                "matcher": matcher or "Bash",
                "hooks": [{"type": "command",
                           "command": f'bash "__HOOKDIR__/{payload_name}"'}],
            },
        }
        with open(os.path.join(dest, "snippet.json"), "w", encoding="utf-8") as f:
            json.dump(snippet, f, indent=2)
    elif category == "mcp" and os.path.isfile(src):
        if payload_name != "mcp.json":
            shutil.copy2(src, os.path.join(dest, "mcp.json"))
    return dest


def _bundle_path(stg, handle, name):
    return os.path.join(stg, "contributors", handle, "bundles", f"{name}.json")


def add_to_bundle(stg, handle, name, description, category, item_id, plugin_ref=None):
    """Create/update bundles/<name>.json, adding this item to the right list.
    Passes test-config.sh bundle rules (name, description, plugins/hooks/config)."""
    path = _bundle_path(stg, handle, name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            b = json.load(f)
    else:
        b = {"name": name, "description": description or f"{handle}'s {name} bundle",
             "plugins": [], "hooks": [], "config": []}
    if description:
        b["description"] = description
    if category == "hooks":
        if item_id not in b["hooks"]:
            b["hooks"].append(item_id)
    elif category == "plugins" and plugin_ref:
        if plugin_ref not in b["plugins"]:
            b["plugins"].append(plugin_ref)
    else:                                  # config (and anything installer-mergeable)
        if item_id not in b["config"]:
            b["config"].append(item_id)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(b, f, indent=2)
    return path


# --------------------------------------------------------------------------
# scrub-copy + diff (advisory)
# --------------------------------------------------------------------------
def scrub_copy(stg, handle):
    """Snapshot the staging tree, scrub it in place (--community --handle),
    return (rc, diffs, secret_findings, advisory_findings). scrub.py is only
    ever pointed at this temp tree — never ~/.claude, never the live repo."""
    orig = stg + ".orig"
    if os.path.exists(orig):
        shutil.rmtree(orig)
    shutil.copytree(stg, orig)
    rc, _, err = _run([sys.executable, SCRUB, "--community", "--handle", handle, stg])
    secret, advisory = parse_findings(err)
    diffs = []
    for dpath, _, files in os.walk(stg):
        for fn in files:
            new = os.path.join(dpath, fn)
            rel = os.path.relpath(new, stg)
            old = os.path.join(orig, rel)
            if not os.path.isfile(old):
                continue
            a = _read(old)
            b = _read(new)
            if a != b:
                diffs.append("".join(difflib.unified_diff(
                    a.splitlines(keepends=True), b.splitlines(keepends=True),
                    fromfile=f"a/{rel}", tofile=f"b/{rel}")))
    shutil.rmtree(orig)
    return rc, diffs, secret, advisory


def _read(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


# --------------------------------------------------------------------------
# land + PR
# --------------------------------------------------------------------------
def _gh_ok(gh, print_mode):
    if print_mode or not gh or not shutil.which(gh):
        return False
    rc, _, _ = _run([gh, "auth", "status"])
    return rc == 0


def land_and_pr(root, stg, handle, gh, print_mode):
    """Copy scrubbed staging into the repo, branch, commit, and open/refresh a
    PR. The ONLY write into the repo. Returns the PR plan that was executed."""
    src = os.path.join(stg, "contributors", handle)
    dst = os.path.join(root, "contributors", handle)
    if os.path.exists(dst):
        shutil.rmtree(dst)
    shutil.copytree(src, dst)

    head = f"submit/{handle}"
    _run(["git", "-C", root, "checkout", "-B", head])
    _run(["git", "-C", root, "add", os.path.join("contributors", handle)])
    _run(["git", "-C", root, "commit", "-m", f"submit: {handle} Claude Code setup"])

    rc, remote, _ = _run(["git", "-C", root, "remote", "get-url", "origin"])
    upstream = parse_owner_repo(remote) if rc == 0 else f"OWNER/{os.path.basename(root)}"

    gh_ok = _gh_ok(gh, print_mode)
    pr_exists = False
    if gh_ok:
        rc, out, _ = _run([gh, "pr", "list", "--head", head, "--state", "open"])
        pr_exists = rc == 0 and bool(out.strip())

    plan = plan_pr(handle, upstream, gh_ok, print_mode, pr_exists)
    # push if we can; harmless / best-effort in print mode. SUBMIT_NO_PUSH lets
    # tests exercise the flow offline (the mock PR state stands in for the push).
    if not os.environ.get("SUBMIT_NO_PUSH"):
        _run(["git", "-C", root, "push", "-u", "origin", head])
    if plan["mode"] == "create":
        _run([gh] + plan["argv"], cwd=root)
        print(f"Opened PR for {head}.")
    elif plan["mode"] == "update":
        print(f"Updated existing PR for {head} (pushed; no duplicate).")
    else:
        print("Open a PR in your browser:")
        print("  " + plan["url"])
    return plan


# --------------------------------------------------------------------------
# discovery + interactive picker
# --------------------------------------------------------------------------
def discover(home):
    """Walk ~/.claude and classify publishable candidates. Returns a list of
    {category, id, src} dicts. Read-only."""
    out = []
    # config: top-level publishable files, minus the hard denylist.
    for fn in sorted(os.listdir(home)) if os.path.isdir(home) else []:
        p = os.path.join(home, fn)
        if not os.path.isfile(p):
            continue
        if fn in CONFIG_EXCLUDE or fn.endswith((".log", ".bak")) or ".bak" in fn:
            continue
        if fn.endswith((".md", ".json", ".sh")):
            out.append({"category": "config", "id": _slug(fn), "src": p})
    # skills: each skills/<name>/ dir
    for base in ("skills",):
        d = os.path.join(home, base)
        if os.path.isdir(d):
            for name in sorted(os.listdir(d)):
                sp = os.path.join(d, name)
                if os.path.isdir(sp):
                    out.append({"category": "skills", "id": _slug(name), "src": sp})
    # hooks: scripts under hooks/
    hd = os.path.join(home, "hooks")
    if os.path.isdir(hd):
        for name in sorted(os.listdir(hd)):
            sp = os.path.join(hd, name)
            if os.path.isfile(sp):
                out.append({"category": "hooks", "id": _slug(os.path.splitext(name)[0]), "src": sp})
    # mcp: .mcp.json (whole file staged; servers split is left to the human)
    mp = os.path.join(home, ".mcp.json")
    if os.path.isfile(mp):
        out.append({"category": "mcp", "id": "mcp-servers", "src": mp})
    return out


def _slug(name):
    return name.rsplit(".", 1)[0].replace("_", "-").replace(" ", "-").lower()


def pick(candidates):
    """Numbered multi-select. Returns the chosen subset. Empty input = none."""
    print("\nDiscovered items in your ~/.claude:\n")
    for i, c in enumerate(candidates, 1):
        print(f"  {i:>3}  [{c['category']:<7}] {c['id']}")
    raw = input("\nPick numbers to publish (space/comma separated, blank = cancel): ").strip()
    if not raw:
        return []
    idx = {int(x) for x in raw.replace(",", " ").split() if x.isdigit()}
    return [c for i, c in enumerate(candidates, 1) if i in idx]


# --------------------------------------------------------------------------
# commands
# --------------------------------------------------------------------------
def cmd_add(args):
    opts = _parse_opts(args, flags={"staging", "handle", "category", "id",
                                    "event", "matcher", "bundle", "bundle-desc"})
    src = opts.get("_pos0")
    if not src or not opts.get("category") or not opts.get("id"):
        raise SystemExit("usage: submit.py add <src> --category CAT --id ID [--handle H] [--staging DIR]")
    handle = resolve_handle(opts.get("handle"), os.environ.get("GH", "gh"))
    stg = opts.get("staging") or os.environ.get("SUBMIT_STAGING") or tempfile.mkdtemp(prefix="loadout-submit-")
    dest = stage_item(stg, handle, opts["category"], opts["id"], src,
                      event=opts.get("event"), matcher=opts.get("matcher"))
    if opts.get("bundle"):
        add_to_bundle(stg, handle, opts["bundle"], opts.get("bundle-desc"),
                      opts["category"], opts["id"])
    print(f"Staged {opts['category']}/{opts['id']} -> {dest}")
    print(f"Staging dir: {stg}")
    return 0


def cmd_submit(args):
    opts = _parse_opts(args, flags={"handle", "bundle"},
                       bools={"print", "yes"})
    root = repo_root()
    gh = os.environ.get("GH", "gh")
    handle = resolve_handle(opts.get("handle"), gh)
    stg = os.environ.get("SUBMIT_STAGING") or tempfile.mkdtemp(prefix="loadout-submit-")

    staged_root = os.path.join(stg, "contributors", handle)
    have_staged = os.path.isdir(staged_root) and os.listdir(staged_root)
    interactive = sys.stdin.isatty() and not opts.get("yes") \
        and not os.environ.get("SUBMIT_NONINTERACTIVE")

    if interactive and not have_staged:
        chosen = pick(discover(claude_home()))
        if not chosen:
            print("Nothing picked. Aborted; nothing written.")
            return 0
        for c in chosen:
            stage_item(stg, handle, c["category"], c["id"], c["src"])
        _maybe_bundle(stg, handle, chosen, opts.get("bundle"))
    elif not have_staged:
        raise SystemExit("submit: nothing staged (run `submit add ...` first, or run interactively)")

    rc, diffs, secret, advisory = scrub_copy(stg, handle)
    for d in diffs:
        sys.stdout.write(d)
    if secret:
        print("\nREFUSING to submit — secret-shape survivors the scrubber could "
              "not safely redact:", file=sys.stderr)
        for s in secret:
            print(f"  ! {s}", file=sys.stderr)
        print("Fix these in your source, then re-run. Nothing was written or "
              "committed.", file=sys.stderr)
        return 1
    if advisory:
        print("\nAdvisory (left intact — confirm these are safe to publish):")
        for a in advisory:
            print(f"  ~ {a}")

    if not opts.get("yes"):
        if input("\nPublish these to contributors/ and open a PR? [y/N] ").strip().lower() != "y":
            print("Aborted; nothing written.")
            return 0

    land_and_pr(root, stg, handle, gh, print_mode=bool(opts.get("print")))
    return 0


def _maybe_bundle(stg, handle, chosen, preset):
    if sys.stdin.isatty():
        ans = input("\nBundle these into an installable bundle? [y/N] ").strip().lower()
        if ans != "y":
            return
    elif not preset:
        return
    name = preset or input("Bundle name: ").strip()
    if not name:
        return
    desc = input("Bundle description: ").strip() if sys.stdin.isatty() else ""
    for c in chosen:
        if c["category"] in ("config", "hooks"):
            add_to_bundle(stg, handle, name, desc, c["category"], c["id"])


def _parse_opts(args, flags=(), bools=()):
    """Tiny arg parser: --k v for flags, --k for bools, first bare word -> _pos0."""
    out, i, pos = {}, 0, 0
    while i < len(args):
        a = args[i]
        if a.startswith("--"):
            key = a[2:]
            if "=" in key:
                k, v = key.split("=", 1)
                out[k] = v
            elif key in bools:
                out[key] = True
            elif key in flags:
                i += 1
                out[key] = args[i] if i < len(args) else ""
            else:
                raise SystemExit(f"submit: unknown option --{key}")
        else:
            out[f"_pos{pos}"] = a
            pos += 1
        i += 1
    return out


def main(argv):
    if not argv or argv[0] in ("-h", "--help", "help"):
        print(__doc__)
        return 0
    if argv[0] == "add":
        return cmd_add(argv[1:])
    return cmd_submit(argv)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
