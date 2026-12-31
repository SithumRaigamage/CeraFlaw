"""Fail CI when a scanner reports a high-severity finding (CF-2206).

Usage (from backend/)::

    python -m scripts.security_gate osv osv.json
    python -m scripts.security_gate sarif results/

``osv`` reads OSV-Scanner JSON, ``sarif`` reads one CodeQL SARIF file or a folder of
them. Findings scoring 7.0 (CVSS "high") or more fail the gate. A finding without a
score also fails, because an unknown severity must be looked at, not waved through.
Everything found is printed, including what does not block.
"""

from __future__ import annotations

import argparse
import json
import sys
from dataclasses import dataclass
from pathlib import Path

HIGH = 7.0


@dataclass(frozen=True)
class Finding:
    """One scanner result. ``score`` is None when the scanner gave no severity."""

    where: str
    rule: str
    score: float | None

    def blocks(self, threshold: float) -> bool:
        return self.score is None or self.score >= threshold


def _score(value: object) -> float | None:
    try:
        return float(value)  # type: ignore[arg-type]
    except (TypeError, ValueError):
        return None


def osv_findings(report: dict) -> list[Finding]:
    """Findings in OSV-Scanner JSON, one per group of aliased advisories."""
    found = []
    for result in report["results"] or []:
        for entry in result.get("packages", []):
            package = entry["package"]
            where = f"{package['name']} {package.get('version', '?')}"
            for group in entry.get("groups", []):
                rule = ", ".join(group.get("aliases") or group["ids"])
                found.append(Finding(where, rule, _score(group.get("max_severity"))))
    return found


def sarif_findings(report: dict) -> list[Finding]:
    """Security findings in a CodeQL SARIF report.

    Rules without a ``security-severity`` are code-quality rules and are skipped.
    """
    found = []
    for run in report["runs"]:
        tool = run["tool"]
        rules = {
            rule["id"]: rule.get("properties", {})
            for component in [tool["driver"], *tool.get("extensions", [])]
            for rule in component.get("rules", [])
        }
        for result in run.get("results", []):
            rule_id = result.get("ruleId") or result["rule"]["id"]
            properties = rules.get(rule_id)
            if properties is not None and "security-severity" not in properties:
                continue
            score = _score((properties or {}).get("security-severity"))
            place = (result.get("locations") or [{}])[0].get("physicalLocation", {})
            path = place.get("artifactLocation", {}).get("uri", "unknown file")
            line = place.get("region", {}).get("startLine", "?")
            found.append(Finding(f"{path}:{line}", rule_id, score))
    return found


def load(kind: str, path: Path) -> list[Finding]:
    """Read findings from ``path``. Missing or malformed reports raise."""
    if kind == "osv":
        return osv_findings(json.loads(path.read_text(encoding="utf-8")))
    files = sorted(path.glob("*.sarif")) if path.is_dir() else [path]
    if not files:
        raise FileNotFoundError(f"no .sarif files in {path}")
    return [f for file in files for f in sarif_findings(json.loads(file.read_text("utf-8")))]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Fail on high-severity scanner findings.")
    parser.add_argument("kind", choices=["osv", "sarif"])
    parser.add_argument("path", type=Path)
    parser.add_argument("--threshold", type=float, default=HIGH)
    args = parser.parse_args(argv)
    try:
        findings = load(args.kind, args.path)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        # A scan that did not produce a readable report is not a clean scan.
        print(f"Cannot read the {args.kind} report: {exc!r}", file=sys.stderr)
        return 2
    blocking = 0
    for finding in sorted(findings, key=lambda f: (f.score is not None, -(f.score or 0))):
        blocks = finding.blocks(args.threshold)
        blocking += blocks
        score = "no score" if finding.score is None else f"{finding.score:.1f}"
        print(f"{'BLOCK' if blocks else 'note '}  {score:>8}  {finding.where}  {finding.rule}")
    print(f"{len(findings)} finding(s), {blocking} at or above {args.threshold} or unscored.")
    return 1 if blocking else 0


if __name__ == "__main__":
    raise SystemExit(main())
