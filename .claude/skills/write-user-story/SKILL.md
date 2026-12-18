---
name: write-user-story
description: Write or update a CeraFlaw user story in docs/product/user-stories.md in the house format with ID, persona, priority, status and Given/When/Then acceptance criteria. Use when the user describes a feature, asks for a story or backlog item, or a feature's status changes.
---

# Write a user story

1. Read `docs/product/user-stories.md` and `docs/product/personas.md`.
2. Pick the epic (1 connection, 2 start, 3 live monitoring, 4 finish, 5 history, 6 notes, 7 settings, 8 help, 9 detection engine, 10 install/release). If none fits, add a new epic with the next number.
3. ID: `CF-<epic><nn>` with the next free number in that epic (epic 10 uses `CF-10nn`).
4. Write it in this exact format, with blank lines as shown (markdownlint enforces them):

   ```markdown
   ### CF-<id> <Short title in sentence case>

   **As a** <Inspector | Supervisor | Maintainer>, **I want** <capability>, **so that** <benefit>.

   *Priority:* <Must | Should | Could | Won't for now> · *Status:* <To do | Partial | Done>

   - Given <context>, when <action>, then <observable outcome>.
   ```

5. Acceptance criteria must be testable and observable (what the user sees or what the API returns), cover the error or empty case, and name exact UI text when it matters.
6. Status must be true for the code on the current branch. Check the code before marking **Done** or **Partial**, and note the gap for Partial in brackets after the status.
7. Add or update the row in the **Summary** table at the top, keeping ID order.
8. If the story changes scope or release plans, update `docs/product/roadmap.md`; if it adds a requirement, add it to `docs/product/requirements.md` with a trace to the story.
9. Optionally, if the user asks, create a GitHub issue with the story text and label `story`.
