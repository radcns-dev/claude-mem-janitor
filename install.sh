#!/usr/bin/env bash
# 맥(launchd)에 claude-mem-janitor 를 하루 한 번 돌도록 등록한다. 지우려면 uninstall.sh.
#   ./install.sh            매일 04:30 (CMJ_HOUR·CMJ_MINUTE 로 바꿀 수 있다)
# 스크립트는 ~/.local/share/claude-mem-janitor 로 복사해 쓴다 — 이 저장소 폴더를 옮기거나 지워도 계속 돈다.
set -eu
[ "$(uname)" = Darwin ] || { echo "이 설치 스크립트는 맥(launchd) 전용입니다. 다른 곳에서는 cron 에 'bin/claude-mem-janitor --apply --quiet' 를 직접 넣으세요." >&2; exit 1; }
command -v sqlite3 >/dev/null 2>&1 || { echo "sqlite3 명령이 필요합니다." >&2; exit 1; }
SRC=$(cd "$(dirname "$0")" && pwd)
LABEL=${CMJ_LABEL:-com.local.claude-mem-janitor}
DEST=${CMJ_INSTALL_DIR:-$HOME/.local/share/claude-mem-janitor}
AGENTS=${CMJ_AGENTS_DIR:-$HOME/Library/LaunchAgents}
PLIST="$AGENTS/$LABEL.plist"
HOUR=${CMJ_HOUR:-4}; MINUTE=${CMJ_MINUTE:-30}
DATA_DIR=${CMJ_DATA_DIR:-${CLAUDE_MEM_DATA_DIR:-$HOME/.claude-mem}}

mkdir -p "$DEST" "$AGENTS" "$DATA_DIR/logs"
cp "$SRC/bin/claude-mem-janitor" "$DEST/claude-mem-janitor"
chmod +x "$DEST/claude-mem-janitor"

# 설치할 때의 설정 환경변수를 그대로 실어 둔다(없으면 기본값으로 돈다).
ENVXML=""
for v in CLAUDE_CONFIG_DIR CLAUDE_MEM_DATA_DIR CMJ_DATA_DIR CMJ_STALE_HOURS CMJ_BACKUP_KEEP CMJ_EMPTY_DIR_DAYS CMJ_TRANSCRIPT_DAYS CMJ_BACKUP_DIR CMJ_LOG; do
  eval "val=\${$v:-}"
  [ -n "$val" ] && ENVXML="$ENVXML    <key>$v</key><string>$val</string>
"
done
cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>$DEST/claude-mem-janitor</string>
    <string>--apply</string>
    <string>--quiet</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:/opt/homebrew/bin</string>
$ENVXML  </dict>
  <key>StartCalendarInterval</key>
  <dict><key>Hour</key><integer>$HOUR</integer><key>Minute</key><integer>$MINUTE</integer></dict>
  <key>StandardOutPath</key><string>$DATA_DIR/logs/janitor-launchd.log</string>
  <key>StandardErrorPath</key><string>$DATA_DIR/logs/janitor-launchd.log</string>
</dict>
</plist>
PLIST

if [ "${CMJ_SKIP_LAUNCHCTL:-0}" != 1 ]; then
  launchctl bootout "gui/$(id -u)/$LABEL" >/dev/null 2>&1 || true
  launchctl bootstrap "gui/$(id -u)" "$PLIST"
fi
printf '설치했습니다 — 매일 %02d:%02d 에 정리합니다.\n  스크립트: %s\n  등록 파일: %s\n  로그: %s\n지금 미리 보려면: %s\n' \
  "$HOUR" "$MINUTE" "$DEST/claude-mem-janitor" "$PLIST" "$DATA_DIR/logs/janitor.log" "$DEST/claude-mem-janitor"
