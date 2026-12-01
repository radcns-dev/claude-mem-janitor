#!/usr/bin/env bash
# SessionStart 훅 — 정리를 하루 한 번만, 뒤에서 돌린다. 세션 시작을 기다리게 하지 않고 화면에 아무것도 찍지 않는다.
# 하루 한 번 제한은 본체의 --if-due(마지막 실행 시각 파일)가 맡는다.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
[ "${CMJ_DISABLE:-0}" = 1 ] && exit 0
( nohup bash "$ROOT/bin/claude-mem-janitor" --apply --if-due --quiet >/dev/null 2>&1 & ) >/dev/null 2>&1
exit 0
