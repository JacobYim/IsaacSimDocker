#!/usr/bin/env bash
# isaac-data / workspace 디렉터리를 생성하고 컨테이너 user(uid 1234)가
# 쓸 수 있도록 권한을 맞춘다. 최초 1회 실행.
set -euo pipefail

cd "$(dirname "$0")"

# .env 에서 DATA_ROOT 읽기 (없으면 기본값)
DATA_ROOT="./isaac-data"
if [ -f .env ]; then
  # shellcheck disable=SC1091
  set -a; . ./.env; set +a
fi
DATA_ROOT="${DATA_ROOT:-./isaac-data}"

DIRS=(
  "$DATA_ROOT/cache/kit"
  "$DATA_ROOT/cache/ov"
  "$DATA_ROOT/cache/pip"
  "$DATA_ROOT/cache/glcache"
  "$DATA_ROOT/cache/computecache"
  "$DATA_ROOT/logs"
  "$DATA_ROOT/data"
  "$DATA_ROOT/documents"
  "./workspace"
)

echo "Creating data directories under '$DATA_ROOT' and ./workspace ..."
for d in "${DIRS[@]}"; do
  mkdir -p "$d"
done

# 컨테이너는 uid 1234 로 실행되므로 해당 uid 가 쓸 수 있어야 한다.
# 가능하면 chown(권한 필요), 아니면 group/other 쓰기 허용으로 폴백.
if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
  echo "chown 1234:1234 (sudo) ..."
  sudo chown -R 1234:1234 "$DATA_ROOT"
else
  echo "sudo 불가 → chmod 777 로 폴백(로컬 캐시 데이터)."
  chmod -R 777 "$DATA_ROOT"
fi

echo "Done. 이제 'docker compose up -d' 로 기동하세요."
