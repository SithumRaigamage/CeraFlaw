FROM python:3.11-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends libgl1 libglib2.0-0 \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir --index-url https://download.pytorch.org/whl/cpu torch torchvision \
 && pip install --no-cache-dir -r requirements.txt

COPY ceraflaw ./ceraflaw
COPY models ./models

ENV CERAFLAW_HOST=0.0.0.0 \
    CERAFLAW_PORT=5000 \
    CERAFLAW_DB_PATH=/data/ceraflaw.db
VOLUME ["/data"]
EXPOSE 5000

HEALTHCHECK --interval=30s --timeout=5s \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5000/api/health')"

CMD ["python", "-m", "ceraflaw"]
