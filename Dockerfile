# ==============================================================================
# WeerWi v9.0 — Multi-Stage Production Dockerfile (Flutter Web PWA + FastAPI)
# ==============================================================================

# Stage 1: Build Flutter Web PWA
FROM ghcr.io/cirruslabs/flutter:stable AS web-builder
WORKDIR /build
COPY flutter/pubspec.yaml ./
RUN flutter pub get
COPY flutter ./
RUN rm -f pubspec.lock && flutter pub get && flutter build web --release --no-wasm-dry-run && \
    python3 -c "import re; p='build/web/flutter_bootstrap.js'; s=open(p,'r',encoding='utf-8').read(); s=s.replace('\"mainJsPath\":\"main.dart.js\"','\"mainJsPath\":\"main.dart.js?v=9.0\"'); s=re.sub(r'_flutter\.loader\.load\(\{.*?\}\);','_flutter.loader.load({ config: { renderer: \"canvaskit\" } });',s,flags=re.S); open(p,'w',encoding='utf-8').write(s)"

# Stage 2: Production FastAPI + NASA JPL DE421 + PostgreSQL/SQLite Runtime
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8000 \
    WEERWI_ENV=production

WORKDIR /srv/weerwi

COPY app/requirements.txt ./app/requirements.txt
RUN pip install --no-cache-dir -r ./app/requirements.txt

COPY app ./app
COPY --from=web-builder /build/build/web ./flutter/build/web

WORKDIR /srv/weerwi/app
RUN python -c "from skyfield.api import Loader; Loader('.')('de421.bsp')"
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=3)" || exit 1

CMD ["sh", "-c", "uvicorn main:app --host 0.0.0.0 --port ${PORT:-8000} --workers ${WEB_CONCURRENCY:-2}"]
