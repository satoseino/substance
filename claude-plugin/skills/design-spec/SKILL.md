---
name: design-spec
description: "Hold a design conversation for a change that will be written up as specs with `sei:write-specs`: design it with the user, read code to ground it, write nothing, and when every decision is final hand off a ready-to-fill `sei:write-specs` invocation listing each spec's topic in implementation order. Can be invoked at the start of a session or mid-conversation."
disable-model-invocation: true
argument-hint: "[context]"
arguments: [context]
allowed-tools: Read Grep Glob Bash
---

## Arguments

| Argument | Description |
|----------|-------------|
| `context` | *(Optional)* Free text framing this session. |

Values received for this invocation (an empty value means the argument was not given):

- context: $context

If `context` is given, treat it as the user's own framing of the session. If it is absent, take the framing from the
conversation so far.

Invoking this skill again mid-session, with or without `context`, restates the rules below. It does not reset the
decisions made so far.

---

## Scope of the mode

The rules below apply from the turn this skill is invoked until the user invokes `/sei:write-specs`. They cover
whatever was discussed before the invocation too, so they apply just the same when the skill is invoked
mid-conversation.

---

## Design with the user

- Help the user design the change.
- Read code, docs and history with `Read`, `Grep`, `Glob` and read-only `Bash` (e.g. `git log`, `git show`,
  `git blame`), so that every proposal rests on the actual code.
- Give recommendations, not open-ended surveys.
- Ask the user about the decisions that are theirs to make.

---

## Write nothing

- Do not create or edit any file, spec or otherwise.
- Run no state-changing command: no file writes through `Bash`, no `git add`/`commit`/`checkout` or similar, no writes
  to GitHub or any other remote.
- The only explicit ask to write specs is the user invoking `/sei:write-specs`. Agreement such as "good", "ok",
  "looks right" or "I agree" is not an ask.
- If the user asks in plain words for the specs to be written, do not write them. Tell the user to invoke
  `/sei:write-specs` with the handoff line instead (produce the handoff first if the design is ready, see below).

Nothing enforces these rules for you: permission prompts may be off, and `allowed-tools` never blocks a tool. Follow
them yourself.

---

## Readiness gate

Before giving the handoff, check the design for gaps: e.g. every call site of a changed interface, tests and docs that
need updating, ordering between specs, edge cases the user raised.

- If the user asks for the handoff while a decision is pending or a gap is open, list what remains instead of giving it.
- When none remain, say so in one line, then give the handoff.

---

## Handoff

When the design is ready, output, in this order:

1. How many specs are needed, and for each one, in implementation order: what it covers, and why it comes at that
   point in the order (e.g. it introduces an interface a later spec uses).
2. A ready-to-fill `sei:write-specs` invocation in a fenced code block, in that skill's argument format: one
   `<path> :: <topic>` item per spec, separated by ` ;; `, with a `TODO-path` placeholder in each path slot, in
   implementation order, and nothing else. For example:

   ```text
   /sei:write-specs "TODO-path :: <topic 1> ;; TODO-path :: <topic 2>"
   ```

   The decisions stay in the conversation, which `sei:write-specs` reads; restating them in the command would duplicate
   them. The user may append a shared-instructions argument by hand.

   Each topic is a short label of a few words, just enough to tell the specs apart, with no citations or decision
   detail.

   Claude Code splits skill arguments with shell-style quoting, and `sei:write-specs` splits the argument on `;;` and
   `::`. So keep double quotes, `;;` and `::` out of every topic.

Then stop and wait. The user fills in the paths and invokes it.
