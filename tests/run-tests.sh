#!/usr/bin/env bash
# 시험 — 임시 HOME 에 가짜 DB·폴더·파일·프로세스를 만들어 항목별 동작을 확인한다. 실제 ~/.claude-mem 은 건드리지 않는다.
#   bash tests/run-tests.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
J="$ROOT/bin/claude-mem-janitor"
T=$(mktemp -d "${TMPDIR:-/tmp}/cmj-test.XXXXXX")
PIDS=""
cleanup() { for p in $PIDS; do kill "$p" 2>/dev/null; done; rm -rf "$T"; }
trap cleanup EXIT
PASS=0; FAIL=0
ok() { if [ "$2" = "$3" ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1 — 기대 '$3', 실제 '$2'"; fi; }
has() { if printf '%s' "$2" | grep -q -- "$3"; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1 — '$3' 가 출력에 없다"; fi; }
old() { touch -t "$(date -v-"$1"d '+%Y%m%d%H%M' 2>/dev/null || date -d "$1 days ago" '+%Y%m%d%H%M')" "$2"; }

# 실제 환경이 새어 들어오지 않게 설정 환경변수를 모두 지운다.
unset CLAUDE_CONFIG_DIR CLAUDE_MEM_DATA_DIR $(env | grep -o '^CMJ_[A-Z_]*' | tr '\n' ' ')
export HOME="$T/home"
D="$HOME/.claude-mem"; OBS="$D/observer-sessions"
TR="$HOME/.claude/projects/$(printf '%s' "$OBS" | sed 's/[^A-Za-z0-9]/-/g')"
# 프로세스 시험은 이 임시 폴더 밑의 것만 대상으로 삼는다 — 진짜 claude-mem 프로세스는 절대 건드리지 않는다.
export CMJ_PROC_EXTRA_MATCH="$T"
q() { sqlite3 "$D/claude-mem.db" "$1"; }

setup() {
  rm -rf "$HOME"; mkdir -p "$D" "$OBS" "$TR"
  local now_ms=$(( $(date +%s) * 1000 ))
  sqlite3 "$D/claude-mem.db" "
    CREATE TABLE sdk_sessions (id INTEGER PRIMARY KEY AUTOINCREMENT, content_session_id TEXT NOT NULL, project TEXT NOT NULL,
      started_at TEXT NOT NULL, started_at_epoch INTEGER NOT NULL, completed_at TEXT, completed_at_epoch INTEGER,
      status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','completed','failed')));
    CREATE TABLE observations (id INTEGER PRIMARY KEY, session_id INTEGER, text TEXT);
    INSERT INTO sdk_sessions (content_session_id, project, started_at, started_at_epoch, status) VALUES
      ('old-active-1', 'p', 'x', $now_ms - 30*3600*1000, 'active'),
      ('old-active-2', 'p', 'x', $now_ms - 90*3600*1000, 'active'),
      ('new-active',   'p', 'x', $now_ms - 2*3600*1000,  'active'),
      ('old-failed',   'p', 'x', $now_ms - 90*3600*1000, 'failed');
    INSERT INTO sdk_sessions (content_session_id, project, started_at, started_at_epoch, completed_at, completed_at_epoch, status) VALUES
      ('old-done', 'p', 'x', $now_ms - 90*3600*1000, 'keep', 111, 'completed');
    INSERT INTO observations VALUES (1, 1, '관찰 하나'), (2, 2, '관찰 둘'), (3, 3, '관찰 셋');"
  mkdir -p "$OBS/empty-old" "$OBS/empty-new" "$OBS/full-old" "$OBS/.claude" "$OBS/777"
  old 3 "$OBS/.claude"; old 3 "$OBS/777"
  printf '{"processes":{"sdk:777:1":{"pid":1,"type":"sdk","sessionId": 777}}}' > "$D/supervisor.json"
  echo x > "$OBS/full-old/file"; old 3 "$OBS/full-old"; old 3 "$OBS/empty-old"
  echo '{}' > "$TR/old.jsonl"; old 10 "$TR/old.jsonl"
  echo '{}' > "$TR/new.jsonl"; old 2 "$TR/new.jsonl"
  echo 'x' > "$TR/old.txt";   old 10 "$TR/old.txt"
}

echo "1. 미리보기는 아무것도 바꾸지 않는다"
setup
out=$(bash "$J" 2>&1); rc=$?
ok "종료 코드 0" "$rc" 0
has "대상 세션 2건을 알린다" "$out" "대상 세션: 2건"
has "지울 폴더 1개를 알린다" "$out" "지울 폴더: 1개"
has "옮길 파일 1개를 알린다" "$out" "옮길 파일: 1개"
ok "세션이 그대로다" "$(q "SELECT COUNT(*) FROM sdk_sessions WHERE status='active'")" 3
ok "빈 폴더가 그대로다" "$([ -d "$OBS/empty-old" ] && echo y)" y
ok "관찰 대화가 그대로다" "$([ -f "$TR/old.jsonl" ] && echo y)" y
ok "백업을 만들지 않는다" "$(ls "$D/backups/janitor" 2>/dev/null | wc -l | tr -d ' ')" 0
ok "로그·실행 시각 파일을 만들지 않는다" "$([ -e "$D/logs/janitor.log" ] || [ -e "$D/state/janitor-last-run" ] && echo y || echo n)" n

echo "2. a) 세션 — 24시간 넘은 '진행 중'만 '완료'로"
setup
out=$(bash "$J" --apply --only a 2>&1); rc=$?
ok "종료 코드 0" "$rc" 0
ok "오래된 진행 중 2건이 완료가 됐다" "$(q "SELECT COUNT(*) FROM sdk_sessions WHERE content_session_id LIKE 'old-active-%' AND status='completed' AND completed_at LIKE '20%Z' AND completed_at_epoch > 1000000000000")" 2
ok "최근 진행 중은 그대로다" "$(q "SELECT status || '/' || IFNULL(completed_at,'없음') FROM sdk_sessions WHERE content_session_id='new-active'")" "active/없음"
ok "실패 세션은 그대로다" "$(q "SELECT status FROM sdk_sessions WHERE content_session_id='old-failed'")" failed
ok "이미 완료된 세션의 완료 시각을 덮지 않는다" "$(q "SELECT completed_at || '/' || completed_at_epoch FROM sdk_sessions WHERE content_session_id='old-done'")" "keep/111"
ok "관찰 내용은 그대로다" "$(q "SELECT COUNT(*) || '/' || group_concat(text,'|') FROM observations")" "3/관찰 하나|관찰 둘|관찰 셋"
b=$(ls "$D/backups/janitor"/claude-mem-janitor-*.db 2>/dev/null | head -1)
ok "백업 파일이 하나 생겼다" "$(ls "$D/backups/janitor"/claude-mem-janitor-*.db 2>/dev/null | wc -l | tr -d ' ')" 1
ok "백업은 바꾸기 전 상태다" "$(sqlite3 "$b" "SELECT COUNT(*) FROM sdk_sessions WHERE status='active'")" 3
ok "--only a 는 다른 항목을 건드리지 않는다" "$([ -d "$OBS/empty-old" ] && [ -f "$TR/old.jsonl" ] && echo y)" y
has "로그 파일에 남는다" "$(cat "$D/logs/janitor.log")" "'완료'로 바꾼 세션: 2건"
out=$(bash "$J" --apply --only a 2>&1)
has "두 번째 실행은 대상이 없다" "$out" "대상 세션: 0건"
ok "대상이 없으면 백업을 더 만들지 않는다" "$(ls "$D/backups/janitor"/claude-mem-janitor-*.db | wc -l | tr -d ' ')" 1

echo "3. a) 백업은 최근 N개만 남기고, 남의 백업은 두고, 표 모양이 다르면 건너뛴다"
setup; mkdir -p "$D/backups/janitor"
for i in 1 2 3 4; do echo x > "$D/backups/janitor/claude-mem-janitor-2020010$i-000000.db"; old "$((10 - i))" "$D/backups/janitor/claude-mem-janitor-2020010$i-000000.db"; done
echo x > "$D/backups/janitor/someone-else.db"; old 30 "$D/backups/janitor/someone-else.db"
CMJ_BACKUP_KEEP=2 bash "$J" --apply --only a >/dev/null 2>&1
ok "이 도구의 백업은 2개만 남는다" "$(ls "$D/backups/janitor"/claude-mem-janitor-*.db | wc -l | tr -d ' ')" 2
ok "방금 만든 백업이 남는다" "$(ls -1t "$D/backups/janitor"/claude-mem-janitor-*.db | head -1 | grep -c "$(date +%Y%m%d)")" 1
ok "다른 이름의 백업은 지우지 않는다" "$([ -f "$D/backups/janitor/someone-else.db" ] && echo y)" y
setup; q "ALTER TABLE sdk_sessions DROP COLUMN completed_at_epoch"
out=$(bash "$J" --apply --only a 2>&1); rc=$?
ok "표 모양이 다르면 실패 코드" "$rc" 1
has "이유를 알린다" "$out" "표의 모양이 다르다"
ok "세션을 바꾸지 않는다" "$(q "SELECT COUNT(*) FROM sdk_sessions WHERE status='active'")" 3
setup; rm -f "$D/claude-mem.db"
out=$(bash "$J" --apply --only a 2>&1); rc=$?
ok "DB 가 없으면 건너뛰고 성공" "$rc" 0
setup
CMJ_STALE_HOURS=48 bash "$J" --apply --only a >/dev/null 2>&1
ok "CMJ_STALE_HOURS=48 이면 30시간 된 것은 둔다" "$(q "SELECT group_concat(status) FROM sdk_sessions WHERE content_session_id LIKE 'old-active-%'")" "active,completed"

echo "4. b) 빈 폴더"
setup
bash "$J" --apply --only b >/dev/null 2>&1
ok "오래된 빈 폴더를 지운다" "$([ -d "$OBS/empty-old" ] && echo y || echo n)" n
ok "최근 빈 폴더는 둔다" "$([ -d "$OBS/empty-new" ] && echo y)" y
ok "내용이 있는 폴더는 둔다" "$([ -f "$OBS/full-old/file" ] && echo y)" y
ok "숨김 폴더는 둔다" "$([ -d "$OBS/.claude" ] && echo y)" y
ok "지금 도는 관찰 세션의 폴더는 둔다" "$([ -d "$OBS/777" ] && echo y)" y
printf '{"processes":{}}' > "$D/supervisor.json"; bash "$J" --apply --only b >/dev/null 2>&1
ok "세션이 끝나 목록에서 빠지면 그 폴더도 지운다" "$([ -d "$OBS/777" ] && echo y || echo n)" n
ok "observer-sessions 자체는 둔다" "$([ -d "$OBS" ] && echo y)" y

echo "5. c) 관찰 대화"
setup
out=$(bash "$J" --apply --only c 2>&1)
dest="$D/backups/janitor/observer-transcripts/$(date +%Y%m%d)"
ok "오래된 jsonl 을 백업 폴더로 옮긴다" "$([ ! -e "$TR/old.jsonl" ] && [ -f "$dest/old.jsonl" ] && echo y)" y
ok "최근 jsonl 은 둔다" "$([ -f "$TR/new.jsonl" ] && echo y)" y
ok "jsonl 이 아닌 파일은 둔다" "$([ -f "$TR/old.txt" ] && echo y)" y
setup
CMJ_TRANSCRIPT_DAYS=1 bash "$J" --apply --only c >/dev/null 2>&1
ok "CMJ_TRANSCRIPT_DAYS=1 이면 2일 된 것도 옮긴다" "$(ls "$TR"/*.jsonl 2>/dev/null | wc -l | tr -d ' ')" 0
setup; mkdir -p "$T/cfg/projects/$(basename "$TR")"; echo '{}' > "$T/cfg/projects/$(basename "$TR")/o.jsonl"; old 10 "$T/cfg/projects/$(basename "$TR")/o.jsonl"
CLAUDE_CONFIG_DIR="$T/cfg" bash "$J" --apply --only c >/dev/null 2>&1
ok "CLAUDE_CONFIG_DIR 를 따른다" "$([ ! -e "$T/cfg/projects/$(basename "$TR")/o.jsonl" ] && [ -f "$TR/old.jsonl" ] && echo y)" y

echo "6. d) 부모가 사라진 mcp-server 만 끝낸다"
setup
P="$T/claude-mem/scripts"; mkdir -p "$P"
printf '#!/bin/sh\nwhile :; do sleep 1; done\n' > "$P/mcp-server.cjs"; cp "$P/mcp-server.cjs" "$P/worker-service.cjs"
( sh "$P/mcp-server.cjs" & echo $! > "$T/orphan.pid" ) >/dev/null 2>&1            # 부모(괄호 셸)가 곧 사라진다 → ppid 1
( sh "$P/worker-service.cjs" "$P/mcp-server.cjs" & echo $! > "$T/worker.pid" ) >/dev/null 2>&1   # 워커 — 고아여도 끝내면 안 된다
# 실행기 → mcp-server 두 겹: 실행기의 부모만 1 이 되고 mcp-server 의 부모는 실행기다
printf '#!/bin/sh\nsh "%s" &\necho $! > "%s"\nwait\n' "$P/mcp-server.cjs" "$T/deep.pid" > "$P/launch-mcp-server.cjs"
( sh "$P/launch-mcp-server.cjs" & echo $! > "$T/launcher.pid" ) >/dev/null 2>&1
# 살아 있는 세션 밑의 두 겹: 끝내면 안 된다
printf '#!/bin/sh\nsh "%s" &\necho $! > "%s"\nwait\n' "$P/mcp-server.cjs" "$T/livedeep.pid" > "$P/live-mcp-server.cjs"
sh "$P/live-mcp-server.cjs" & LIVEL=$!
sh "$P/mcp-server.cjs" & CHILD=$!                                                  # 살아 있는 세션(이 시험)의 자식
ORPHAN=$(cat "$T/orphan.pid"); WORKER=$(cat "$T/worker.pid"); sleep 1; LAUNCHER=$(cat "$T/launcher.pid"); DEEP=$(cat "$T/deep.pid"); LIVED=$(cat "$T/livedeep.pid")
PIDS="$ORPHAN $WORKER $CHILD $LAUNCHER $DEEP $LIVEL $LIVED"
i=0; while [ "$(ps -o ppid= -p "$ORPHAN" | tr -d ' ')" != 1 ] && [ $i -lt 30 ]; do sleep 0.2; i=$((i + 1)); done
ok "준비: 고아의 부모가 1 이다" "$(ps -o ppid= -p "$ORPHAN" | tr -d ' ')" 1
out=$(bash "$J" --only d 2>&1)
has "미리보기가 고아 3개(홑 1 + 실행기와 그 자식)를 알린다" "$out" "끝낼 프로세스: 3개"
ok "미리보기는 끝내지 않는다" "$(kill -0 "$ORPHAN" 2>/dev/null && echo 살아있음)" 살아있음
bash "$J" --apply --only d >/dev/null 2>&1
i=0; while kill -0 "$ORPHAN" 2>/dev/null && [ $i -lt 30 ]; do sleep 0.2; i=$((i + 1)); done
ok "고아 mcp-server 는 끝난다" "$(kill -0 "$ORPHAN" 2>/dev/null && echo 살아있음 || echo 끝남)" 끝남
i=0; while kill -0 "$DEEP" 2>/dev/null && [ $i -lt 30 ]; do sleep 0.2; i=$((i + 1)); done
ok "고아 실행기와 그 밑의 mcp-server 도 끝난다" "$(kill -0 "$LAUNCHER" 2>/dev/null || kill -0 "$DEEP" 2>/dev/null && echo 살아있음 || echo 끝남)" 끝남
ok "살아 있는 세션 밑의 실행기와 mcp-server 는 둔다" "$(kill -0 "$LIVEL" 2>/dev/null && kill -0 "$LIVED" 2>/dev/null && echo 살아있음)" 살아있음
ok "살아 있는 세션의 자식은 둔다" "$(kill -0 "$CHILD" 2>/dev/null && echo 살아있음)" 살아있음
ok "워커는 고아여도 둔다" "$(kill -0 "$WORKER" 2>/dev/null && echo 살아있음)" 살아있음

echo "7. --if-due 는 하루 한 번만, 훅은 뒤에서 돌린다"
setup
bash "$J" --apply --if-due --quiet --only a; ok "첫 실행은 돈다" "$(q "SELECT COUNT(*) FROM sdk_sessions WHERE status='active'")" 1
ok "실행 시각 파일이 생긴다" "$([ -s "$D/state/janitor-last-run" ] && echo y)" y
q "UPDATE sdk_sessions SET status='active' WHERE content_session_id='old-active-1'"
bash "$J" --apply --if-due --quiet --only a; ok "바로 다시 부르면 돌지 않는다" "$(q "SELECT COUNT(*) FROM sdk_sessions WHERE status='active'")" 2
echo $(( $(date +%s) - 25 * 3600 )) > "$D/state/janitor-last-run"
bash "$J" --apply --if-due --quiet --only a; ok "25시간이 지나면 다시 돈다" "$(q "SELECT COUNT(*) FROM sdk_sessions WHERE status='active'")" 1
setup
out=$(CMJ_PROC_MATCH='없는-프로세스-이름' bash "$ROOT/hooks/session-start.sh" 2>&1); rc=$?
ok "훅은 아무것도 찍지 않고 0 으로 끝난다" "$rc/$out" "0/"
i=0; while [ ! -s "$D/state/janitor-last-run" ] && [ $i -lt 50 ]; do sleep 0.2; i=$((i + 1)); done
ok "훅이 뒤에서 정리를 돌렸다" "$(q "SELECT COUNT(*) FROM sdk_sessions WHERE status='active'")" 1
setup
CMJ_DISABLE=1 bash "$ROOT/hooks/session-start.sh"; sleep 1
ok "CMJ_DISABLE=1 이면 훅이 돌지 않는다" "$(q "SELECT COUNT(*) FROM sdk_sessions WHERE status='active'")" 3
# claude-mem 을 안 쓰는 사람: DB 가 없으면 훅이 아무 폴더도 만들지 않아야 한다
rm -rf "$HOME"; mkdir -p "$HOME"
out=$(bash "$ROOT/hooks/session-start.sh" 2>&1); rc=$?; sleep 1
ok "DB 가 없으면 훅은 조용히 0 으로 끝난다" "$rc/$out" "0/"
ok "DB 가 없으면 ~/.claude-mem 을 만들지 않는다" "$([ -e "$D" ] && echo 생김 || echo 없음)" 없음

echo "8. 설치·제거 스크립트(launchctl 은 부르지 않고 파일만)"
if [ "$(uname)" = Darwin ]; then
  out=$(CMJ_SKIP_LAUNCHCTL=1 CMJ_TRANSCRIPT_DAYS=14 bash "$ROOT/install.sh" 2>&1); rc=$?
  PL="$HOME/Library/LaunchAgents/com.local.claude-mem-janitor.plist"
  ok "install 종료 코드 0" "$rc" 0
  ok "스크립트를 복사한다" "$([ -x "$HOME/.local/share/claude-mem-janitor/claude-mem-janitor" ] && echo y)" y
  ok "등록 파일이 올바른 plist 다" "$(plutil -lint "$PL" >/dev/null 2>&1 && echo y)" y
  has "--apply 로 등록한다" "$(cat "$PL")" "<string>--apply</string>"
  has "설치할 때의 설정을 싣는다" "$(cat "$PL")" "<key>CMJ_TRANSCRIPT_DAYS</key><string>14</string>"
  CMJ_SKIP_LAUNCHCTL=1 bash "$ROOT/uninstall.sh" >/dev/null 2>&1
  ok "uninstall 이 등록 파일과 스크립트를 지운다" "$([ -e "$PL" ] || [ -e "$HOME/.local/share/claude-mem-janitor" ] && echo 남음 || echo 지움)" 지움
else
  echo "  (맥이 아니라 건너뜀)"
fi

echo "9. 잘못된 인자·설정"
bash "$J" --only x >/dev/null 2>&1; ok "모르는 항목은 코드 2" "$?" 2
CMJ_STALE_HOURS=abc bash "$J" >/dev/null 2>&1; ok "숫자가 아닌 설정은 코드 2" "$?" 2
bash "$J" --nope >/dev/null 2>&1; ok "모르는 인자는 코드 2" "$?" 2

echo; echo "통과 $PASS / 실패 $FAIL"
[ "$FAIL" = 0 ]
