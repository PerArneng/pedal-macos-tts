#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = [
#     "pydantic>=2.7",
#     "pyyaml>=6.0",
# ]
# ///
"""Manage specs whose lifecycle is a GitHub issue and whose contents are a folder under specs/.

What it does:
  A spec is a GitHub issue of the current repository (label `spec`) plus a folder
  `specs/<N>-<name>/` holding its spec.md, where N is the issue number. The issue's
  title is the folder name, and its body is a one-line overview followed by a
  link that opens the folder on GitHub. The status lives only on
  GitHub, in the issue's state and at most one status label:
    todo     open, no status label
    working  open, label `working`, assigned to whoever works on it
    hold     open, label `hold` (the reason is a comment)
    idea     open, label `idea`
    done     closed as completed (refused while Result is empty)
    dropped  closed as not planned (the reason is a comment and goes into Result)
  GitHub hands out N when the issue is created, so parallel work never collides.
  Every command talks to GitHub through the `gh` CLI (signed in already), except
  `check` without --remote, which only reads the local tree. Commands that change
  something take --dry-run, which validates and logs what would happen.

Output:
  stdout  `new`: the path of the new spec.md. `list`: a table, or JSON with --json.
          `check`: one problem per line (nothing when the tree is valid).
          The other commands print nothing.
  stderr  Log lines: "YYYY-MM-DD HH:MM LEVEL message key=value ...".

Exit codes:
  0  success
  1  failure: a check found problems, the spec is not in the state the command
     needs, or `gh` failed (a FAIL line on stderr says why)
  2  invalid command line (printed by argparse)

Side effects:
  `new`, `start`, `hold`, `resume`, `done`, `drop` and `sync` change issues on
  GitHub (create, edit, label, assign, comment, close); `new` creates the labels
  `spec`, `working`, `hold` and `idea` when they are missing. `new` writes
  specs/<N>-<name>/spec.md and `drop` writes the reason into its Result. `list` and
  `check` are read-only.

Examples:
  ./gh-spec.py list
  ./gh-spec.py new local-folder-blob-store "Documents stored in a local folder instead of S3"
  ./gh-spec.py start 31
  ./gh-spec.py hold 31 "Needs the AWS account; waits for the user's OK"
  ./gh-spec.py done 31
  ./gh-spec.py check --remote

--help output:
[BEGIN HELP]
  $ gh-spec.py --help
  usage: gh-spec.py [-h] [-v] [--root DIR] [--branch BRANCH]
                    {new,list,start,hold,resume,done,drop,sync,check} ...

  Manage specs whose lifecycle is a GitHub issue and whose contents are a folder under
  specs/.

  positional arguments:
    {new,list,start,hold,resume,done,drop,sync,check}
      new                 create the issue, then specs/<N>-<name>/spec.md
      list                the specs with their status (open ones unless --all)
      start               assign the spec to yourself and label it working
      hold                label the spec hold, with the reason as a comment
      resume              take the hold label off (back to todo; only with the user's OK)
      done                close the spec as completed once its Result is written
      drop                close the spec as not planned, the reason in a comment and its
                          Result
      sync                set the issue's title and body from spec.md
      check               validate the local tree (and with --remote, the issues)

  options:
    -h, --help            show this help message and exit
    -v, --verbose         log DEBUG lines too (default: False)
    --root DIR            the repository root (the git root of the current directory
                          when omitted) (default: None)
    --branch BRANCH       the branch the issue links point at (default: main)

  $ gh-spec.py new --help
  usage: gh-spec.py new [-h] [--idea] [--dry-run] NAME DESCRIPTION

  positional arguments:
    NAME         kebab-case name, e.g. local-folder-blob-store
    DESCRIPTION  one line saying what the spec achieves; it is the issue's overview

  options:
    -h, --help   show this help message and exit
    --idea       label it idea: a future spec nobody works on yet (default: False)
    --dry-run    only log what would happen (default: False)

  $ gh-spec.py list --help
  usage: gh-spec.py list [-h] [--all] [--json]

  options:
    -h, --help  show this help message and exit
    --all       include done and dropped specs (default: False)
    --json      print JSON instead of a table (default: False)

  $ gh-spec.py start --help
  usage: gh-spec.py start [-h] [--force] [--dry-run] N

  positional arguments:
    N           the spec's issue number

  options:
    -h, --help  show this help message and exit
    --force     take it over even when someone else is assigned (default: False)
    --dry-run   only log what would happen (default: False)

  $ gh-spec.py hold --help
  usage: gh-spec.py hold [-h] [--dry-run] N REASON

  positional arguments:
    N           the spec's issue number
    REASON      why it waits, and for whom

  options:
    -h, --help  show this help message and exit
    --dry-run   only log what would happen (default: False)

  $ gh-spec.py resume --help
  usage: gh-spec.py resume [-h] [--dry-run] N

  positional arguments:
    N           the spec's issue number

  options:
    -h, --help  show this help message and exit
    --dry-run   only log what would happen (default: False)

  $ gh-spec.py done --help
  usage: gh-spec.py done [-h] [--dry-run] N

  positional arguments:
    N           the spec's issue number

  options:
    -h, --help  show this help message and exit
    --dry-run   only log what would happen (default: False)

  $ gh-spec.py drop --help
  usage: gh-spec.py drop [-h] [--dry-run] N REASON

  positional arguments:
    N           the spec's issue number
    REASON      one line a reader sees first: what was found, and why it is not worth
                doing

  options:
    -h, --help  show this help message and exit
    --dry-run   only log what would happen (default: False)

  $ gh-spec.py sync --help
  usage: gh-spec.py sync [-h] [--dry-run] [N ...]

  positional arguments:
    N           the issue numbers to sync (default: every local spec) (default: None)

  options:
    -h, --help  show this help message and exit
    --dry-run   only log what would happen (default: False)

  $ gh-spec.py check --help
  usage: gh-spec.py check [-h] [--remote]

  options:
    -h, --help  show this help message and exit
    --remote    also compare the folders with the issues on GitHub (default: False)
[END HELP]
"""

from __future__ import annotations

import argparse
import json
import logging
import os
import re
import subprocess
import sys
import time
from collections.abc import Callable, Sequence
from datetime import date
from pathlib import Path
from typing import Any

import yaml
from pydantic import BaseModel, ConfigDict

log = logging.getLogger("gh-spec")


# --------------------------------------------------------------------------- logging

logging.addLevelName(logging.WARNING, "WARN")
logging.addLevelName(logging.CRITICAL, "FAIL")

_RESET = "\033[0m"
_KEY_STYLE = "\033[1;97m"  # bold bright white
_TIME_STYLE = "\033[2m"  # dim
_LEVEL_STYLES = {
    logging.DEBUG: "\033[36m",  # cyan
    logging.INFO: "\033[32m",  # green
    logging.WARNING: "\033[33m",  # yellow
    logging.ERROR: "\033[31m",  # red
    logging.CRITICAL: "\033[1;97;41m",  # bold white on red
}
_KEY_RE = re.compile(r"(?<![\w.\-/=])([A-Za-z_][\w.\-]*)=")


class LogFormatter(logging.Formatter):
    """Formats `2021-01-12 15:56 INFO message key=value`, colored when writing to a TTY."""

    def __init__(self, color: bool) -> None:
        super().__init__(datefmt="%Y-%m-%d %H:%M")
        self.color = color

    def format(self, record: logging.LogRecord) -> str:
        stamp = self.formatTime(record, self.datefmt)
        level = record.levelname
        message = record.getMessage()
        if self.color:
            stamp = f"{_TIME_STYLE}{stamp}{_RESET}"
            level = f"{_LEVEL_STYLES.get(record.levelno, '')}{level}{_RESET}"
            message = _KEY_RE.sub(rf"{_KEY_STYLE}\1{_RESET}=", message)
        line = f"{stamp} {level} {message}"
        if record.exc_info:
            line += "\n" + self.formatException(record.exc_info)
        return line


def setup_logging(verbose: bool) -> None:
    handler = logging.StreamHandler(sys.stderr)
    color = sys.stderr.isatty() and "NO_COLOR" not in os.environ
    handler.setFormatter(LogFormatter(color))
    root = logging.getLogger()
    root.handlers[:] = [handler]
    root.setLevel(logging.DEBUG if verbose else logging.INFO)


def kv(**fields: object) -> str:
    """Render fields as `key=value` pairs; strings with spaces or quotes are JSON-quoted."""
    return " ".join(f"{key}={_fmt_value(value)}" for key, value in fields.items())


def _fmt_value(value: object) -> str:
    if isinstance(value, Path):
        value = str(value)
    if isinstance(value, str):
        needs_quotes = value == "" or any(c.isspace() or c in "\"'=" for c in value)
        return json.dumps(value, ensure_ascii=False) if needs_quotes else value
    if isinstance(value, float):
        return f"{value:.3f}".rstrip("0").rstrip(".")
    if isinstance(value, (list, tuple, set, frozenset)):
        return "[" + ",".join(_fmt_value(v) for v in value) + "]"
    if isinstance(value, BaseModel):
        return value.model_dump_json()
    return str(value)


class ScriptFailure(Exception):
    """Raised for an expected, explainable failure. main() logs it as FAIL and exits 1."""


# --------------------------------------------------------------------------- models

SPEC_LABEL = "spec"
WORKING = "working"
HOLD = "hold"
IDEA = "idea"
# An open spec's status is its one status label (none means todo); a closed one's is how it was closed.
STATUS_LABELS = (HOLD, WORKING, IDEA)  # in precedence order when an issue wrongly has several
LABEL_HELP = {
    SPEC_LABEL: ("0e8a16", "A spec: specs/<N>-<name>/"),
    WORKING: ("fbca04", "Spec status: someone works on it (see the assignee)"),
    HOLD: ("d93f0b", "Spec status: waits for the user (the reason is a comment)"),
    IDEA: ("1d76db", "Spec status: an idea for a future spec"),
}
OPEN_STATUSES = ("todo", "working", "hold", "idea")
SECTIONS = ["Goal", "Background", "Approach", "Verification", "Out of scope", "Result"]
HINTS = {
    "Goal": "What changes and why it matters (the expected outcome, with numbers where they exist).",
    "Background": "Context, measurements and requirements that motivate it (links to docs, earlier specs, user "
    "requests).",
    "Approach": "How it will be done: files, components, steps. Diagrams (mermaid / graphviz) can live next to "
    "this file.",
    "Verification": "The tests and the concrete check that show it works or decide keep/drop.",
    "Out of scope": "What this spec deliberately does not do.",
    "Result": "(Filled in when the spec is done or dropped: what was built, decisions, numbers, follow-ups.)",
}
FOLDER_RE = re.compile(r"^(\d+)-([a-z0-9]+(?:-[a-z0-9]+)*)$")
NAME_RE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
ALLOWED_FILES = {"README.md"}


class Header(BaseModel):
    model_config = ConfigDict(frozen=True)

    id: int
    name: str
    description: str
    was: str | None = None


class LocalSpec(BaseModel):
    """A folder under specs/ as read from disk; `problems` lists what is wrong with it."""

    model_config = ConfigDict(frozen=True)

    number: int
    name: str
    folder: str
    header: Header | None
    result_written: bool
    problems: list[str]


class Issue(BaseModel):
    model_config = ConfigDict(frozen=True)

    number: int
    title: str
    state: str  # OPEN or CLOSED
    state_reason: str  # COMPLETED, NOT_PLANNED, REOPENED or ""
    labels: list[str]
    assignees: list[str]
    body: str


class Row(BaseModel):
    model_config = ConfigDict(frozen=True)

    number: int
    status: str
    assignees: list[str]
    folder: str | None
    title: str


# --------------------------------------------------------------------------- pure core


def folder_name(number: int, name: str) -> str:
    return f"{number}-{name}"


def folder_url(repo_url: str, branch: str, folder: str) -> str:
    """The folder on GitHub. Absolute, because a relative link only resolves on /issues/<N>, not in
    notifications or the mobile app."""
    return f"{repo_url}/tree/{branch}/specs/{folder}"


def issue_body(repo_url: str, number: int, name: str, description: str, branch: str) -> str:
    """The issue's text: the overview, then the link that opens the folder."""
    folder = folder_name(number, name)
    return f"{description}\n\nSpec: [specs/{folder}]({folder_url(repo_url, branch, folder)})\n"


def status_of(issue: Issue) -> str:
    """A closed issue is done or dropped by how it was closed; an open one is its status label, else todo."""
    if issue.state == "CLOSED":
        return "dropped" if issue.state_reason == "NOT_PLANNED" else "done"
    for label in STATUS_LABELS:
        if label in issue.labels:
            return label
    return "todo"


def skeleton(number: int, name: str, description: str) -> str:
    sections = "\n".join(f"## {s}\n{HINTS[s]}\n" for s in SECTIONS)
    return f"---\nid: {number}\nname: {name}\ndescription: {yaml_scalar(description)}\n---\n\n# {number}-{name}\n\n{sections}"


def yaml_scalar(s: str) -> str:
    plain = yaml.safe_dump(s, default_flow_style=True, width=10_000, allow_unicode=True).strip()
    plain = plain.removesuffix("\n...").removesuffix("...").strip()
    return plain


def parse_header(text: str) -> Header:
    lines = text.split("\n")
    if not lines or lines[0].strip() != "---":
        raise ValueError("spec.md does not start with a '---' header")
    try:
        end = next(i for i in range(1, len(lines)) if lines[i].strip() == "---")
    except StopIteration:
        raise ValueError("the '---' header is never closed") from None
    raw = yaml.safe_load("\n".join(lines[1:end])) or {}
    if not isinstance(raw, dict):
        raise ValueError("the header is not a mapping")
    if "was" in raw and raw["was"] is not None:
        raw["was"] = str(raw["was"])
    return Header.model_validate(raw)


def sections_of(text: str) -> dict[str, str]:
    """Each `## ` section's body, keyed by its heading."""
    found: dict[str, list[str]] = {}
    current: str | None = None
    for line in text.split("\n"):
        if line.startswith("## "):
            current = line[3:].strip()
            found[current] = []
        elif current is not None:
            found[current].append(line)
    return {k: "\n".join(v).strip() for k, v in found.items()}


def result_written(text: str) -> bool:
    body = sections_of(text).get("Result", "")
    return bool(body) and body != HINTS["Result"] and not body.startswith("(Filled in when")


def read_local(folder: str, text: str | None) -> LocalSpec:
    """Validate one folder under specs/ (pure: `text` is its spec.md, None when missing)."""
    match = FOLDER_RE.match(folder)
    number, name = (int(match.group(1)), match.group(2)) if match else (0, folder)
    problems: list[str] = []
    if not match:
        problems.append(f"specs/{folder}: not a '<issue number>-<kebab-name>' folder")
    if text is None:
        problems.append(f"specs/{folder}: has no spec.md")
        return LocalSpec(number=number, name=name, folder=folder, header=None, result_written=False, problems=problems)
    header: Header | None = None
    try:
        header = parse_header(text)
    except ValueError as e:
        problems.append(f"specs/{folder}/spec.md: {e}")
    if header is not None:
        if header.id != number:
            problems.append(f"specs/{folder}/spec.md: id {header.id} does not match the folder's number {number}")
        if header.name != name:
            problems.append(f"specs/{folder}/spec.md: name {header.name!r} does not match the folder's {name!r}")
        if not header.description.strip():
            problems.append(f"specs/{folder}/spec.md: the description is empty")
    title = f"# {folder}"
    if title not in text.split("\n"):
        problems.append(f"specs/{folder}/spec.md: no title line '{title}'")
    present = [s for s in sections_of(text) if s in SECTIONS]
    missing = [s for s in SECTIONS if s not in present]
    if missing:
        problems.append(f"specs/{folder}/spec.md: missing sections {', '.join(missing)}")
    elif present != SECTIONS:
        problems.append(f"specs/{folder}/spec.md: sections out of order (want {', '.join(SECTIONS)})")
    return LocalSpec(
        number=number,
        name=name,
        folder=folder,
        header=header,
        result_written=result_written(text),
        problems=problems,
    )


def check_tree(
    entries: Sequence[tuple[str, bool]], read: Callable[[str], str | None]
) -> tuple[list[LocalSpec], list[str]]:
    """Validate specs/: `entries` are (name, is_dir); `read(folder)` gives its spec.md or None."""
    specs: list[LocalSpec] = []
    problems: list[str] = []
    for entry, is_dir in sorted(entries):
        if not is_dir:
            if entry not in ALLOWED_FILES and not entry.startswith("."):
                problems.append(f"specs/{entry}: only spec folders and README.md belong in specs/")
            continue
        spec = read_local(entry, read(entry))
        specs.append(spec)
        problems += spec.problems
    seen: dict[int, str] = {}
    for spec in specs:
        if spec.number and spec.number in seen:
            problems.append(f"specs/{spec.folder}: number {spec.number} is also used by specs/{seen[spec.number]}")
        seen.setdefault(spec.number, spec.folder)
    return sorted(specs, key=lambda s: s.number), problems


def check_remote(specs: Sequence[LocalSpec], issues: Sequence[Issue], repo_url: str, branch: str) -> list[str]:
    by_number = {i.number: i for i in issues}
    local = {s.number for s in specs}
    problems: list[str] = []
    for spec in specs:
        issue = by_number.get(spec.number)
        if issue is None:
            problems.append(f"specs/{spec.folder}: no issue #{spec.number} labelled '{SPEC_LABEL}'")
            continue
        if issue.title != spec.folder:
            problems.append(f"#{spec.number}: title {issue.title!r} is not the folder name {spec.folder!r} (run sync)")
        link = f"]({folder_url(repo_url, branch, spec.folder)})"
        if link not in issue.body:
            problems.append(f"#{spec.number}: the body has no link to specs/{spec.folder} (run sync)")
        status = status_of(issue)
        if status == "done" and not spec.result_written:
            problems.append(f"#{spec.number}: closed as completed but specs/{spec.folder} has no Result")
        problems += label_problems(issue)
    for issue in issues:
        if issue.number not in local:
            problems.append(
                f"#{issue.number} {issue.title!r}: labelled '{SPEC_LABEL}' but has no folder under specs/ "
                "(pull main, or commit the folder)"
            )
    return problems


def label_problems(issue: Issue) -> list[str]:
    """Where the issue's status labels disagree with its state, e.g. after a label was changed by hand."""
    n = issue.number
    have = [label for label in STATUS_LABELS if label in issue.labels]
    problems: list[str] = []
    if issue.state == "CLOSED" and have:
        problems.append(f"#{n}: closed, but still labelled {', '.join(have)}")
    elif len(have) > 1:
        problems.append(f"#{n}: has several status labels {', '.join(have)}; keep one")
    if issue.state == "OPEN" and WORKING in have and not issue.assignees:
        problems.append(f"#{n}: labelled working but nobody is assigned")
    return problems


def rows(specs: Sequence[LocalSpec], issues: Sequence[Issue], include_closed: bool) -> list[Row]:
    folders = {s.number: s.folder for s in specs}
    out: list[Row] = []
    for issue in issues:
        status = status_of(issue)
        if not include_closed and issue.state == "CLOSED":
            continue
        out.append(
            Row(
                number=issue.number,
                status=status,
                assignees=issue.assignees,
                folder=folders.get(issue.number),
                title=issue.title,
            )
        )
    known = {i.number for i in issues}
    out += [
        Row(number=s.number, status="no issue", assignees=[], folder=s.folder, title=s.folder)
        for s in specs
        if s.number not in known
    ]
    order = {"working": 0, "todo": 1, "hold": 2, "idea": 3, "no issue": 4, "done": 5, "dropped": 6}
    return sorted(out, key=lambda r: (order.get(r.status, 9), r.number))


def render_table(found: Sequence[Row]) -> str:
    if not found:
        return "(no specs)"
    lines = [f"{'#':>4}  {'STATUS':<8}  {'ASSIGNEE':<18}  FOLDER"]
    for r in found:
        folder = f"specs/{r.folder}" if r.folder else f"(no folder: {r.title})"
        lines.append(f"{r.number:>4}  {r.status:<8}  {','.join(r.assignees) or '-':<18}  {folder}")
    return "\n".join(lines)


def with_dropped_reason(text: str, reason: str, today: date) -> str:
    """Put the drop reason first in the Result section."""
    lines = text.split("\n")
    try:
        at = lines.index("## Result")
    except ValueError:
        raise ScriptFailure("spec.md has no '## Result' section") from None
    rest = "\n".join(lines[at + 1 :]).strip()
    if rest == HINTS["Result"] or rest.startswith("(Filled in when"):
        rest = ""
    note = f"**Dropped ({today.isoformat()}):** {reason}"
    return "\n".join(lines[: at + 1]) + f"\n{note}\n" + (f"\n{rest}\n" if rest else "")


# --------------------------------------------------------------------------- io edge


def run_gh(args: list[str], cwd: Path) -> str:
    log.debug("gh %s", kv(args=args))
    started = time.monotonic()
    try:
        done = subprocess.run(["gh", *args], cwd=cwd, capture_output=True, text=True, check=False)
    except FileNotFoundError:
        raise ScriptFailure("the GitHub CLI `gh` is not installed; see https://cli.github.com") from None
    if done.returncode != 0:
        raise ScriptFailure(f"gh {args[0]} {args[1] if len(args) > 1 else ''} failed: {done.stderr.strip()[:400]}")
    log.debug("gh answered %s", kv(elapsed_ms=round((time.monotonic() - started) * 1000), size_bytes=len(done.stdout)))
    return done.stdout


def git_root(start: Path) -> Path:
    done = subprocess.run(["git", "rev-parse", "--show-toplevel"], cwd=start, capture_output=True, text=True)
    if done.returncode != 0:
        raise ScriptFailure(f"not inside a git repository {kv(cwd=start)}; pass --root")
    return Path(done.stdout.strip())


def on_branch(root: Path, branch: str, folder: str) -> bool:
    """Whether origin/<branch> has the folder (so the issue's link opens)."""
    done = subprocess.run(
        ["git", "ls-tree", "--name-only", f"origin/{branch}", f"specs/{folder}"],
        cwd=root,
        capture_output=True,
        text=True,
    )
    return done.returncode == 0 and bool(done.stdout.strip())


def scan_specs(root: Path) -> tuple[list[LocalSpec], list[str]]:
    specs_dir = root / "specs"
    if not specs_dir.is_dir():
        raise ScriptFailure(f"no specs/ folder {kv(root=root)}")
    entries = [(p.name, p.is_dir()) for p in specs_dir.iterdir()]

    def read(folder: str) -> str | None:
        path = specs_dir / folder / "spec.md"
        return path.read_text(encoding="utf-8") if path.is_file() else None

    return check_tree(entries, read)


ISSUE_FIELDS = "number,title,state,stateReason,labels,assignees,body"


def to_issue(i: dict[str, Any]) -> Issue:
    return Issue(
        number=i["number"],
        title=i["title"],
        state=i["state"],
        state_reason=i.get("stateReason") or "",
        labels=[label["name"] for label in i["labels"]],
        assignees=[a["login"] for a in i["assignees"]],
        body=i["body"] or "",
    )


def fetch_issues(root: Path) -> list[Issue]:
    raw = run_gh(
        [
            "issue",
            "list",
            "--label",
            SPEC_LABEL,
            "--state",
            "all",
            "--limit",
            "2000",
            "--json",
            ISSUE_FIELDS,
        ],
        root,
    )
    issues = [to_issue(i) for i in json.loads(raw)]
    log.debug("fetched spec issues %s", kv(count=len(issues)))
    return sorted(issues, key=lambda i: i.number)


def fetch_issue(root: Path, number: int) -> Issue:
    issue = to_issue(json.loads(run_gh(["issue", "view", str(number), "--json", ISSUE_FIELDS], root)))
    if SPEC_LABEL not in issue.labels:
        raise ScriptFailure(f"#{number} is not a spec issue (no '{SPEC_LABEL}' label)")
    return issue


def me(root: Path) -> str:
    return run_gh(["api", "user", "--jq", ".login"], root).strip()


def ensure_labels(root: Path) -> None:
    """Create the spec label and the status labels when the repository lacks them."""
    have = {label["name"] for label in json.loads(run_gh(["label", "list", "--limit", "200", "--json", "name"], root))}
    for name, (color, text) in LABEL_HELP.items():
        if name not in have:
            run_gh(["label", "create", name, "--color", color, "--description", text], root)
            log.info("created label %s", kv(label=name))


def repo_url(root: Path) -> str:
    url: str = json.loads(run_gh(["repo", "view", "--json", "url"], root))["url"]
    return url


def set_status(root: Path, issue: Issue, status: str) -> None:
    """Give an open issue the label of `status` (none for todo) and take its other status labels off."""
    args = [a for label in STATUS_LABELS if label in issue.labels and label != status for a in ("--remove-label", label)]
    if status in STATUS_LABELS and status not in issue.labels:
        args += ["--add-label", status]
    if args:
        run_gh(["issue", "edit", str(issue.number), *args], root)
    log.debug("set the status %s", kv(number=issue.number, status=status))


# --------------------------------------------------------------------------- commands


def local_spec(root: Path, number: int) -> tuple[LocalSpec, Path]:
    specs, _ = scan_specs(root)
    spec = next((s for s in specs if s.number == number), None)
    if spec is None:
        raise ScriptFailure(f"no folder specs/{number}-<name>/ for #{number}; pull main, or create it with `new`")
    return spec, root / "specs" / spec.folder / "spec.md"


def cmd_new(
    root: Path, branch: str, name: str, description: str, idea: bool, dry_run: bool
) -> int:
    if not NAME_RE.match(name):
        raise ScriptFailure(f"the name must be kebab-case {kv(name=name)}")
    if not description.strip() or "\n" in description:
        raise ScriptFailure("the description must be one non-empty line")
    specs, problems = scan_specs(root)
    if problems:
        raise ScriptFailure(f"specs/ has problems; run `check` {kv(problems=len(problems))}")
    clash = [s.folder for s in specs if s.name == name]
    if clash:
        raise ScriptFailure(f"a spec of that name exists {kv(folders=clash)}")
    url_of_repo = repo_url(root)
    status = IDEA if idea else "todo"
    if dry_run:
        log.info("dry run: would create an issue and specs/<N>-%s/spec.md %s", name, kv(status=status, branch=branch))
        return 0
    ensure_labels(root)
    args = ["issue", "create", "--title", name, "--body", description, "--label", SPEC_LABEL]
    if idea:
        args += ["--label", IDEA]
    url = run_gh(args, root).strip().splitlines()[-1]
    match = re.search(r"/issues/(\d+)$", url)
    if not match:
        raise ScriptFailure(f"could not read the new issue's number {kv(url=url)}")
    number = int(match.group(1))
    log.info("created issue %s", kv(number=number, url=url))
    folder = folder_name(number, name)
    run_gh(
        [
            "issue",
            "edit",
            str(number),
            "--title",
            folder,
            "--body",
            issue_body(url_of_repo, number, name, description, branch),
        ],
        root,
    )
    path = root / "specs" / folder / "spec.md"
    path.parent.mkdir(parents=True, exist_ok=False)
    path.write_text(skeleton(number, name, description), encoding="utf-8")
    log.info("wrote the skeleton; fill in every section, then commit it %s", kv(path=path.relative_to(root)))
    print(path)
    return 0


def cmd_list(root: Path, include_closed: bool, as_json: bool) -> int:
    specs, problems = scan_specs(root)
    for p in problems:
        log.warning("%s", p)
    found = rows(specs, fetch_issues(root), include_closed)
    if as_json:
        print(json.dumps([r.model_dump() for r in found], indent=2))
    else:
        print(render_table(found))
    counts: dict[str, int] = {}
    for r in found:
        counts[r.status] = counts.get(r.status, 0) + 1
    log.info("listed %s", kv(**counts))
    return 0


def cmd_start(root: Path, number: int, force: bool, dry_run: bool) -> int:
    issue = fetch_issue(root, number)
    status = status_of(issue)
    if status in ("done", "dropped"):
        raise ScriptFailure(f"#{number} is {status}; a new idea in the same area is a new spec")
    if status == HOLD:
        raise ScriptFailure(f"#{number} is on hold; `resume` it first, and only with the user's OK")
    login = me(root)
    others = [a for a in issue.assignees if a != login]
    if others and not force:
        raise ScriptFailure(f"#{number} is assigned to someone else {kv(assignees=others)}; ask them, or --force")
    mine = [
        r
        for r in rows(scan_specs(root)[0], fetch_issues(root), False)
        if r.status == WORKING and login in r.assignees and r.number != number
    ]
    if mine:
        log.warning("you already work on other specs %s", kv(numbers=[r.number for r in mine]))
    if dry_run:
        log.info("dry run: would assign and label working %s", kv(number=number, login=login))
        return 0
    run_gh(["issue", "edit", str(number), "--add-assignee", "@me"], root)
    set_status(root, issue, WORKING)
    log.info("started %s", kv(number=number, login=login, title=issue.title))
    return 0


def cmd_hold(root: Path, number: int, reason: str, dry_run: bool) -> int:
    issue = fetch_issue(root, number)
    if issue.state == "CLOSED":
        raise ScriptFailure(f"#{number} is closed")
    if dry_run:
        log.info("dry run: would label hold and comment %s", kv(number=number, reason=reason))
        return 0
    set_status(root, issue, HOLD)
    run_gh(["issue", "comment", str(number), "--body", f"**On hold ({date.today().isoformat()}):** {reason}"], root)
    log.info("on hold %s", kv(number=number))
    return 0


def cmd_resume(root: Path, number: int, dry_run: bool) -> int:
    issue = fetch_issue(root, number)
    if status_of(issue) != HOLD:
        raise ScriptFailure(f"#{number} is not on hold {kv(status=status_of(issue))}")
    if dry_run:
        log.info("dry run: would take the hold label off %s", kv(number=number))
        return 0
    set_status(root, issue, "todo")
    run_gh(["issue", "comment", str(number), "--body", f"**Resumed ({date.today().isoformat()}).**"], root)
    log.info("resumed %s", kv(number=number))
    return 0


def cmd_done(root: Path, branch: str, number: int, dry_run: bool) -> int:
    issue = fetch_issue(root, number)
    if issue.state == "CLOSED":
        raise ScriptFailure(f"#{number} is already closed")
    spec, _ = local_spec(root, number)
    if spec.problems:
        raise ScriptFailure(f"specs/{spec.folder} has problems: {'; '.join(spec.problems)}")
    if not spec.result_written:
        raise ScriptFailure(f"specs/{spec.folder}: write the Result before closing the spec")
    if not on_branch(root, branch, spec.folder):
        log.warning("origin/%s has no specs/%s yet: the issue's link opens once it is pushed", branch, spec.folder)
    if dry_run:
        log.info("dry run: would close as completed %s", kv(number=number))
        return 0
    set_status(root, issue, "done")
    run_gh(
        [
            "issue",
            "close",
            str(number),
            "--reason",
            "completed",
            "--comment",
            f"Done: the Result is in [specs/{spec.folder}]({folder_url(repo_url(root), branch, spec.folder)}).",
        ],
        root,
    )
    log.info("done %s", kv(number=number))
    return 0


def cmd_drop(root: Path, number: int, reason: str, dry_run: bool) -> int:
    issue = fetch_issue(root, number)
    if issue.state == "CLOSED" and issue.state_reason == "NOT_PLANNED":
        raise ScriptFailure(f"#{number} is already dropped")
    _, path = local_spec(root, number)
    text = with_dropped_reason(path.read_text(encoding="utf-8"), reason, date.today())
    if dry_run:
        log.info("dry run: would write the reason into Result and close as not planned %s", kv(number=number))
        return 0
    path.write_text(text, encoding="utf-8")
    set_status(root, issue, "dropped")
    if issue.state == "CLOSED":
        run_gh(["issue", "reopen", str(number)], root)
    run_gh(["issue", "close", str(number), "--reason", "not planned", "--comment", f"**Dropped:** {reason}"], root)
    log.info("dropped; commit the Result change %s", kv(number=number, path=path.relative_to(root)))
    return 0


def cmd_sync(root: Path, branch: str, numbers: list[int], dry_run: bool) -> int:
    specs, problems = scan_specs(root)
    if problems:
        raise ScriptFailure(f"specs/ has problems; run `check` {kv(problems=len(problems))}")
    wanted = [s for s in specs if not numbers or s.number in numbers]
    url_of_repo = repo_url(root)
    issues = {i.number: i for i in fetch_issues(root)}
    changed = 0
    for spec in wanted:
        assert spec.header is not None
        issue = issues.get(spec.number)
        if issue is None:
            log.error("no spec issue for the folder %s", kv(folder=spec.folder))
            continue
        body = issue_body(url_of_repo, spec.number, spec.name, spec.header.description, branch)
        if issue.title == spec.folder and issue.body.strip() == body.strip():
            log.debug("in sync %s", kv(number=spec.number))
            continue
        changed += 1
        if dry_run:
            log.info("dry run: would set the title and body %s", kv(number=spec.number))
            continue
        run_gh(["issue", "edit", str(spec.number), "--title", spec.folder, "--body", body], root)
        log.info("synced %s", kv(number=spec.number))
    log.info("sync finished %s", kv(checked=len(wanted), changed=changed, dry_run=dry_run))
    return 0


def cmd_check(root: Path, branch: str, remote: bool) -> int:
    specs, problems = scan_specs(root)
    if remote:
        problems += check_remote(specs, fetch_issues(root), repo_url(root), branch)
    for p in problems:
        print(p)
    if problems:
        log.critical("specs/ has problems %s", kv(problems=len(problems), specs=len(specs), remote=remote))
        return 1
    log.info("specs/ is valid %s", kv(specs=len(specs), remote=remote))
    return 0


# --------------------------------------------------------------------------- cli


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    fmt = argparse.ArgumentDefaultsHelpFormatter
    parser = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0], formatter_class=fmt)
    parser.add_argument("-v", "--verbose", action="store_true", help="log DEBUG lines too")
    parser.add_argument(
        "--root",
        type=Path,
        metavar="DIR",
        help="the repository root (the git root of the current directory when omitted)",
    )
    parser.add_argument("--branch", default="main", help="the branch the issue links point at")
    sub = parser.add_subparsers(dest="command", required=True)

    def number(p: argparse.ArgumentParser) -> None:
        p.add_argument("number", type=int, metavar="N", help="the spec's issue number")

    def dry(p: argparse.ArgumentParser) -> None:
        p.add_argument("--dry-run", action="store_true", help="only log what would happen")

    p = sub.add_parser("new", help="create the issue, then specs/<N>-<name>/spec.md", formatter_class=fmt)
    p.add_argument("name", metavar="NAME", help="kebab-case name, e.g. local-folder-blob-store")
    p.add_argument(
        "description", metavar="DESCRIPTION", help="one line saying what the spec achieves; it is the issue's overview"
    )
    p.add_argument("--idea", action="store_true", help="label it idea: a future spec nobody works on yet")
    dry(p)
    p = sub.add_parser("list", help="the specs with their status (open ones unless --all)", formatter_class=fmt)
    p.add_argument("--all", action="store_true", help="include done and dropped specs")
    p.add_argument("--json", action="store_true", help="print JSON instead of a table")
    p = sub.add_parser("start", help="assign the spec to yourself and label it working", formatter_class=fmt)
    number(p)
    p.add_argument("--force", action="store_true", help="take it over even when someone else is assigned")
    dry(p)
    p = sub.add_parser("hold", help="label the spec hold, with the reason as a comment", formatter_class=fmt)
    number(p)
    p.add_argument("reason", metavar="REASON", help="why it waits, and for whom")
    dry(p)
    p = sub.add_parser("resume", help="take the hold label off (back to todo; only with the user's OK)", formatter_class=fmt)
    number(p)
    dry(p)
    p = sub.add_parser("done", help="close the spec as completed once its Result is written", formatter_class=fmt)
    number(p)
    dry(p)
    p = sub.add_parser(
        "drop", help="close the spec as not planned, the reason in a comment and its Result", formatter_class=fmt
    )
    number(p)
    p.add_argument(
        "reason", metavar="REASON", help="one line a reader sees first: what was found, and why it is not worth doing"
    )
    dry(p)
    p = sub.add_parser("sync", help="set the issue's title and body from spec.md", formatter_class=fmt)
    p.add_argument(
        "numbers", type=int, nargs="*", metavar="N", help="the issue numbers to sync (default: every local spec)"
    )
    dry(p)
    p = sub.add_parser("check", help="validate the local tree (and with --remote, the issues)", formatter_class=fmt)
    p.add_argument("--remote", action="store_true", help="also compare the folders with the issues on GitHub")
    return parser.parse_args(argv)


def main() -> int:
    args = parse_args()
    setup_logging(args.verbose)
    started = time.monotonic()
    try:
        root = (args.root or git_root(Path.cwd())).resolve()
        log.debug("starting %s", kv(command=args.command, root=root, branch=args.branch))
        match args.command:
            case "new":
                code = cmd_new(root, args.branch, args.name, args.description, args.idea, args.dry_run)
            case "list":
                code = cmd_list(root, args.all, args.json)
            case "start":
                code = cmd_start(root, args.number, args.force, args.dry_run)
            case "hold":
                code = cmd_hold(root, args.number, args.reason, args.dry_run)
            case "resume":
                code = cmd_resume(root, args.number, args.dry_run)
            case "done":
                code = cmd_done(root, args.branch, args.number, args.dry_run)
            case "drop":
                code = cmd_drop(root, args.number, args.reason, args.dry_run)
            case "sync":
                code = cmd_sync(root, args.branch, args.numbers, args.dry_run)
            case _:
                code = cmd_check(root, args.branch, args.remote)
    except ScriptFailure as e:
        log.critical("%s", e)
        return 1
    log.debug("finished %s", kv(elapsed_s=time.monotonic() - started))
    return code


if __name__ == "__main__":
    sys.exit(main())
