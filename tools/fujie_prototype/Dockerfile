# Cloudflare Containers require linux/amd64. Docker Compose on Apple Silicon can
# still use this image; Wrangler builds the same target for the cloud deployment.
FROM --platform=linux/amd64 python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

RUN apt-get update \
    && apt-get install --no-install-recommends -y libsndfile1 \
    && rm -rf /var/lib/apt/lists/*

COPY tools/fujie_prototype/fujielab-asr-main /opt/fujielab-asr

RUN python -m pip install --upgrade pip \
    && python -m pip install --no-cache-dir \
        --index-url https://download.pytorch.org/whl/cpu \
        "torch==2.10.0+cpu" \
        "torchaudio==2.10.0+cpu" \
    && python -m pip install --no-cache-dir \
        "fastapi==0.168.1" \
        "uvicorn==0.58.0" \
        "numpy==2.5.5" \
        "scipy==1.18.1" \
        "soundfile==0.14.0" \
        "kaldi-native-fbank==1.24.0" \
        "huggingface_hub==2.7.0" \
    && python -m pip install --no-deps -e /opt/fujielab-asr

COPY tools/fujie_prototype/server.py /app/server.py

EXPOSE 8765

ENTRYPOINT ["python", "/app/server.py"]
CMD ["--host", "0.0.0.0", "--port", "8765"]
