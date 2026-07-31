---
name: repo-notes
description: On-command external memory for a codebase. Keeps curated docs (summary, architecture, workstreams) in a separate local notes repo, outside the code. Use when the user runs /repo-notes with init, load, save, archive, or status — or asks to load or save repo notes / external repo memory. Never runs automatically.
---

# repo-notes

External, curated memory for the repo you are working in. Notes live in a separate notes root (its own git repo), one subdirectory per code repo. Everything is on-command: never read or write the notes root unless the user invoked this skill.

## Finding the notes root

Config lives at `~/.claude/repo-notes.json`:

```json
{
  "root": "/absolute/path/to/notes-repo",
  "repos": {
    "/absolute/path/to/some/repo": "custom-subdir-name"
  },
  "reminder": false
}
```

`reminder` is optional and read by the plugin's Stop hook, not by this skill: `false` disables the end-of-session save reminder. Leave it out to keep the reminder on.

- No config file → ask the user where the notes root should live (suggest a sibling of their repos directory, e.g. `~/Documents/Repos/repo-notes`), create the directory, write the config, and `git init` the root if it is not already a git repo.
- Subdir name for the current repo: check the `repos` overrides map first; otherwise derive `<org>__<repo>` from the git remote URL; if there is no remote, use the repo directory name. Record the mapping in `repos` only when it differs from the derived default.

## Layout (per repo)

```
<root>/<repo>/
  summary.md              # entrypoint — the only doc `load` reads unconditionally
  architecture/           # stable knowledge: code_standards.md, testing.md, <aspect>.md
  workstreams/<slug>/     # one dir per active piece of work
    checklist.md          # priorities; updated as things ship or merge
    implementation.md     # how the feature works, with file/code references
    bugs.md               # spotted bugs to validate while working
  archive/                # stale docs, date-suffixed; never read unless the user asks
```

Templates for every doc type live in this skill's `templates/` directory. Use them when creating new docs; fill the placeholder comments rather than leaving them in place.

## Commands

Dispatch on the argument to `/repo-notes <command>`.

### init

1. Resolve the config (create it if missing, as above).
2. Create `<root>/<repo>/` and scaffold `summary.md`, `architecture/`, `workstreams/`, and `archive/` from the templates. If the subdir already exists, stop and report instead of overwriting.
3. Populate initial architecture docs by inspecting the repo — bounded effort, this is a first pass, not an audit:
   - `code_standards.md`: prefer existing docs (CONTRIBUTING, style guides, lint configs). None found → infer from a sample of the code: for a backend, read a few endpoints/services; for a frontend, find design tokens, component conventions, naming patterns.
   - `testing.md`: test framework, how to run tests, layout of test files, any conventions visible in existing tests.
   - One or more `<aspect>.md` files for what the service actually does. Use judgement on granularity: several small files beat one sprawling one.
4. Write `summary.md` last: what the repo is, current focus (ask the user if unclear), and a doc index.
5. Commit in the notes root: `notes(<repo>): init`.

### load [topic]

1. Read `summary.md`. Report its `updated:` date; if any indexed doc is stale (see Rules), say so.
2. With a topic argument: read the architecture and workstream docs that match it, then summarise what is now in context.
3. Without a topic: stop at the summary and its doc index — tell the user what is available to load deeper. Do not bulk-read everything.
4. Never read `archive/` unless the user names it explicitly.

### save [workstream]

End-of-session write-back. Use the named workstream if given, otherwise infer from what the session worked on (ask if genuinely ambiguous).

1. Update or create `workstreams/<slug>/`: refresh `checklist.md` (tick shipped items, reorder priorities), update `implementation.md` with how things now work (concrete `path:line` references), append validated-or-new items to `bugs.md`.
2. If the session revealed drift in anything under `architecture/` (standards changed, testing approach shifted, service behaviour moved), update those docs now — drift-checking is part of `save`, not an ambient behaviour.
3. Update `summary.md` if the current focus or any load-bearing fact changed. Keep the doc index accurate.
4. Stamp `updated:` on every touched doc.
5. Enforce the length caps (see Rules); move overflow to `archive/`.
6. Scan the content being written for production secrets or PII before writing (see Rules).
7. Commit in the notes root: `notes(<repo>): <one-line description of the session>`.

### archive <path>

Move the doc to `<repo>/archive/` with a date suffix (`implementation.md` → `implementation-2026-07-31.md`), remove it from the summary's doc index, and commit. For a whole workstream (shipped, no longer active), move the directory to `archive/<slug>-YYYY-MM-DD/`.

### status

Read frontmatter only — do not load doc bodies. Report: each doc with its `updated:` date, anything stale flagged, active workstreams with their `status:`. Cheap staleness overview, not a content dump.

## Rules

- **No production secrets or PII.** Mock data and test credentials only. If session material contains real secrets, redact them and note that a redaction happened.
- **Length caps, enforced on save**: `summary.md` ≤ 60 lines, `implementation.md` ≤ 150 lines, `checklist.md` and `bugs.md` ≤ 40 lines each. Over cap → move the oldest or least-relevant content to `archive/` with a date suffix, keep the live doc lean.
- **Frontmatter on every doc**: `updated: YYYY-MM-DD`. Workstream docs also carry `status: active | paused | shipped`.
- **Staleness**: a doc not updated in 90 days is stale. When loading one, say so and verify its claims against the code before relying on them.
- **Archive is stale-until-verified.** Never browse it for context; only enter it when the user asks, and verify anything found there before use.
- **Write plainly.** Short sentences, concrete file references, no filler. These docs are read by future sessions under token pressure — every line must earn its place.
