---
name: gh-issues-spec-driven
description: Spec-driven development where each spec is a GitHub issue (its number, status and assignee) and its contents are a flat folder specs/<issue#>-<name>/ in the repo, managed by the bundled gh-spec.py. Use this whenever starting any non-trivial piece of work (a feature, a port, a prompt or workflow change, infrastructure, an experiment), when the user says "make a spec", "new spec", "add this to the queue", "what's next", "what is in progress", "pick up the next task", "start spec #N", "park this", "put it on hold", "drop that", "close the spec", "mark it done", when finishing or abandoning work, when recording work done without a spec, when writing a commit message for spec work, or when someone mentions spec issues, the spec queue or specs/ folders, even if they don't say "spec".
---

# Spec-driven development on GitHub issues

Every non-trivial piece of work starts as a spec: a short `spec.md` that says what will change, why, how, and how
to tell whether it worked. Each spec is split in two:

- **The issue** on this repository holds the **lifecycle**: its number, its status and who works on it. The status
  is the issue's state plus at most one status label (`working`, `hold`, `idea`). Everyone sees it on GitHub
  without pulling a branch. GitHub hands out the number, so two people starting specs at the same time can never
  take the same one. That is the reason for the split. There is no project board: issues and labels only.
- **The folder** `specs/<N>-<name>/` holds the **contents**: `spec.md` and any diagrams or data. It is reviewed,
  diffed and versioned with the code it describes.

The issue's title is the folder name (`18-meeting-transcription`). Its body is a one-line overview, then a link that
opens the folder:

```
Meeting recordings (mp3, wav) transcribed by AWS Transcribe with speaker labels, named speakers, and agent-made chunks that play their part of the audio

Spec: [specs/18-meeting-transcription](https://github.com/<owner>/<repo>/tree/main/specs/18-meeting-transcription)
```

The link is absolute. A relative link (`../tree/main/…`) only resolves on the issue's own page `/issues/18`: in a
notification email or the mobile app it leads to a 404. If the repository is renamed, GitHub
redirects the old URL, and `sync` rewrites the links.

The bundled script is the only thing that creates spec issues or changes their status. It keeps the number, the
title, the folder name and the header in step, and its `check` catches drift. Don't create spec issues or folders
by hand. Changing a status label by hand works, but skips the script's checks: a Result must be written before
done, and hold waits for the user. `check --remote` reports labels that disagree with the issue's state.

```bash
GS=".claude/skills/gh-issues-spec-driven/scripts/gh-spec.py"   # run from anywhere in the repo
$GS list            # open specs: number, status, assignee, folder (--all adds done and dropped; --json)
$GS check           # offline: the folders under specs/ are valid (scripts/check.sh runs this)
$GS check --remote  # also: every folder has its issue, every spec issue has its folder
```

The script calls the `gh` CLI, so `gh auth status` must be signed in.

## Status

The status lives on GitHub only. `spec.md` has no status, so a branch can never disagree with GitHub. An open
spec has at most one status label; no label means todo.

| Status | Issue | Set by |
|---|---|---|
| todo | open, no status label | `new`, `resume N` |
| working | open, label `working`, assigned to whoever works on it | `start N` |
| hold | open, label `hold`; the reason is a comment | `hold N "REASON"` |
| idea | open, label `idea` | `new --idea` |
| done | closed as completed, status labels removed | `done N` (refused while Result is empty) |
| dropped | closed as not planned, status labels removed; the reason is a comment and goes into Result | `drop N "REASON"` |

Every spec issue also has the label `spec`. That is how the script tells spec issues from bugs or questions in the
same repository. `new` creates the four labels the first time. To see the queue on GitHub, filter issues by
`label:spec is:open` (add `label:working`, `label:hold` or `label:idea` to narrow it).

## The folder

```
specs/
  README.md                       # what this is
  18-meeting-transcription/       # <issue number>-<kebab-name>, no zero padding
    spec.md
    flow.mmd, data.dot, ...       # optional supplementary files
```

`spec.md` starts with a YAML header matching the folder, then a title line that is the folder name:

```
---
id: 18
name: meeting-transcription
description: One line saying what the spec achieves (it is also the issue's overview)
---

# 18-meeting-transcription
```

`new` writes the sections as a skeleton with hints:

| Section | What goes in it |
|---|---|
| **Goal** | What changes, and why it matters. Give numbers where they exist. |
| **Background** | Context, measurements, user requests, links to docs and earlier specs (`spec #12`). |
| **Approach** | Files, components and steps. |
| **Verification** | The tests and the concrete check that decide keep or drop. |
| **Out of scope** | What the spec deliberately leaves out. |
| **Result** | Filled in at the end: what was built, numbers, decisions, follow-ups. |

## Commands

Every command that changes something takes `--dry-run`, which validates and logs what would happen. Numbers are
issue numbers (`31`).

| Command | Effect |
|---|---|
| `new NAME "DESCRIPTION" [--idea]` | Creates the issue, reads the number GitHub gave it, sets the title and body, then writes `specs/<N>-NAME/spec.md` and prints its path. Fill in every section, then commit it. |
| `list [--all] [--json]` | Open specs, working first, joined with the local folders. A row "no folder" means the folder is not in your checkout: pull. |
| `start N [--force]` | Assigns you and labels it `working`. It refuses a spec on hold, a closed one, or one someone else is assigned to (`--force` takes it over; ask them first). |
| `hold N "REASON"` | Labels it `hold` and comments the reason. |
| `resume N` | Takes the `hold` label off (back to todo). Only with the user's OK, because hold means it waits for them. |
| `done N` | Refuses while the folder has problems or Result is empty. It warns when `origin/main` doesn't have the folder yet, because the issue's link would not open. Then it removes the status labels and closes the issue as completed. |
| `drop N "REASON"` | Writes `**Dropped (date):** REASON` first in Result. Then it removes the status labels and closes the issue as not planned, with the reason. Commit the spec.md change. |
| `sync [N ...]` | Sets each issue's title and body from its `spec.md`, for example after renaming or rewording the description. |
| `check [--remote]` | Read-only. Prints one problem per line and exits 1 if there are any. |

## The workflow

1. **Start of a session.** `git pull`, then `list`. A spec in working and assigned to you is in progress: read
   its `spec.md` and carry on. One in working and assigned to someone else is theirs, so leave it alone.
2. **Picking work.** Take the lowest open todo number unless the user says otherwise. Specs on hold are not
   picked: they wait for the user's OK, and then `resume` puts them back to todo.
3. **New work the user asks for, and follow-ups you find while working.** Each becomes `new`. Fill in Goal,
   Background, Approach, Verification and Out of scope before you start. That is where the thinking happens, and
   it lets the user correct the plan cheaply. Commit and push the folder soon, since the issue's link points at
   main. An idea nobody will work on soon is `new --idea`, with what is known written under Goal. When it is
   picked up, `start` it and fill in the rest.
4. **Doing the work.** `start N`. Several specs can be in working at once, one person each. Keeping your own
   count to one at a time keeps it clear what you have half-done. `start` warns when you already have one.
5. **Finishing.** `done N` only after the Verification passed, Result is written (what was built, the numbers,
   the keep or drop decision, any follow-ups) and the folder is on main. A closed spec without a Result tells the
   next reader nothing, so `done` refuses it.
6. **When it didn't pay off.** If nothing was kept, or the premise turned out wrong, use `drop N "REASON"`. Write a
   one-line reason a reader sees first: what was found, and why it isn't worth doing. Put the details in Result. A
   partial win (something kept) is `done`, with the dropped parts explained in Result. A dropped spec is never
   reopened; a new idea in the same area is a new spec.
7. **When it's blocked on the user.** Work the user parks goes to `hold N "REASON"` with the reason. So does work
   that turns out to need something only the user can allow: spending money, an AWS apply, credentials, a security
   trade-off.
8. **Work done without a spec.** Record it after the fact: `new`, `start`, fill in `spec.md` including Result,
   commit, then `done`. This keeps the history complete.
9. **Committing.** Name the spec in the commit message: `spec #18: …`. GitHub turns `#18` into a link to the issue
   and lists the commit on it. Don't write `Closes #18` or `Fixes #18`: GitHub would close the issue on merge,
   before `done` has checked that Result is written. Run `check` before committing spec changes. If the default
   branch only takes pull requests (a ruleset), push a branch and merge its PR once the checks pass; `done` after
   the merge, since the issue's link points at the default branch.

## Referring to specs

In prose, code comments and docs, write `spec #18` (or `specs #16–#24` for a range). That form is unambiguous, and
GitHub links it in markdown and commits. A path to a spec is `specs/18-meeting-transcription/spec.md`, or from
another spec, `../18-meeting-transcription/spec.md`.

## Diagrams

- Use mermaid for flows and sequences: inline ```` ```mermaid ```` blocks in spec.md, or `.mmd` files.
- Use graphviz `.dot` files for dataflow and architecture graphs.
- Put diagram files in the spec folder and reference them from spec.md.
- Check that a `.dot` file renders (`dot -Tsvg file.dot > /dev/null`) before committing.

## Adopting in another repo

1. Copy this skill folder to the repo's `.claude/skills/gh-issues-spec-driven/`.
2. Make sure issues are enabled on the GitHub repository and `gh` is signed in. `new` creates the labels `spec`,
   `working`, `hold` and `idea` the first time.
3. Create `specs/README.md`, a few lines saying what the folders are.
4. Add a "Spec-driven development" section to the repo's AGENTS.md. Say what counts as non-trivial work there and
   what its verification looks like. Add `git pull` and `gh-spec.py list` to its "start here" steps, and
   `gh-spec.py check` to its checks.

## Script notes

- **Dependencies:** the script is a uv single-file script (Python 3.12+, pydantic and pyyaml); `uv run`
  installs them.
- **Logs:** they go to stderr as `YYYY-MM-DD HH:MM LEVEL message key=value`. stdout carries only the result: a
  path, a table, JSON or the problems.
- **Exit codes:**
  - `0`: success.
  - `1`: a check found problems, the spec isn't in the state the command needs, or `gh` failed. A FAIL line says
    why.
  - `2`: a bad command line.
- **Options:**
  - `--root DIR` points the script at another checkout.
  - `--branch` changes the branch the issue links point at (default `main`).
