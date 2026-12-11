# 배포용 이미지 (Oracle 무료 VM에서 deploy/update.sh가 빌드·실행)
# - 컨테이너 안에서는 7860 포트로 받고, VM에서는 -p 80:7860 으로 80번 포트에 연결한다.
# - 로컬에서도 docker build/run으로 똑같이 띄워 볼 수 있다 (환경 변수는 --env-file .env).
FROM python:3.11-slim

# libgomp1: LightGBM/XGBoost 모델 로드에 필요 / tzdata: 한국 시간(Asia/Seoul) 계산용
RUN apt-get update \
    && apt-get install -y --no-install-recommends libgomp1 tzdata \
    && rm -rf /var/lib/apt/lists/*

# 서버 시계를 한국 시간으로 맞춘다 (datetime.now()·date.today()·스케줄러 첫 실행 시각이 KST 기준이 되도록)
ENV TZ=Asia/Seoul \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

RUN useradd -m -u 1000 user
USER user
ENV HOME=/home/user \
    PATH=/home/user/.local/bin:$PATH
WORKDIR /home/user/app
# 모델 캐시 볼륨이 이 폴더에 붙는다. 미리 만들어 두어야 볼륨도 user 소유로 생성된다.
RUN mkdir -p /home/user/.cache

COPY --chown=user requirements.txt .
RUN pip install --user -r requirements.txt

COPY --chown=user . .

EXPOSE 7860
CMD ["sh", "-c", "uvicorn main:app --host 0.0.0.0 --port ${PORT:-7860}"]
