---
description: claude-mem 찌꺼기 정리 — 먼저 미리보기를 보여 주고, 사용자가 확인하면 실행한다
allowed-tools: Bash
argument-hint: "[apply]"
---

claude-mem 정리 도구를 돌린다. 스크립트는 `${CLAUDE_PLUGIN_ROOT}/bin/claude-mem-janitor` 에 있다.

1. 먼저 미리보기를 돌려 결과를 그대로 보여 준다(아무것도 바꾸지 않는다):

   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/bin/claude-mem-janitor"
   ```

2. 미리보기 결과를 항목별(a 세션 / b 빈 폴더 / c 관찰 대화 / d 고아 프로세스)로 짧게 요약한다. 바꿀 것이 하나도 없으면 그렇게 말하고 끝낸다.

3. 인자가 `apply` 이면(`$ARGUMENTS` = `apply`) 묻지 않고 실행한다. 아니면 **사용자에게 실행할지 묻고**, 하라고 할 때만 실행한다:

   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/bin/claude-mem-janitor" --apply
   ```

4. 실행 결과(바꾼 세션 수, 백업 파일 위치, 지운 폴더 수, 옮긴 파일 수와 옮긴 곳, 끝낸 프로세스 수, 오류 수)를 알려 준다.

주의: 이 명령은 관찰 내용(기억)을 지우지 않는다. 세션의 '진행 중' 표시만 고치고, 관찰 대화 파일은 지우지 않고 백업 폴더로 옮긴다.
