#!/usr/bin/env bash
# 최신 main 코드로 이미지를 다시 빌드하고 서버 컨테이너를 교체한다.
# VM에서 직접 실행하거나, GitHub Actions(deploy-oracle.yml)가 SSH로 실행한다.
set -euo pipefail
cd "$(dirname "$0")/.."

# usermod 직후처럼 docker 그룹이 아직 적용 안 된 세션에서는 sudo로 실행한다.
DOCKER="docker"
$DOCKER info >/dev/null 2>&1 || DOCKER="sudo docker"

if [ -z "${UPDATE_REEXEC:-}" ]; then
  git fetch origin main
  git reset --hard origin/main   # 배포용 폴더라 로컬 수정은 두지 않는다 (.env는 git이 건드리지 않음)
  # 이 스크립트 자체가 바뀌었을 수 있으므로, 방금 받은 새 버전으로 다시 실행한다.
  # (그대로 두면 이미 읽어 둔 옛 버전이 끝까지 실행된다)
  UPDATE_REEXEC=1 exec bash deploy/update.sh
fi

$DOCKER build -t seoul-bike .
$DOCKER rm -f seoul-bike 2>/dev/null || true

# .env에 SITE_DOMAIN이 있으면 Caddy가 80/443을 받아 HTTPS로 서비스한다.
# 없으면 예전처럼 앱이 80번 포트를 직접 받는다 (HTTP만).
SITE_DOMAIN=$(grep -E '^SITE_DOMAIN=' .env | tail -1 | cut -d= -f2- | tr -d '"'"'"' \r' || true)

# 모델 캐시(~/.cache/seoul_bike_models)를 볼륨에 두어, 다시 배포해도 모델을 새로 받지 않게 한다.
if [ -n "$SITE_DOMAIN" ]; then
  $DOCKER network inspect seoul-bike-net >/dev/null 2>&1 || $DOCKER network create seoul-bike-net >/dev/null
  $DOCKER run -d --name seoul-bike --restart unless-stopped --network seoul-bike-net \
    --env-file .env -v seoul-bike-cache:/home/user/.cache seoul-bike
  mkdir -p "$HOME/caddy-sites"   # 같은 VM을 쓰는 다른 서비스의 접속 설정 (없으면 비어 있음)
  # 인증서는 caddy-data 볼륨에 보관한다 (다시 배포해도 새로 발급받지 않도록).
  $DOCKER rm -f seoul-bike-caddy 2>/dev/null || true
  $DOCKER run -d --name seoul-bike-caddy --restart unless-stopped --network seoul-bike-net \
    -p 80:80 -p 443:443 -e SITE_DOMAIN="$SITE_DOMAIN" \
    -v "$PWD/deploy/Caddyfile:/etc/caddy/Caddyfile:ro" \
    -v "$HOME/caddy-sites:/etc/caddy/sites:ro" \
    -v caddy-data:/data -v caddy-config:/config caddy:2
else
  $DOCKER rm -f seoul-bike-caddy 2>/dev/null || true
  $DOCKER run -d --name seoul-bike --restart unless-stopped \
    --env-file .env -p 80:7860 -v seoul-bike-cache:/home/user/.cache seoul-bike
fi
$DOCKER image prune -f >/dev/null

echo "배포 완료. 로그 보기: $DOCKER logs -f seoul-bike"
