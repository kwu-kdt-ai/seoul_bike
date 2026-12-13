#!/usr/bin/env bash
# Oracle Cloud 무료 VM(Ubuntu)에서 처음 한 번만 실행한다.
#   1) Docker·git 설치  2) 80번 포트 열기  3) 코드 받기  4) 서버 빌드·실행
# 사용법: bash setup_oracle.sh   (실행 전에 ~/seoul_bike/.env 를 만들어 두거나, 처음 실행 후 안내대로 만든다)
set -euo pipefail

REPO_URL="https://github.com/kwu-kdt-ai/seoul_bike.git"
APP_DIR="$HOME/seoul_bike"

sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y docker.io git iptables-persistent
sudo usermod -aG docker "$USER"

# 메모리가 2GB보다 작은 VM(AMD 무료 인스턴스 1GB)은 모델 로드 중 메모리가 모자라므로 스왑 2GB를 만든다.
if [ "$(free -m | awk '/^Mem:/{print $2}')" -lt 2000 ] && [ ! -f /swapfile ]; then
  sudo fallocate -l 2G /swapfile
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile
  sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
fi

# Oracle Ubuntu 이미지는 VM 안의 방화벽(iptables)이 22번 외 포트를 막아 둔다 → 80(HTTP)·443(HTTPS) 허용
# 마지막의 "나머지 거부(REJECT)" 규칙보다 앞에 넣어야 효과가 있다.
# (Oracle 콘솔의 VCN 보안 목록에도 80·443 수신 규칙이 있어야 밖에서 접속된다.)
for port in 80 443; do
  if ! sudo iptables -C INPUT -m state --state NEW -p tcp --dport "$port" -j ACCEPT 2>/dev/null; then
    reject_line=$(sudo iptables -L INPUT --line-numbers -n | awk '/REJECT/{print $1; exit}')
    sudo iptables -I INPUT "${reject_line:-1}" -m state --state NEW -p tcp --dport "$port" -j ACCEPT
    sudo netfilter-persistent save
  fi
done

[ -d "$APP_DIR/.git" ] || git clone -b master "$REPO_URL" "$APP_DIR"

if [ ! -f "$APP_DIR/.env" ]; then
  echo
  echo "!! $APP_DIR/.env 파일이 없습니다. 환경 변수를 넣어 만든 뒤 다시 실행해 주세요:"
  echo "   nano $APP_DIR/.env"
  exit 1
fi

bash "$APP_DIR/deploy/update.sh"
