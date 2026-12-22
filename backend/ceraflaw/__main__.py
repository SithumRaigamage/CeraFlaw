"""Run the CeraFlaw backend: ``python -m ceraflaw`` from the backend folder."""

from __future__ import annotations

import logging

from .app import create_app
from .config import Config


def main() -> None:
    config = Config()
    logging.basicConfig(
        level=config.log_level.upper(),
        format="%(asctime)s %(levelname)s %(name)s: %(message)s",
    )
    app = create_app(config)
    if config.backup_enabled:
        app.extensions["ceraflaw"]["backup_scheduler"].start()
    app.extensions["ceraflaw"]["handoff_scheduler"].start()
    from waitress import serve

    logging.getLogger(__name__).info("CeraFlaw backend on http://%s:%s", config.host, config.port)
    serve(app, host=config.host, port=config.port, threads=8)


if __name__ == "__main__":
    main()
