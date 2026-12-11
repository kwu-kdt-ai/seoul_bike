#!/usr/bin/env bash
# 최신 master 코드로 이미지를 다시 빌드하고 서버 컨테이너를 교체한다.
# VM에서 직접 실행하거나, GitHub Actions(deploy-oracle.yml)가 SSH로 실행한다.
set -euo pipefail
cd "$(dirname "$0")/.."

# usermod 직후처럼 docker 그룹이 아직 적용 안 된 세션에서는 sudo로 실행한다.
DOCKER="docker"
$DOCKER info >/dev/null 2>&1 || DOCKER="sudo docker"

git fetch origin master
git reset --hard origin/master   # 배포용 폴더라 로컬 수정은 두지 않는다 (.env는 git이 건드리지 않음)

$DOCKER build -t seoul-bike .
$DOCKER rm -f seoul-bike 2>/dev/null || true
$DOCKER run -d --name seoul-bike --restart unless-stopped \
  --env-file .env -p 80:7860 seoul-bike
$DOCKER image prune -f >/dev/null

echo "배포 완료. 로그 보기: $DOCKER logs -f seoul-bike"
