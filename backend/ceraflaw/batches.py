"""Batch ID normalisation and validation (rules B1, B9, B10, B14)."""

from __future__ import annotations

import re

MAX_BATCH_ID = 64
_INVISIBLE = dict.fromkeys(map(ord, "\u200b\u200c\u200d\u2060\ufeff"), None)
_UNSAFE = set("/\\\"'`<>|*?:")
_WHITESPACE = re.compile(r"\s+")


def normalize_batch_id(raw: object) -> str:
    """Trim, upper-case and collapse spaces; drop tabs and invisible characters."""
    text = str(raw if raw is not None else "").translate(_INVISIBLE)
    text = text.replace("\u00a0", " ").replace("\u202f", " ").replace("\t", " ")
    return _WHITESPACE.sub(" ", text).strip().upper()


def validate_batch_id(raw: object, pattern: str | None = None) -> str:
    """Return the normalised batch ID or raise ``ValueError`` with a plain message."""
    value = normalize_batch_id(raw)
    if not value:
        raise ValueError("batch_id is required")
    if len(value) > MAX_BATCH_ID:
        raise ValueError(f"batch_id must be at most {MAX_BATCH_ID} characters")
    if ".." in value or any(ch in _UNSAFE for ch in value):
        raise ValueError("batch_id contains characters that are not allowed")
    if pattern:
        try:
            matches = re.fullmatch(pattern, value) is not None
        except re.error as exc:
            raise ValueError(f"CERAFLAW_BATCH_PATTERN is invalid: {exc}") from None
        if not matches:
            raise ValueError(f"batch_id does not match the required pattern {pattern}")
    return value
