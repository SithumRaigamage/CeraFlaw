# PyInstaller recipe for the bundled backend (CF-1007, ADR 0015).
# From backend/:  pyinstaller packaging/ceraflaw-backend.spec --noconfirm
from pathlib import Path

from PyInstaller.utils.hooks import collect_data_files, copy_metadata

backend = Path(SPECPATH).parent  # noqa: F821 - provided by PyInstaller
licences = [
    backend.parent / "LICENSE",
    backend.parent / "NOTICE",
    backend / "build" / "THIRD-PARTY-LICENSES.txt",  # written by package.yml
]

analysis = Analysis(  # noqa: F821
    [str(backend / "packaging" / "entry.py")],
    pathex=[str(backend)],
    datas=[
        # Config looks for models/ next to the ceraflaw package.
        (str(backend / "models" / "*"), "models"),
        *collect_data_files("ultralytics", includes=["cfg/**/*.yaml"]),
        *copy_metadata("ultralytics"),
        *collect_data_files("tzdata"),  # Windows has no time zone database
        *[(str(f), ".") for f in licences if f.is_file()],
    ],
    hiddenimports=["pillow_heif", "tzdata"],
    excludes=["tkinter", "IPython", "pytest", "tensorboard", "PyQt5", "PyQt6", "PySide6"],
)
exe = EXE(  # noqa: F821
    PYZ(analysis.pure),  # noqa: F821
    analysis.scripts,
    exclude_binaries=True,
    name="ceraflaw-backend",
    console=True,  # the app talks to it over stdin and stdout
    hide_console="hide-early",
    upx=False,
)
COLLECT(exe, analysis.binaries, analysis.datas, name="ceraflaw-backend", upx=False)  # noqa: F821
