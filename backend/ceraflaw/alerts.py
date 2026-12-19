"""Configurable alert rules for batch defect rates and line runs (CF-1902, CF-1905)."""

from __future__ import annotations

from collections.abc import Mapping
from dataclasses import asdict, dataclass, replace
from typing import Any


@dataclass(frozen=True)
class AlertRules:
    """Thresholds that trigger persistent alerts for batches and line runs."""

    enabled: bool = True
    batch_fail_rate_pct: float = 20.0
    batch_min_records: int = 5
    line_defect_limit: int = 5
    crack_alert: bool = True

    def validate(self) -> AlertRules:
        if not 0.0 < self.batch_fail_rate_pct <= 100.0:
            raise ValueError("batch_fail_rate_pct must be between 0 and 100 (exclusive of 0)")
        if self.batch_min_records < 1:
            raise ValueError("batch_min_records must be at least 1")
        if self.line_defect_limit < 1:
            raise ValueError("line_defect_limit must be at least 1")
        return self

    def updated(self, changes: Mapping[str, Any]) -> AlertRules:
        unknown = set(changes) - set(asdict(self))
        if unknown:
            raise ValueError(f"unknown alert setting(s): {', '.join(sorted(unknown))}")
        parsed: dict[str, Any] = {}
        for key, value in changes.items():
            if key in {"enabled", "crack_alert"}:
                if not isinstance(value, bool):
                    raise ValueError(f"{key} must be true or false")
                parsed[key] = value
            elif key in {"batch_min_records", "line_defect_limit"}:
                if isinstance(value, bool) or not isinstance(value, int):
                    raise ValueError(f"{key} must be an integer")
                parsed[key] = value
            else:
                if isinstance(value, bool) or not isinstance(value, int | float):
                    raise ValueError(f"{key} must be a number between 0 and 100")
                parsed[key] = float(value)
        return replace(self, **parsed).validate()

    def as_dict(self) -> dict[str, Any]:
        return asdict(self)
