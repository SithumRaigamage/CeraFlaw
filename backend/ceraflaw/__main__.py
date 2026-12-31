"""Run the CeraFlaw backend: ``python -m ceraflaw`` from the backend folder."""

from __future__ import annotations

import argparse
import logging
import os
import sys
from pathlib import Path

from . import __version__, managed
from .config import Config

log = logging.getLogger(__name__)


def _start(config: Config):
    """Create the app and start its background schedulers."""
    from .app import create_app

    app = create_app(config)
    if config.backup_enabled:
        app.extensions["ceraflaw"]["backup_scheduler"].start()
    app.extensions["ceraflaw"]["handoff_scheduler"].start()
    return app


def _serve_standalone() -> None:
    config = Config()
    logging.basicConfig(
        level=config.log_level.upper(),
        format="%(asctime)s %(levelname)s %(name)s: %(message)s",
    )
    app = _start(config)
    from waitress import serve

    log.info("CeraFlaw backend on http://%s:%s", config.host, config.port)
    serve(app, host=config.host, port=config.port, threads=8)


def _serve_managed(data_dir: Path) -> int:
    data_dir.mkdir(parents=True, exist_ok=True)
    lock = managed.acquire_lock(data_dir / managed.LOCK_FILE)
    if lock is None:
        managed.announce("already_running")
        return managed.EXIT_ALREADY_RUNNING
    managed.log_to_file(data_dir, "INFO")
    try:
        managed.prepare_environment(data_dir, os.environ)
        config = Config()
        logging.getLogger().setLevel(config.log_level.upper())
        app = _start(config)
        from waitress import create_server

        server = create_server(app, host=config.host, port=config.port, threads=8)
    except Exception as exc:
        log.exception("The backend could not start")
        managed.announce("failed", error=str(exc))
        return 1

    def leave() -> None:
        log.info("The app closed; stopping")
        managed.release_worker(app.extensions["ceraflaw"]["worker"])
        logging.shutdown()
        os._exit(0)  # request threads may be blocked on the camera or a live view

    managed.exit_with_parent(sys.stdin.buffer, leave)
    url = managed.client_url(config.host, server.effective_port)
    log.info("CeraFlaw backend %s on %s", __version__, url)
    managed.announce("ready", url=url, version=__version__)
    server.run()
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="ceraflaw", description="CeraFlaw backend")
    parser.add_argument(
        "--managed",
        metavar="DIR",
        type=Path,
        help="run for the desktop app: data in DIR, any free port, stop when stdin closes",
    )
    args = parser.parse_args(argv)
    if args.managed:
        return _serve_managed(args.managed)
    _serve_standalone()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
