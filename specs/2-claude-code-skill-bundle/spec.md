---
id: 2
name: claude-code-skill-bundle
description: Bundled Claude Code skill that teaches Claude to speak through the server, with install, update and uninstall buttons that compare MD5 sums against the installed copy
---

# 2-claude-code-skill-bundle

## Goal

Claude Code picks up on its own when to speak to the user through the local TTS server (spec #1), for example
when a long task finishes or it needs the user's attention, and knows exactly how: which port, which voices, the
JSON form, how to stop.

The app ships the skill and manages it from Settings:

- Status line: **Not installed**, **Installed, up to date**, or **Installed, differs from bundled version**.
- **Install** (when missing), **Update** (when it differs), **Uninstall** (when present), and a **Reveal in
  Finder** for the folder.
- Up to date means the MD5 of the installed `SKILL.md` equals the MD5 of the skill the app would install now.

## Background

- Claude Code loads personal skills from `~/.claude/skills/<name>/SKILL.md`; the `description` in the
  frontmatter decides when Claude reaches for it.
- The port is configurable in spec #1, so a static file would go stale. The skill is rendered from a template
  with the current port, so changing the port makes the installed copy differ and offers an update.
- The user asked for an MD5 comparison specifically.

## Approach

- `SkillTemplate` (pure): the skill text with a `{{PORT}}` placeholder; `SkillRenderer` renders it for a port.
  Skill name `pedal-macos-tts`; it covers when to speak (sparingly: finished long tasks, needs input, errors that block,
  or when the user asks), how (bash `nc`, Python `socket`), the JSON overrides, the voice list, `stop`, keeping
  messages short, and that silence (server off) is not an error.
- `ContentHasher` with `MD5ContentHasher` (CryptoKit `Insecure.MD5`, hex lowercase).
- `FileSystem` edge with `LocalFileSystem` (read, write creating parent folders, remove, exists).
- `SkillInstaller` with `DefaultSkillInstaller(fileSystem, hasher, renderer, skillsDirectory)`: `status(port)`,
  `install(port)`, `uninstall()`. Uninstall removes only `pedal-macos-tts/SKILL.md` and then the folder if it is empty,
  so files the user added are kept.
- `Engine` gains `skillStatus`, `installSkill()`, `uninstallSkill()`; status is refreshed when Settings opens and
  after the port changes.

## Verification

- `swift test`: renderer puts the port in every example; MD5 of a known string matches the reference value;
  installer status for missing, matching and changed files; install writes the rendered content; uninstall keeps
  a user's extra file; a port change turns up-to-date into differs.
- In the app: Install creates `~/.claude/skills/pedal-macos-tts/SKILL.md` with the configured port and the status says
  up to date; editing the file makes it say differs and Update restores it; Uninstall removes it.
- In Claude Code: `claude -p "say hello out loud to me"` with the skill installed and the server on is heard.

## Out of scope

- Project-level skill installs (`.claude/skills` in a repo) and plugin packaging.
- Hooks that speak automatically on every Claude Code event.

## Result

(Filled in when the spec is done or dropped: what was built, decisions, numbers, follow-ups.)
