"""CF-2206: the CI gate blocks high-severity findings and unreadable reports."""

from __future__ import annotations

import json

import pytest

from scripts.security_gate import main


def osv(*severities: str) -> dict:
    groups = [
        {"ids": [f"GHSA-{i}"], "aliases": [f"CVE-{i}"], "max_severity": s}
        for i, s in enumerate(severities)
    ]
    package = {"name": "pillow", "version": "13.0.0", "ecosystem": "PyPI"}
    return {"results": [{"packages": [{"package": package, "groups": groups}]}]}


def sarif(properties: dict, *, in_extension: bool = False) -> dict:
    rules = [{"id": "py/rule", "properties": properties}]
    tool: dict = {"driver": {"name": "CodeQL", "rules": [] if in_extension else rules}}
    if in_extension:
        tool["extensions"] = [{"name": "codeql/python-queries", "rules": rules}]
    location = {
        "physicalLocation": {
            "artifactLocation": {"uri": "ceraflaw/app.py"},
            "region": {"startLine": 12},
        }
    }
    return {"runs": [{"tool": tool, "results": [{"ruleId": "py/rule", "locations": [location]}]}]}


def run(tmp_path, kind: str, report: object) -> int:
    path = tmp_path / f"report.{kind}"
    path.write_text(json.dumps(report), encoding="utf-8")
    return main([kind, str(path)])


@pytest.mark.parametrize(
    ("severities", "code"),
    [
        ([], 0),
        (["5.7"], 0),
        (["6.9"], 0),
        (["7.0"], 1),
        (["5.7", "9.8"], 1),
        ([""], 1),  # unknown severity needs a human
    ],
)
def test_osv_threshold(tmp_path, severities, code):
    assert run(tmp_path, "osv", osv(*severities)) == code


def test_osv_lists_findings_that_do_not_block(tmp_path, capsys):
    assert run(tmp_path, "osv", osv("5.7")) == 0
    out = capsys.readouterr().out
    assert "pillow 13.0.0" in out
    assert "CVE-0" in out


@pytest.mark.parametrize("in_extension", [False, True])
@pytest.mark.parametrize(("severity", "code"), [("7.5", 1), ("4.3", 0)])
def test_sarif_threshold(tmp_path, severity, code, in_extension):
    report = sarif({"security-severity": severity}, in_extension=in_extension)
    assert run(tmp_path, "sarif", report) == code


def test_sarif_skips_quality_rules(tmp_path):
    assert run(tmp_path, "sarif", sarif({"tags": ["maintainability"]})) == 0


def test_sarif_folder(tmp_path):
    report = sarif({"security-severity": "8.1"})
    (tmp_path / "python.sarif").write_text(json.dumps(report), encoding="utf-8")
    assert main(["sarif", str(tmp_path)]) == 1


@pytest.mark.parametrize("kind", ["osv", "sarif"])
@pytest.mark.parametrize("content", ["", "{}", "[]"])
def test_unreadable_report_is_not_a_pass(tmp_path, kind, content):
    path = tmp_path / "report"
    path.write_text(content, encoding="utf-8")
    assert main([kind, str(path)]) == 2


def test_missing_report_is_not_a_pass(tmp_path):
    assert main(["osv", str(tmp_path / "absent.json")]) == 2
    assert main(["sarif", str(tmp_path)]) == 2  # folder without reports
