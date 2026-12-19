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
| `/check-adaptive-ui` | Format, analyze and test a UI change at phone (390x844) and desktop (1400x1000) sizes. |
| `/add-api-endpoint` | Add or change an endpoint across route, tests, Dart client, fakes, OpenAPI and docs. |
| `/change-db-schema` | Change the SQLite schema with a guarded migration, upgrade test and docs. |
| `/benchmark-model` | Compare YOLO weights on one validation set against the mAP50 >= 0.80 gate. |
| `/audit-dataset` | Check class balance, label quality and split leakage; plan augmentation. |
| `/add-defect-class` | Add a new defect type across model config, detector, database, API, app and docs. |
| `/write-user-story` | Add or update a story in `docs/product/user-stories.md` in the house format. |
| `/update-docs` | Find and fix docs a change made out of date. |
| `/release` | Prepare a release: changelog, versions, PRs and tag. Only runs when you invoke it. |
| `/security-check` | Review a change against the threat model and update the security architecture doc. |

## Plugins

`.claude/settings.json` registers two extra marketplaces and enables these plugins for
everyone who trusts the folder:

| Plugin | Marketplace | What it adds |
|---|---|---|
| `dart-flutter` | `flutter/agent-plugins` | Official Flutter and Dart skills (responsive layouts, routing, tests, analyzer fixes) and the Dart MCP server. |
| `document-skills` | `anthropics/skills` | PDF, XLSX, DOCX and PPTX skills for inspection reports and exports. |
| `pyright-lsp` | official | Python type checking and go-to-definition. Needs `npm i -g pyright`. |
| `security-guidance` | official | Warnings on risky edits and a security review of each diff. |
| `code-review`, `pr-review-toolkit` | official | Multi-agent PR review, test and error-handling reviewers. |
| `claude-md-management` | official | Audit and update the `CLAUDE.md` files. |
| `frontend-design` | official | Design guidance for new screens. |
| `playwright` | official | Drive the Flutter web build in a browser for screenshots and checks. |
| `fiftyone` | official | Dataset curation, duplicate finding and model evaluation for the defect dataset. |
| `skill-creator` | official | Write and test new project skills. |

The official marketplace registers itself. After you trust the folder, Claude Code
registers the other two; then install each plugin once per machine:

```bash
claude plugin install dart-flutter@dart-flutter --scope project
claude plugin install document-skills@anthropic-agent-skills --scope project
claude plugin install pyright-lsp@claude-plugins-official --scope project
# ...and the same for each plugin in the table, or pick them in /plugin
```

Turn one off for yourself with `claude plugin disable <name>` or in
`.claude/settings.local.json`.

Claude picks the right skill from your request, or you can type the slash command.
Ask "review my changes with the reviewer agent" before opening a PR.

## Tips

- Start a session from the repository root so `CLAUDE.md` and `.claude/` load.
- Approve the project's settings when Claude Code asks you to trust the folder; allow
  rules only apply after that.
- Keep `CLAUDE.md` short and true. When a convention changes, update it in the same PR.
