#!/bin/zsh
# 캐릭터 코드: 개인에게 줄 캐릭터를 올리고 코드를 만드는 페이지를 연다.
# 더블클릭하면 실서비스, 터미널에서 `Scripts/character-codes.command --local` 이면
# 이 Mac 안의 임시 데이터베이스로 연다. 설명은 Docs/Codes.md.
set -e
site="${0:A:h:h}/Site"
path=("$path[@]" /opt/homebrew/bin /usr/local/bin)
if ! command -v node >/dev/null; then echo "Node.js가 필요합니다: https://nodejs.org"; exit 1; fi
[[ -d "$site/node_modules" ]] || npm ci --prefix "$site" --no-audit --no-fund
settings="${LILLOOP_STORE_ENV:-$HOME/.config/lilloop/store.env}"
if [[ " $* " == *" --local "* ]]; then exec node "$site/api/_dev/desk.js" "$@"; fi
if [[ ! -f "$settings" ]]; then echo "설정 파일이 없습니다: $settings"; exit 1; fi
exec node --env-file="$settings" "$site/api/_dev/desk.js" "$@"
