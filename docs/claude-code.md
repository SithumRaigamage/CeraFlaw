# Working on CeraFlaw with Claude Code

The repository is set up so [Claude Code](https://code.claude.com) knows the project's
commands, conventions and docs.

## What is set up

| Path | Purpose |
|---|---|
| `CLAUDE.md` | Project overview, repo map, commands, rules and gotchas. Loaded every session. |
| `backend/CLAUDE.md`, `frontend/CLAUDE.md` | Module maps, conventions and testing patterns for each side. Loaded when Claude works in that folder. |
| `.claude/settings.json` | Shared permissions: tests, lint, format and read-only git run without prompts; push and tag ask first; `.env` reads and edits to model weights are denied. |
| `.claude/hooks/format.sh` | After Claude edits a file: `ruff format` for Python, `dart format` for Dart. Skips quietly if the tool isn't installed. |
| `.claude/skills/` | Project skills (below). |
| `.claude/agents/reviewer.md` | Review subagent that checks a diff against the conventions, tests and docs. |

Personal overrides go in `.claude/settings.local.json`, which git ignores.

## Skills

| Skill | Use it to |
|---|---|
| `/run-app` | Start the backend (on the sample video by default) and the desktop app, and smoke-test the API. |
| `/add-api-endpoint` | Add or change an endpoint across route, tests, Dart client, fakes, OpenAPI and docs. |
| `/add-defect-class` | Add a new defect type across model config, detector, database, API, app and docs. |
| `/write-user-story` | Add or update a story in `docs/product/user-stories.md` in the house format. |
| `/update-docs` | Find and fix docs a change made out of date. |
| `/release` | Prepare a release: changelog, versions, PRs and tag. Only runs when you invoke it. |

Claude picks the right skill from your request, or you can type the slash command.
Ask "review my changes with the reviewer agent" before opening a PR.

## Tips

- Start a session from the repository root so `CLAUDE.md` and `.claude/` load.
- Approve the project's settings when Claude Code asks you to trust the folder; allow
  rules only apply after that.
- Keep `CLAUDE.md` short and true. When a convention changes, update it in the same PR.
