"""Write the licence texts of every installed package into one file.

    python packaging/collect_licences.py build/THIRD-PARTY-LICENSES.txt

Run it in the environment PyInstaller bundles from. Most licences require their text to
travel with the program.
"""

from __future__ import annotations

import re
import sys
import sysconfig
from importlib.metadata import Distribution, distributions
from pathlib import Path

LICENCE_FILE = re.compile(r"(^|/)(licen[cs]es?/|(licen[cs]e|copying|notice|authors)[^/]*$)", re.I)
RULE = "=" * 88


def describe(dist: Distribution) -> str:
    """Name, version, declared licence and all licence files of one package."""
    meta = dist.metadata
    declared = meta.get("License-Expression") or "; ".join(
        c.removeprefix("License :: ") for c in meta.get_all("Classifier", []) if "License" in c
    )
    # Older packages put the licence, sometimes its whole text, in this field.
    declared = declared or meta.get("License") or "not declared"
    lines = [f"{meta['Name']} {dist.version}", f"Licence: {declared}"]
    if home := meta.get("Home-page") or next(iter(meta.get_all("Project-URL", [])), None):
        lines.append(f"Project: {home}")
    for file in dist.files or []:
        if LICENCE_FILE.search(file.as_posix()) and file.suffix not in {".py", ".pyc"}:
            path = Path(dist.locate_file(file))
            if path.is_file():
                lines += ["", f"--- {file.name} ---", path.read_text("utf-8", errors="replace")]
    return "\n".join(lines)


def main() -> None:
    target = Path(sys.argv[1])
    packages = {d.metadata["Name"].lower(): d for d in distributions() if d.metadata["Name"]}
    parts = [describe(packages[name]) for name in sorted(packages)]
    python_licence = Path(sysconfig.get_path("stdlib")) / "LICENSE.txt"
    if python_licence.is_file():
        parts.insert(0, f"Python {sys.version.split()[0]}\n\n{python_licence.read_text('utf-8')}")
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(f"\n\n{RULE}\n".join(parts) + "\n", encoding="utf-8")
    missing = [name for name in sorted(packages) if "\n--- " not in describe(packages[name])]
    print(f"{len(packages)} packages; no licence file in: {', '.join(missing) or 'none'}")


if __name__ == "__main__":
    main()
