# 0014. Release CeraFlaw under AGPL-3.0

- Status: Accepted
- Date: 2026-12-31

## Context

CeraFlaw's code was MIT, but the backend runs on Ultralytics YOLO. Ultralytics and the
weights trained with it are AGPL-3.0 unless a commercial licence is bought, so a release
that includes them has to meet the AGPL whatever our own licence says. CF-2510 needs a
written decision before CeraFlaw is sold. The options were a commercial Ultralytics
licence, an AGPL release, or another detector.

## Decision

- CeraFlaw is released as open source under **AGPL-3.0**, version 3 only, from the next
  release. `LICENSE` holds the text.
- Versions up to 1.1.0 stay available under MIT. `NOTICE` keeps the MIT copyright notice,
  because contributions made under it are still in the code.
- New contributions are accepted under AGPL-3.0.

## Consequences

- Easier: our licence and Ultralytics' now match, with no licence fee.
- Easier: CeraFlaw can still be sold. Customers pay for set-up, model tuning, hosting and
  support rather than for permission to use the code.
- Harder: anyone who receives CeraFlaw may use, change and share it, including
  competitors. Closed-source editions are not possible while Ultralytics is included.
- Harder: section 13 requires a modified version that people use over a network to offer
  them its source. The app (**More > Source code and licences**) and `GET /api/health`
  show the source address; whoever modifies CeraFlaw must change it (`SOURCE_URL`).
- Risk: Apple's App Store terms have conflicted with GPL-family licences. An iOS build
  must not bundle Ultralytics or its weights, and the contributors should agree an App
  Store exception for their own code. Settle this in CF-1101 before publishing on iOS.
- Open: the licence of the training images is not recorded (see the
  [model card](../../ml/model-card.md)). This decision does not settle it.
- A later move to RF-DETR ([ADR 0012](0012-rf-detr-and-extended-taxonomy.md)) would remove
  the Ultralytics obligation and allow this decision to be revisited, with the agreement
  of everyone who contributed under AGPL.
