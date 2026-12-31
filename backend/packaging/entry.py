"""PyInstaller entry point for the bundled backend."""

import multiprocessing

from ceraflaw.__main__ import main

if __name__ == "__main__":
    multiprocessing.freeze_support()  # PyTorch may start helper processes
    raise SystemExit(main())
