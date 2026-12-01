#!/usr/bin/env bash
# install.sh 가 등록한 것을 지운다. 백업과 로그(~/.claude-mem/backups/janitor, logs/janitor*.log)는 남긴다.
set -eu
LABEL=${CMJ_LABEL:-com.local.claude-mem-janitor}
DEST=${CMJ_INSTALL_DIR:-$HOME/.local/share/claude-mem-janitor}
AGENTS=${CMJ_AGENTS_DIR:-$HOME/Library/LaunchAgents}
PLIST="$AGENTS/$LABEL.plist"
if [ "${CMJ_SKIP_LAUNCHCTL:-0}" != 1 ]; then
  launchctl bootout "gui/$(id -u)/$LABEL" >/dev/null 2>&1 || true
fi
[ -f "$PLIST" ] && rm -f "$PLIST"
[ -f "$DEST/claude-mem-janitor" ] && rm -f "$DEST/claude-mem-janitor"
rmdir "$DEST" 2>/dev/null || true
echo "지웠습니다 — 등록 파일과 스크립트. 백업·로그는 그대로 두었습니다."
