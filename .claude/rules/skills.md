---
paths:
  - "claude-plugin/**"
  - ".claude-plugin/**"
---

# Plugin and skill rules

## Marketplace manifest

`.claude-plugin/marketplace.json` at the repo root lists the plugin. Its entry `name` must match `claude-plugin/.claude-plugin/plugin.json`'s `name`, and neither file sets `version`.

## Skill authoring

Skills live in `claude-plugin/skills/<skill-name>/SKILL.md`. Skill folder names and frontmatter `name` carry no prefix; the plugin supplies `sei:`. One skill refers to another by its qualified `sei:<skill-name>`. Each `SKILL.md` begins with YAML front matter (`name`, `description`, `allowed-tools`, etc.) followed by the instruction body.

### Skills stand alone

A skill must not use scripts, guides or other files from another skill's folder or from the plugin level. Tools can
import a single skill folder, and a skill that reaches outside it would break. When two skills need the same file, each
keeps its own copy, and each copy of a script has its own tests (as with `cvss-score` in `security-triage`,
`triage-followup` and `draft-advisory`).

### `argument-hint` brackets

`<name>` marks a required argument and `[name]` an optional one, both in `argument-hint` and where `description` spells
out usage (as in `pr-review`). Naming an argument in prose needs no brackets, and neither do literal subcommands such as
`start` or `new`.

### Arguments and reference files

A skill that declares `arguments` refers to them by bare name in its body (`` `focus_prompt` ``), never as `$name`.
Each declared argument appears as `$name` exactly once, in a list right after the arguments table (as in
`specs-review-loop/SKILL.md`):

```markdown
Values received for this invocation (an empty value means the argument was not given):

- focus_prompt: $focus_prompt
```

Commands and templates use a `<name>` placeholder plus an instruction to replace it with the value (e.g.
`preflight "<spec_path>"`).

A long skill may move procedures into `references/<file>.md` next to its `SKILL.md`, which lists each file as
`${CLAUDE_SKILL_DIR}/references/<file>.md` (as in `pr-review/SKILL.md`). Script commands stay in `SKILL.md`, and a
reference file names a script without its path: nothing is substituted in reference files, and `CLAUDE_SKILL_DIR` is not
set in the `Bash` tool's environment.

`test/plugin_manifest.sh` enforces the `$name` and reference file rules, and its comments explain them.

## Bash 3.2 in skill scripts

The scripts in `claude-plugin/skills/*/scripts/` ship to other users and must run on Bash 3.2 (stock macOS
`/bin/bash`), so they avoid `mapfile`/`readarray`, associative arrays, namerefs (`local -n`), `${var,,}`/`${var^^}`,
negative array indices, and empty-array expansion under `set -u`. Verify on macOS with
`SEI_TEST_SCRIPT_BASH=/bin/bash make test`.
