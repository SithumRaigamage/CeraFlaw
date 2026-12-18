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
