#!/usr/bin/env bash
# SessionStart 훅 — 정리를 하루 한 번만, 뒤에서 돌린다. 세션 시작을 기다리게 하지 않고 화면에 아무것도 찍지 않는다.
# 하루 한 번 제한은 본체의 --if-due(마지막 실행 시각 파일)가 맡는다.
# claude-mem 을 안 쓰는 사람에게는 아무것도 하지 않는다. DB 가 없는데 본체를 돌리면 ~/.claude-mem 의 logs·state 폴더를 새로 만들어 버린다.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
[ "${CMJ_DISABLE:-0}" = 1 ] && exit 0
DATA_DIR=${CMJ_DATA_DIR:-${CLAUDE_MEM_DATA_DIR:-$HOME/.claude-mem}}
[ -f "${CMJ_DB:-$DATA_DIR/claude-mem.db}" ] || exit 0
( nohup bash "$ROOT/bin/claude-mem-janitor" --apply --if-due --quiet >/dev/null 2>&1 & ) >/dev/null 2>&1
exit 0
