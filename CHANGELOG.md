# Changelog

## 0.2.1 (2026-12-02)

라이선스를 사내 전용에서 MIT 로 바꿨다.

## 0.2.0 (2026-12-02)

플러그인 이름을 `mem-janitor` 에서 `radcns-mem-janitor` 으로 바꿨다. RADCNS 플러그인은 `radcns-<이름>` 으로 맞추기로 했다. 명령은 `/radcns-mem-janitor:mem-cleanup` 이 됐다.

세션 시작 훅이 claude-mem DB 를 찾지 못하면 바로 끝난다. 전에는 claude-mem 을 안 쓰는 사람에게도 본체를 돌려 `~/.claude-mem` 밑에 logs·state 폴더를 만들었다. 시험 2건을 더했다.

## 0.1.1

플러그인 이름을 `mem-janitor` 로 바꾸고 라이선스·아이콘을 넣었다.

## 0.1.0

처음 만든 버전.
