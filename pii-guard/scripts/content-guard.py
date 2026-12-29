#!/usr/bin/env python3
"""Fail-closed PII and forbidden-content guard for public repository surfaces.

Splits pattern rules into two layers:
  1. PUBLIC_PATTERNS: safe structural/editorial checks (e.g. merge-conflict markers)
     that can be tracked in public repositories.
  2. Private PII patterns: loaded at runtime from `.content-guard-patterns.json`
     (gitignored locally; hydrated in CI from the `CONTENT_GUARD_PATTERNS` secret).

Fails closed (exit 1) if the private pattern file is missing unless
`CONTENT_GUARD_ALLOW_PARTIAL=1` is explicitly set.

All findings report path, line, and label only — never the matched text — so CI
logs remain safe on public repositories.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile

# Safe, repo-generic checks. Consuming repos may append non-sensitive editorial
# rules locally, but must never place literal PII or private identifiers here.
PUBLIC_PATTERNS = [
    ("merge conflict", r"^<{7} |^={7}$|^>{7} ", "unresolved merge conflict markers"),
]

PRIVATE_PATTERNS_FILE = os.environ.get(
    "CONTENT_GUARD_PATTERNS", ".content-guard-patterns.json"
)

SKIP_SUFFIXES = (".png", ".jpg", ".jpeg", ".gif", ".ico", ".docx", ".woff", ".woff2")
SKIP_PATHS = (".github/workflows/", "scripts/content-guard.py")
HUNK_RE = re.compile(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@")


def load_private_patterns():
    """Load private PII patterns from the gitignored dictionary file."""
    if not os.path.exists(PRIVATE_PATTERNS_FILE):
        if os.environ.get("CONTENT_GUARD_ALLOW_PARTIAL") == "1":
            print(
                "::warning::content-guard: private pattern set not found at "
                f"{PRIVATE_PATTERNS_FILE} - running with public patterns only"
            )
            return []
        print(
            f"::error::content-guard: private pattern set not found at "
            f"{PRIVATE_PATTERNS_FILE}. In CI, write it from the "
            f"CONTENT_GUARD_PATTERNS secret. Locally, place your untracked copy "
            f"there. Set CONTENT_GUARD_ALLOW_PARTIAL=1 only if you knowingly "
            f"accept a partial scan."
        )
        sys.exit(1)
    try:
        with open(PRIVATE_PATTERNS_FILE, encoding="utf-8") as fh:
            data = json.load(fh)
        return [
            (entry["label"], entry["pattern"], entry.get("why", ""))
            for entry in data["patterns"]
        ]
    except (ValueError, KeyError, TypeError) as exc:
        print(f"::error::content-guard: private pattern set is malformed - {exc}")
        sys.exit(1)


def skip_path(path):
    return path.lower().endswith(SKIP_SUFFIXES) or any(
        path.startswith(p) or path == p for p in SKIP_PATHS
    )


def tracked_files():
    out = subprocess.run(["git", "ls-files"], capture_output=True, text=True, check=True)
    for f in out.stdout.splitlines():
        if not skip_path(f):
            yield f


def read_text(path):
    if path.lower().endswith(".pdf"):
        try:
            out = subprocess.run(
                ["pdftotext", "-layout", path, "-"],
                capture_output=True,
                text=True,
                check=True,
            )
            return out.stdout
        except (OSError, subprocess.CalledProcessError):
            print(
                f"::error file={path}::cannot extract text - install poppler-utils "
                f"so the guard can scan PDF artefacts"
            )
            sys.exit(1)
    return open(path, encoding="utf-8", errors="replace").read()


def scan_line(findings, seen, path, lineno, line, rules):
    for label, pattern, why, is_private in rules:
        if re.search(pattern, line, re.IGNORECASE | re.MULTILINE):
            key = (path, lineno, label)
            if key not in seen:
                seen.add(key)
                findings.append((path, lineno, label, why, is_private))


def scan_lines(findings, seen, path, lines, rules):
    for lineno, line in enumerate(lines, 1):
        scan_line(findings, seen, path, lineno, line, rules)


def extract_pdf_blob(blob):
    cat = subprocess.run(["git", "cat-file", "blob", blob], capture_output=True)
    if cat.returncode != 0:
        print(f"::error::content-guard: cannot read PDF blob {blob}")
        sys.exit(1)

    fd, temp_path = tempfile.mkstemp(suffix=".pdf")
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(cat.stdout)
        try:
            out = subprocess.run(
                ["pdftotext", "-layout", temp_path, "-"],
                capture_output=True,
                text=True,
                check=True,
            )
            return out.stdout
        except (OSError, subprocess.CalledProcessError):
            print(
                "::error::content-guard: cannot extract text from a committed PDF - "
                "install poppler-utils and treat unreadable PDFs as unsafe"
            )
            sys.exit(1)
    finally:
        try:
            os.unlink(temp_path)
        except OSError:
            pass


def changed_pdf_blobs(commit):
    out = subprocess.run(
        [
            "git",
            "diff-tree",
            "--root",
            "-r",
            "-m",
            "--no-commit-id",
            "--no-renames",
            "--raw",
            "-z",
            commit,
        ],
        capture_output=True,
    )
    if out.returncode != 0:
        print(f"::error::content-guard: cannot list files changed in {commit}")
        sys.exit(1)

    entries = []
    parts = out.stdout.split(b"\0")
    index = 0
    while index + 1 < len(parts):
        meta = parts[index].decode("ascii", errors="replace")
        path = parts[index + 1].decode("utf-8", errors="surrogateescape")
        index += 2
        fields = meta.split()
        if len(fields) < 5:
            continue
        blob, status = fields[3], fields[4]
        if status.startswith("D") or blob == "0" * 40:
            continue
        if path.lower().endswith(".pdf") and not skip_path(path):
            entries.append((path, blob))
    return entries


def scan_pdf_changes(findings, seen, commit, rules, cache):
    scanned = 0
    for path, blob in changed_pdf_blobs(commit):
        if blob not in cache:
            cache[blob] = extract_pdf_blob(blob)
        scan_lines(findings, seen, path, cache[blob].splitlines(), rules)
        scanned += 1
    return scanned


def commits_in_range(git_range):
    out = subprocess.run(
        ["git", "rev-list", "--reverse", git_range],
        capture_output=True,
        text=True,
    )
    if out.returncode != 0:
        print(
            f"::error::content-guard: cannot list commits in {git_range}: "
            f"{out.stderr.strip()}"
        )
        sys.exit(1)
    return [line for line in out.stdout.splitlines() if line]


def scan_commit_range(findings, seen, git_range, rules):
    commits = commits_in_range(git_range)
    pdf_cache = {}
    pdf_count = 0
    for commit in commits:
        pdf_count += scan_pdf_changes(findings, seen, commit, rules, pdf_cache)
        out = subprocess.run(
            [
                "git",
                "show",
                "--format=",
                "-m",
                "--unified=0",
                "--no-color",
                "--no-ext-diff",
                "--no-renames",
                commit,
            ],
            capture_output=True,
            text=True,
            errors="replace",
        )
        if out.returncode != 0:
            print(
                f"::error::content-guard: cannot read commit {commit}: "
                f"{out.stderr.strip()}"
            )
            sys.exit(1)

        path = None
        new_lineno = None
        for raw in out.stdout.splitlines():
            if raw.startswith("diff --git "):
                path = None
                new_lineno = None
                continue
            if raw.startswith("+++ "):
                target = raw[4:]
                path = target[2:] if target.startswith("b/") else None
                if path is not None and skip_path(path):
                    path = None
                continue
            hunk = HUNK_RE.match(raw)
            if hunk:
                new_lineno = int(hunk.group(1))
                continue
            if path is None or new_lineno is None:
                continue
            if raw.startswith("+"):
                scan_line(findings, seen, path, new_lineno, raw[1:], rules)
                new_lineno += 1
            elif raw.startswith("-") or raw.startswith("\\"):
                continue
            else:
                new_lineno += 1
    return len(commits), pdf_count


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--git-range",
        help="also scan added lines and changed PDFs in every commit in this git range",
    )
    args = parser.parse_args()

    private = load_private_patterns()
    rules = [(l, p, w, False) for l, p, w in PUBLIC_PATTERNS]
    rules += [(l, p, w, True) for l, p, w in private]
    print(
        f"content-guard: {len(PUBLIC_PATTERNS)} public + {len(private)} private patterns"
    )

    findings = []
    seen = set()
    scanned = 0
    for path in tracked_files():
        try:
            text = read_text(path)
        except OSError:
            continue
        scanned += 1
        scan_lines(findings, seen, path, text.splitlines(), rules)

    print(f"content-guard: scanned {scanned} tracked files")
    if args.git_range:
        commits, pdf_count = scan_commit_range(findings, seen, args.git_range, rules)
        print(
            f"content-guard: scanned added lines in {commits} commit(s) "
            f"and {pdf_count} changed PDF blob(s)"
        )

    if not findings:
        print("content-guard: clean")
        return 0

    for path, lineno, label, why, is_private in findings:
        if is_private:
            print(
                f"::error file={path},line={lineno}::[{label}] matched a private "
                f"pattern - matching text redacted; reproduce locally"
            )
        else:
            detail = f" {why}" if why else ""
            print(
                f"::error file={path},line={lineno}::[{label}]{detail} - "
                f"matching text redacted; reproduce locally"
            )

    print(f"\ncontent-guard: {len(findings)} finding(s).")
    return 1


if __name__ == "__main__":
    sys.exit(main())
