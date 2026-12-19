"""Shift calendar helpers (rules S2, S3, S8, S9, S14)."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import UTC, date, datetime, time, timedelta
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

DEFAULT_SHIFTS = "A=06:00-14:00,B=14:00-22:00,C=22:00-06:00"


@dataclass(frozen=True)
class Shift:
    name: str
    start: time
    end: time

    @property
    def overnight(self) -> bool:
        return self.end <= self.start


def parse_shifts(raw: str) -> list[Shift]:
    """Parse ``A=06:00-14:00,B=14:00-22:00`` into shifts. Raises ``ValueError``."""
    shifts: list[Shift] = []
    for item in raw.split(","):
        item = item.strip()
        if not item:
            continue
        if "=" not in item or "-" not in item.split("=", 1)[1]:
            raise ValueError(f"invalid shift definition: {item!r}")
        name, span = item.split("=", 1)
        start_raw, end_raw = span.split("-", 1)
        try:
            start = time.fromisoformat(start_raw.strip())
            end = time.fromisoformat(end_raw.strip())
        except ValueError:
            raise ValueError(f"invalid shift time in {item!r}") from None
        if not name.strip():
            raise ValueError("shift name is required")
        shifts.append(Shift(name.strip().upper(), start, end))
    if not shifts:
        raise ValueError("at least one shift is required")
    names = [s.name for s in shifts]
    if len(names) != len(set(names)):
        raise ValueError("shift names must be unique")
    return shifts


def check_timezone(name: str) -> ZoneInfo:
    try:
        return ZoneInfo(name)
    except (ZoneInfoNotFoundError, ValueError):
        raise ValueError(f"unknown timezone: {name!r}") from None


def resolve_shift(now_utc: datetime, tz_name: str, shifts: list[Shift]) -> tuple[str, str]:
    """Return ``(shift_name, shift_start_date)`` for an instant (rule S2).

    An overnight shift is assigned to the date on which it started.
    """
    tz = check_timezone(tz_name)
    if now_utc.tzinfo is None:
        now_utc = now_utc.replace(tzinfo=UTC)
    local = now_utc.astimezone(tz)
    minutes = local.hour * 60 + local.minute
    for shift in shifts:
        start = shift.start.hour * 60 + shift.start.minute
        end = shift.end.hour * 60 + shift.end.minute
        if start < end:
            if start <= minutes < end:
                return shift.name, local.date().isoformat()
        else:  # overnight, or a 24-hour shift when start == end
            if minutes >= start:
                return shift.name, local.date().isoformat()
            if start == end or minutes < end:
                return shift.name, (local.date() - timedelta(days=1)).isoformat()
    raise ValueError(f"no shift covers {local.isoformat()}")


def shift_start_date(shift: Shift, day: date, tz_name: str) -> datetime:
    """UTC instant at which ``shift`` starts on ``day``."""
    tz = check_timezone(tz_name)
    return datetime.combine(day, shift.start, tzinfo=tz).astimezone(UTC)


def shift_window(shift: Shift, day: date, tz_name: str) -> tuple[datetime, datetime]:
    """UTC start and end of a shift that starts on ``day``."""
    start = shift_start_date(shift, day, tz_name)
    tz = check_timezone(tz_name)
    end_day = day + timedelta(days=1) if shift.end <= shift.start else day
    end = datetime.combine(end_day, shift.end, tzinfo=tz).astimezone(UTC)
    return start, end


def previous_shift(now_utc: datetime, tz_name: str, shifts: list[Shift]) -> tuple[Shift, date]:
    """The shift that ends most recently at or before ``now_utc``."""
    tz = check_timezone(tz_name)
    if now_utc.tzinfo is None:
        now_utc = now_utc.replace(tzinfo=UTC)
    local_now = now_utc.astimezone(tz)
    best: tuple[datetime, Shift, date] | None = None
    for day_offset in range(0, 4):
        day = local_now.date() - timedelta(days=day_offset)
        for shift in shifts:
            start, end = shift_window(shift, day, tz_name)
            # a shift is "last shift" once its window has ended
            if end <= now_utc:
                if best is None or end > best[0]:
                    best = (end, shift, day)
    if best is None:
        # very first day of the calendar: point at the shift containing yesterday
        day = local_now.date() - timedelta(days=1)
        return shifts[-1], day
    return best[1], best[2]


def shifts_between(start_utc: datetime, end_utc: datetime, shifts: list[Shift]) -> int:
    """Rough count of shift boundaries between two instants (for review age)."""
    if end_utc <= start_utc:
        return 0
    avg = sum(
        (shift.end.hour * 60 + shift.end.minute - shift.start.hour * 60 - shift.start.minute) % 1440
        or 1440
        for shift in shifts
    ) / len(shifts)
    hours = (end_utc - start_utc).total_seconds() / 3600
    return max(1, int(hours // (avg / 60)))
