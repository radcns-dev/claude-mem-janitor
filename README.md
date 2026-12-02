# claude-mem-janitor (플러그인 `radcns-mem-janitor`)

[claude-mem](https://github.com/thedotmack/claude-mem)(Claude Code 기억 플러그인)을 오래 쓰면 쌓이는 찌꺼기를 하루 한 번 치우는 도구입니다. 기억(관찰 내용)은 건드리지 않습니다.

claude-mem 13.28.0 에서 만들고 확인했습니다. 맥 기준이며, 필요한 것은 `bash` 와 `sqlite3` 뿐입니다(둘 다 맥에 기본으로 있습니다).

## 무엇을 치우나

| | 대상 | 하는 일 | 되돌리기 |
|---|---|---|---|
| a | 24시간 넘게 '진행 중'으로 남은 세션 (`~/.claude-mem/claude-mem.db` 의 `sdk_sessions`) | DB 를 먼저 백업하고 상태를 '완료'로 바꿉니다. 완료 시각을 채웁니다. | 백업 파일로 복원 |
| b | `~/.claude-mem/observer-sessions` 의 빈 폴더 | 1일 넘은 것만 지웁니다. 숨김 폴더와 지금 도는 관찰 세션의 폴더는 둡니다. | 빈 폴더라 필요 없음 |
| c | Claude Code 프로젝트 목록에 쌓이는 관찰 대화 (`~/.claude/projects/-Users-<이름>--claude-mem-observer-sessions/*.jsonl`) | 7일 넘은 것을 백업 폴더로 **옮깁니다**(지우지 않습니다). 앱의 에이전트·대화 목록에서 사라집니다. | 백업 폴더에서 도로 옮기기 |
| d | Claude 세션이 죽은 뒤 남은 claude-mem `mcp-server.cjs` 프로세스와 그 실행기 | 종료 신호(TERM)를 보냅니다. | 새 세션이 다시 띄움 |

건드리지 않는 것: 관찰·요약 등 기억 내용, claude-mem 워커(`worker-service`), 살아 있는 Claude 세션 밑에서 도는 mcp-server, 다른 도구가 만든 백업 파일.

## 먼저 미리보기

아무 인자 없이 돌리면 **미리보기**입니다. 무엇을 바꿀지 보여 주기만 하고 아무것도 바꾸지 않습니다.

```bash
bin/claude-mem-janitor            # 미리보기
bin/claude-mem-janitor --apply    # 실제로 정리
bin/claude-mem-janitor --apply --only a,c    # 일부 항목만 (a b c d)
```

## 설치 — 둘 중 하나만 고르세요

### 1) Claude Code 플러그인

RADCNS 플러그인 목록(`radcns-dev`)으로 설치합니다. GitHub 조직 `radcns-dev` 에 접근할 수 있어야 합니다. Claude Code 안에서:

```
/plugin marketplace add radcns-dev/marketplace
/plugin install radcns-mem-janitor@radcns-dev
```

이 저장소를 직접 받아 고치면서 시험할 때는 받은 폴더를 그대로 등록합니다:

```
git clone https://github.com/radcns-dev/claude-mem-janitor.git      # 터미널에서
/plugin marketplace add /받은/경로/claude-mem-janitor
/plugin install radcns-mem-janitor@radcns-mem-janitor
```

저장소와 안의 스크립트 이름은 `claude-mem-janitor`, 플러그인 이름은 `radcns-mem-janitor` 입니다. RADCNS 플러그인은 `radcns-` 로 시작하게 맞췄고, `claude-` 로 시작하는 이름은 플러그인 예약어라 쓸 수도 없습니다.

- claude-mem 을 쓰는 사람에게만 돕니다. claude-mem DB(`~/.claude-mem/claude-mem.db`)가 없으면 훅은 아무것도 하지 않고 폴더도 만들지 않습니다.
- Claude Code 를 새로 시작할 때 정리가 뒤에서 돕니다. 마지막 실행 뒤 24시간이 지났을 때만 돌기 때문에 하루 한 번입니다. 세션 시작을 늦추지 않고 화면에 아무것도 찍지 않습니다.
- `/radcns-mem-janitor:mem-cleanup` — 미리보기를 보여 주고, 확인하면 실행합니다. `/radcns-mem-janitor:mem-cleanup apply` 는 묻지 않고 실행합니다.
- 자동 실행만 끄려면 `~/.claude/settings.json` 의 `env` 에 `"CMJ_DISABLE": "1"` 을 넣습니다.

이름이 바뀌었습니다(0.2.0). 전에는 `mem-janitor` 였고 명령은 `/mem-janitor:mem-cleanup` 이었습니다. 옛 것(`mem-janitor@radcns-dev` 또는 `mem-janitor@mem-janitor`)은 지우고 새 이름으로 설치합니다.

### 2) 설치 스크립트 (맥 launchd)

Claude Code 를 켜지 않아도 매일 04:30 에 돕니다.

```bash
./install.sh                          # 등록
CMJ_HOUR=9 CMJ_MINUTE=0 ./install.sh  # 시각을 바꿔 등록
./uninstall.sh                        # 해제 (백업·로그는 남깁니다)
```

스크립트는 `~/.local/share/claude-mem-janitor/` 로 복사되므로 이 폴더를 지워도 계속 돕니다. 컴퓨터가 그 시각에 잠들어 있었다면 깨어난 뒤에 돕니다.

## 설정 (환경변수)

| 변수 | 기본값 | 뜻 |
|---|---|---|
| `CMJ_STALE_HOURS` | 24 | a) 이 시간 넘게 '진행 중'이면 완료로 바꿈 |
| `CMJ_BACKUP_KEEP` | 3 | a) 이 도구가 만든 DB 백업을 몇 개 남길지 |
| `CMJ_EMPTY_DIR_DAYS` | 1 | b) 이 날수보다 오래된 빈 폴더만 지움 |
| `CMJ_TRANSCRIPT_DAYS` | 7 | c) 이 날수보다 오래된 관찰 대화만 옮김 |
| `CMJ_INTERVAL_HOURS` | 24 | 플러그인 자동 실행 간격 |
| `CMJ_DISABLE` | 0 | 1 이면 플러그인 자동 실행을 끔 (claude-mem DB 가 없으면 이 값과 상관없이 돌지 않음) |
| `CMJ_DATA_DIR` | `~/.claude-mem` | claude-mem 자료 폴더 (`CLAUDE_MEM_DATA_DIR` 도 따릅니다) |
| `CLAUDE_CONFIG_DIR` | `~/.claude` | Claude Code 설정 폴더를 옮겨 쓰는 경우 |
| `CMJ_BACKUP_DIR` | `~/.claude-mem/backups/janitor` | 백업이 놓이는 곳 |
| `CMJ_LOG` | `~/.claude-mem/logs/janitor.log` | 로그 파일 |

launchd 로 설치할 때는 `install.sh` 를 부르는 순간의 값이 등록 파일에 실립니다. 플러그인으로 쓸 때는 `~/.claude/settings.json` 의 `env` 나 셸 설정(`~/.zshrc` 등)에 넣어 두세요.

## 파일이 놓이는 곳

- DB 백업: `~/.claude-mem/backups/janitor/claude-mem-janitor-날짜-시각.db` — 바꿀 세션이 있을 때만 만들고 최근 3개만 남깁니다. **DB 크기만큼 디스크를 씁니다**(수백 MB 일 수 있습니다).
- 옮긴 관찰 대화: `~/.claude-mem/backups/janitor/observer-transcripts/날짜/` — 자동으로 지우지 않습니다. 필요 없으면 직접 지우세요.
- 로그: `~/.claude-mem/logs/janitor.log` (실행할 때만 씁니다)
- 마지막 실행 시각: `~/.claude-mem/state/janitor-last-run`

## 되돌리기

세션 상태를 되돌려야 하면 claude-mem 워커를 멈춘 뒤 백업 파일을 `~/.claude-mem/claude-mem.db` 자리에 복사합니다(옆의 `-wal`·`-shm` 파일은 지웁니다). 백업 이후에 쌓인 기억은 사라지니, 꼭 필요할 때만 하세요.

## 알아 둘 것

- claude-mem 의 DB 표 모양이 바뀌어 필요한 열이 없으면 a 항목은 아무것도 바꾸지 않고 건너뜁니다(종료 코드 1, 로그에 이유).
- DB 백업에 실패하면 세션을 바꾸지 않습니다.
- 워커가 DB 를 쓰는 중이어도 돌 수 있습니다(최대 15초 기다립니다). 그래도 잠겨 있으면 그 회차는 건너뛰고 다음 날 다시 합니다.
- d 항목은 명령줄에 `claude-mem` 과 `mcp-server.cjs` 가 함께 있는 프로세스만 봅니다. 다른 MCP 서버는 대상이 아닙니다.
- 리눅스에서도 본체는 돌지만 확인하지 않았습니다. `install.sh` 는 맥 전용입니다.

## 시험

```bash
bash tests/run-tests.sh
```

임시 폴더를 HOME 으로 삼아 가짜 DB·폴더·파일·프로세스를 만들어 항목별로 확인합니다. 실제 `~/.claude-mem` 은 건드리지 않습니다.

## 라이선스

사내 전용입니다. `LICENSE` 참고.
