# Personas

## Nimal, QC inspector (primary user)

- Works shifts beside the line. Comfortable with a desktop app, not with terminals.
- Starts and stops inspections for each batch, watches the feed, notes anything odd.
- Needs: big obvious controls, clear status ("Backend connected", "Waiting for camera"), counts that update live, no way to lose a run by accident.
- Frustrations: software that needs command-line steps, errors with no explanation.

## Dilani, line supervisor / QC manager

- Responsible for quality across shifts. Reviews results, not the live feed.
- Needs: production history per batch with dates and per-type counts, totals, and later exports for reports.
- Frustrations: paper tally sheets, numbers that differ between shifts.

## Kasun, maintainer / developer

- Installs CeraFlaw on the inspection PC, sets camera and model, updates releases, and extends the code.
- Needs: one-command start, environment-variable configuration, clear docs, tests and CI he can trust, versioned releases.
- Frustrations: undocumented setup, hard-coded paths, models that only work on one machine.

## Personas added for 2.0

These personas appear in the [2.0 backlog](backlog-v2.md).

### Ruwan, field inspector (mobile-first user)

- Checks tiles away from the line: warehouse samples, pallets before dispatch, customer returns, other plants.
- Uses his phone all day; often has weak or no signal in the warehouse.
- Needs: inspect with the phone camera offline, scan batch labels, quick verdicts, sync later.

### Ayesha, plant manager

- Owns quality and cost for the whole plant, sometimes several plants.
- Looks at trends, comparisons and reports from a laptop or phone; never runs inspections.
- Needs: dashboards, Pareto and trend charts, scheduled reports, confidence that models are approved before use.

### Ishara, ML engineer

- Trains and evaluates the detection models, manages the dataset.
- Needs: versioned data, a frozen test set, reproducible training, a model registry and safe rollout to stations and phones.

### Annotator

- Labels images in the labelling tool following the guide. May be part-time QC staff.
- Needs: a clear taxonomy with examples, a prioritised queue, and feedback on label quality.

### Admin

- Sets up the organisation, plants, lines, users and roles; responsible for security and backups.
- Needs: user management, roles, audit log, retention settings and SSO.

The existing personas map to roles as follows: Inspector (Nimal) and Field inspector
(Ruwan) → Inspector role; Supervisor (Dilani) → Supervisor role; Plant manager (Ayesha) →
Manager role; Maintainer (Kasun) and Admin → Admin role; ML engineer (Ishara) and
Annotator → ML roles.
