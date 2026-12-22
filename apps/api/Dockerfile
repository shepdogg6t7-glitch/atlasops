# syntax=docker/dockerfile:1

FROM python:3.10-slim AS builder

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    TORCH_HOME=/opt/models/torch \
    SENTENCE_TRANSFORMERS_HOME=/opt/models/sentence_transformers \
    HF_HOME=/opt/models/huggingface

WORKDIR /build

RUN apt-get update \
    && apt-get install -y --no-install-recommends gcc libpq-dev ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

COPY apps/api/requirements.txt .

# Use patched packaging tools, then remove pip from the runtime virtualenv.
RUN pip install --upgrade "pip>=25.0" "setuptools>=78.1.1" "wheel>=0.46.2" "jaraco.context>=6.1.0" \
    && pip install torch==2.14.0 --index-url https://download.pytorch.org/whl/cpu --no-deps \
    && pip install -r requirements.txt \
    && pip uninstall -y pip

# Pre-download the embedding model into a shared path readable by non-root runtime users.
RUN python -c "from sentence_transformers import SentenceTransformer; SentenceTransformer('all-MiniLM-L6-v2')"


FROM python:3.10-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" \
    TORCH_HOME=/opt/models/torch \
    SENTENCE_TRANSFORMERS_HOME=/opt/models/sentence_transformers \
    HF_HOME=/opt/models/huggingface \
    HF_HUB_OFFLINE=1

WORKDIR /app

RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && apt-get install -y --no-install-recommends libpq5 libgomp1 ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && /usr/local/bin/pip install --no-cache-dir --upgrade "pip>=25.0" "setuptools>=78.1.1" "wheel>=0.46.2" \
    && /usr/local/bin/python -m pip uninstall -y pip

RUN groupadd --gid 10001 appgroup \
    && useradd --uid 10001 --gid appgroup --shell /usr/sbin/nologin --create-home appuser

COPY --from=builder /opt/venv /opt/venv
COPY --from=builder --chown=appuser:appgroup /opt/models /opt/models
COPY --chown=appuser:appgroup docker-entrypoint.sh /docker-entrypoint.sh
COPY --chown=appuser:appgroup apps/api ./apps/api

RUN chmod +x /docker-entrypoint.sh

USER appuser

EXPOSE 8000

ENTRYPOINT ["/docker-entrypoint.sh"]
CMD ["uvicorn", "apps.api.main:app", "--host", "0.0.0.0", "--port", "8000"]
