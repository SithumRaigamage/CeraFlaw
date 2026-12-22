.PHONY: setup test lint backend-demo app-macos app-chrome app-ios demo benchmark

VENV_PY := .venv/bin/python
VENV_PIP := .venv/bin/pip

setup:
	python3 -m venv .venv
	$(VENV_PIP) install -r backend/requirements.txt -r backend/requirements-dev.txt
	cd frontend && flutter pub get

test:
	cd backend && ../$(VENV_PY) -m pytest -v
	cd frontend && flutter test

lint:
	cd backend && ../$(VENV_PY) -m ruff check .
	cd frontend && dart format --output=none --set-exit-if-changed lib test && flutter analyze

backend-demo:
	cd backend && CERAFLAW_CAMERA=tests/data/sample.mp4 CERAFLAW_HOST=0.0.0.0 ../$(VENV_PY) -m ceraflaw

app-macos:
	cd frontend && flutter run -d macos

app-chrome:
	cd frontend && flutter run -d chrome

app-ios:
	cd frontend && flutter run -d ios

demo:
	chmod +x scripts/dev.sh && ./scripts/dev.sh macos

benchmark:
	cd backend && ../$(VENV_PY) scripts/benchmark_models.py
