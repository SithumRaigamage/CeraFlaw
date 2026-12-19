# 0010. One verdict engine for PASS / REVIEW / FAIL

- Status: Accepted
- Date: 2026-12-19

## Context

Spot-checks and line runs compute verdicts in different places with different rules.
`detector.inspect_image` uses confidence and count rules; `db._compute_verdict` marks a
line run FAIL on any defect and never REVIEW. Started runs default to PASS, so a crash
leaves a false PASS. Severity labels use 0.65 while the verdict uses 0.60. A blurred or
empty photo returns PASS. The product cannot be sold as a QC tool while a PASS can mean
"not inspected". See [MVP+ scope](../../product/mvp-plus-scope.md).

## Decision

1. A single `ceraflaw/verdict.py` module computes every verdict. `detector.py` and
   `db.py` call it; neither has its own rules.
2. Thresholds come from config: detection 0.25 (`CERAFLAW_CONFIDENCE`), review 0.40
   (`CERAFLAW_REVIEW_CONF`), fail 0.60 (`CERAFLAW_FAIL_CONF`). Severity labels use the
   same review/fail thresholds.
3. Boxes overlapping with IoU > 0.5 are merged before counting.
4. Rules, in order: RETAKE (photo quality gate) → INCOMPLETE (run not finished) →
   FAIL (any detection >= fail; spot-check 2+ detections >= review; line run counted
   defects >= `CERAFLAW_RUN_FAIL_DEFECTS`, default 5) → REVIEW (crack from detection
   threshold to < fail; other defect from review to < fail) → PASS.
5. `CERAFLAW_CRACK_ALWAYS_FAILS=true` makes any crack FAIL for strict plants.
6. Each record stores `ai_verdict`, `final_verdict`, `rule_version`, thresholds, model
   name and checksum. A human resolution changes only `final_verdict`.
7. The line-run rule in point 4 is interim until per-tile verdicts (CF-1601, CF-1602).

## Consequences

- Line and phone results mean the same thing, and old verdicts can be re-explained.
- Some line runs that were FAIL become REVIEW, which adds review work for supervisors;
  the REVIEW queue (CF-2503) is required in the same release.
- Changing a rule requires bumping `rule_version` and a test for every rules-table row.
- A schema migration adds `status`, `ai_verdict`, `final_verdict` and provenance columns;
  existing unfinished rows become INCOMPLETE.
