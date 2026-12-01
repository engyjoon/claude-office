# Claude Office 설계서 (v0.2)

> Claude Code 에이전트들이 일하는 모습을 보여주는 macOS 네이티브 가상 사무실 앱
>
> - 앱 이름: **Claude Office** (번들 ID `com.engyjoon.claudeoffice`)
> - 문서 상태: v0.3. **M1(코어) 구현 완료** — 구현하면서 바뀐 점은 §6.4에 정리했습니다. v0.2에서 바뀐 점: 앱 이름, 효과음(§11), 미니 사무실 크기 조절(§10.1), Claude Code 2.1.318 훅 확인 결과(§4)
> - 스타일 미리보기: [`docs/preview/index.html`](preview/index.html)
> - 훅 수집 안내: [`docs/M0-capture.md`](M0-capture.md)

---

## 1. 개요

### 1.1 목표

- 개발 노트북에서 코딩하는 동안 **Claude Code 세션과 서브에이전트의 상태를 한눈에** 볼 수 있게 합니다.
- 상태를 숫자나 로그가 아니라 **아기자기한 캐릭터가 일하는 사무실**로 보여줍니다. 캐릭터는 말풍선으로 대화하고, 표정과 제스처로 감정을 표현합니다.
- 실제로 쓸모 있는 신호를 놓치지 않게 합니다. 특히 **권한 승인 대기**는 즉시 눈에 띄어야 합니다.
- 하루 종일 띄워둬도 부담이 없어야 합니다 (저전력, 포커스를 빼앗지 않음).

### 1.2 비목표 (MVP 범위 밖)

- 앱에서 에이전트에게 지시하거나 권한을 승인·거부하는 기능 (v2 검토)
- 여러 사람이 함께 쓰는 팀 공유 사무실 (v2 이후)
- Windows, Linux 지원
- App Store 배포 (샌드박스 제약, §12 참고)

### 1.3 확정된 결정 사항

| # | 항목 | 결정 |
|---|---|---|
| ① | 캐릭터 단위 | 사용자가 직접 연 세션 = **메인**(★ 배지), 그 메인이 띄운 세션과 모든 서브에이전트(기본 에이전트, `.claude/agents/*.md`로 직접 만든 에이전트) = **서브**. 사무실에 메인이 1명이면 "메인", 여럿이면 "메인1·2…"(출근 순서, 번호 고정·빈 번호 재사용). 서브는 메인마다 따로 1명이면 "서브", 여럿이면 "서브1·2…"(서브 번호 = 책상 번호, 언제나 왼쪽부터 1..n, M6(14)). 에이전트 종류는 신원 카드에만 보여 줍니다. 직접 만든 에이전트는 내부적으로 같은 얼굴을 유지합니다 (2026-11-08 결정, ~~팀장·팀원~~, ~~파트장·파트원~~) |
| ② | 사무실 구성 | **메인 하나 = 행 하나**. 가장 왼쪽 책상이 메인, 오른쪽으로 그 메인의 서브 책상이 사람 수만큼(빈 책상 없음). 행은 위에서 아래로 최대 3개(창이 3행 높이보다 낮아지지 않음). 오른쪽 패널 위 **디렉토리** 드롭다운(Claude 데스크톱 앱에 열린 디렉토리)으로 볼 디렉토리를 하나 고름("모두" 가능), 그 아래 **세션** 목록. 사무실은 줄이지 않고(배율 1) 들어가는 만큼만 그림 (§5.1, §8.1, M5(1)) |
| ③ | 상호작용 | 보기 + 알림 + 클릭하면 상세 정보 / 터미널로 이동 |
| ④ | 공개 범위 | 본인용으로 시작하되 오픈소스 공개를 염두에 둡니다. **그래픽과 효과음은 모두 직접 제작**한 에셋만 사용합니다 |
| ⑤ | 앱 이름 | **Claude Office** |
| ⑥ | 캐릭터 말투 | 모든 캐릭터가 밝고 정중한 **해요체**로 통일 |
| ⑦ | 효과음 | 작고 아기자기한 합성음. **종류별로 켜고 끌 수 있음** (§11) |
| ⑧ | 미니 사무실 | **메인 1명 + 서브 2명(일하는 서브 먼저)**을 배율 1로 보여 주는 띠(휴게 공간 없음, 위에 머리줄). 화면 **오른쪽 아래** 390×200 고정. 보여 줄 메인은 사무실 창에서 고른 디렉토리 안에서 **내 답변 필요 → 완료 → 가장 마지막에 요청** 순 (§10.1, M6(16), M5(4) v2 2026-11-08, ~~크기 자유 조절~~) |
| 기술 | 기본값 | macOS 14+, SwiftUI + AppKit + SpriteKit, `127.0.0.1` HTTP 수신, 훅 우선(JSONL은 2단계), SwiftPM 코어 + XcodeGen, 소스 빌드 배포 |

---

## 2. 사용 시나리오

1. **아침 출근:** 터미널에서 `claude`를 실행하면 사무실 문이 열리고 메인 캐릭터가 들어와 새 행의 가장 왼쪽 책상에 앉습니다.
2. **업무 지시:** 프롬프트를 입력하면 종이비행기가 날아와 메인에게 도착하고, 메인 머리 위에 💡가 뜹니다.
3. **위임:** 메인이 서브에이전트(`code-reviewer`)를 호출하면 고정 직원 "코드리뷰어"가 문으로 들어옵니다. 메인 자리로 걸어와 대화한 뒤(메인: "RouterConfig 리뷰 부탁해요!" / 서브: "맡겨주세요!") 오른쪽 끝에 새로 생긴 자기 책상에 앉습니다.
4. **작업 중:** 파일을 읽으면 자료를 넘기고, 편집하면 타이핑하고, 오래 걸리는 명령을 실행하면 자기 책상에서 모니터를 보며 기다립니다 (⏳, M4.5b).
5. **승인 대기:** 권한 요청이 생기면 캐릭터가 일어나 손을 들고 ❗ 말풍선("`npm test` 실행해도 될까요?")을 띄웁니다. 메뉴바 아이콘에 배지가 붙고 macOS 알림이 옵니다. 알림을 클릭하면 해당 터미널이 앞으로 나옵니다.
6. **완료 보고:** 서브에이전트가 끝나면 메인에게 걸어와 하이파이브를 하고("다 했어요!") 퇴근합니다. 메인이 응답을 마치면 기지개를 켭니다.
7. **휴식:** 오래 대기 상태가 이어지면 휴게실에서 커피를 마시고, 더 길어지면 책상에서 꾸벅꾸벅 좁니다(💤).
8. **퇴근:** 세션이 끝나면 손을 흔들고 문으로 나갑니다.

---

## 3. 시스템 아키텍처

```
┌──────────────── Claude Code (여러 세션) ────────────────┐
│  hooks: SessionStart / UserPromptSubmit / PreToolUse /    │
│         PostToolUse / Notification / Stop / Subagent* …   │
└───────────────┬───────────────────────────────────────────┘
                │ stdin JSON → claude-office.sh → curl (동기, 최대 1초)
                ▼
┌──────────────────────── Claude Office.app ─────────────────────────┐
│ [HookServer]  127.0.0.1:47821  POST /v1/hook  (토큰 검증)          │
│      │                                                            │
│      ▼                                                            │
│ [OfficeCore]  ← 순수 Swift, Linux에서도 빌드·테스트 가능            │
│   HookParser → OfficeEvent → OfficeReducer → OfficeState          │
│                                  │                                │
│                           Choreographer (연출 결정, 시간 주입)      │
│                                  │  [Directive]                   │
│      ┌───────────────────────────┼───────────────────────┐        │
│      ▼                           ▼                       ▼        │
│ [OfficeScene: SpriteKit]   [SwiftUI: 메뉴바·인스펙터]  [Notifier]    │
│  캐릭터 리그, 말풍선, 길찾기   상태 목록, 설정, 훅 설치   UNUserNotif.  │
└───────────────────────────────────────────────────────────────────┘
```

**설계 원칙**

- **판단은 코어, 연출은 씬.** "무엇을 보여줄지"는 모두 `OfficeCore`의 순수 함수가 결정하고, 결과를 `Directive` 목록으로 내보냅니다. SpriteKit 씬은 받은 지시를 그대로 그리기만 합니다. 이렇게 나누면 핵심 로직을 리눅스 클라우드 세션에서도 테스트할 수 있습니다.
- **Claude Code를 절대 방해하지 않습니다.** 훅 스크립트는 항상 즉시 `exit 0`하고, 아무것도 출력하지 않으며, 앱이 꺼져 있어도 조용히 넘어갑니다.
- **모르는 이벤트는 무시합니다.** Claude Code 버전에 따라 훅 필드가 달라질 수 있으므로, 파서는 관대하게 만들고 알 수 없는 필드와 이벤트는 버립니다.

---

## 4. 이벤트 수집

### 4.1 구독할 훅 이벤트

| 훅 이벤트 | 주요 필드 (공통: `session_id`, `cwd`, `transcript_path`, `hook_event_name`) | 용도 |
|---|---|---|
| `SessionStart` | `source` (startup / resume / clear / compact) | 팀장 출근, 팀 구역 배정 |
| `SessionEnd` | `reason` | 팀장 퇴근 |
| `UserPromptSubmit` | `prompt` | 새 업무 도착 연출 (프롬프트 내용은 기본적으로 표시하지 않음) |
| `PreToolUse` | `tool_name`, `tool_input`, `tool_use_id` | 활동 시작. `Agent` 툴(구버전 이름 `Task`)이면 서브에이전트 위임 |
| `PostToolUse` | `tool_name`, `tool_response`, `tool_use_id` | 활동 종료 (성공) |
| `PostToolUseFailure` (지원 버전만) | `tool_name`, 오류 정보 | 툴 오류 연출. 없으면 `tool_response`로 판단 |
| `Notification` | `message`, (버전에 따라) `notification_type` | 권한 승인 대기, 입력 대기 |
| `PermissionRequest` (지원 버전만) | `tool_name`, `tool_input` | 권한 대기를 더 정확하게 감지 (관찰만 하고 결정은 돌려주지 않음) |
| `Stop` | `stop_hook_active`, `last_assistant_message` | 팀장 응답 완료. 마지막 문단이 질문·결정 요청이면 "답변 필요" (M6(4), 본문은 판정에만 쓰고 저장하지 않음) |
| `SubagentStart` (지원 버전만) | `agent_id`, `agent_type` | 팀원 출근 (정확한 식별) |
| `SubagentStop` | `agent_id`, `agent_type`, `agent_transcript_path`, `last_assistant_message` | 팀원 작업 완료 → 보고 후 퇴근 |
| `PreCompact` | `trigger` | "서류 정리 중" 연출 |
| `SessionStart` (source `compact`) · `PostCompact` | `source` · `trigger` | "정리 중"을 풀고 압축 전 상태로 (M6(2)). `PostCompact`는 받기만 하고 설치 목록에는 아직 없음 |

> **Claude Code 2.1.318에서 확인한 사실** (실행 파일의 훅 스키마 기준)
> - `SubagentStart`, `PermissionRequest`, `PostToolUseFailure`, `PermissionDenied`, `StopFailure` 등 이벤트가 있습니다.
> - 서브에이전트 안에서 발생한 훅에는 **`agent_id`와 `agent_type`이 붙습니다.** 메인 스레드에서는 `agent_id`가 없습니다.
> - `Notification.notification_type`에는 `permission_prompt`, `idle_prompt` 등이 들어옵니다.
>
> **M0 실제 수집 결과** (2026-11, Claude Code 2.1.318, macOS, 98건, iTerm.app·vscode)
> - 위 필드 구성이 실제와 일치했습니다. 서브에이전트 안의 툴 이벤트에는 `agent_id`·`agent_type`이 붙어 옵니다.
> - 처음 보는 공통 필드: `scratchpad_dir`, `effort.level`, Stop/SubagentStop의 `session_crons` (사용하지 않음, 무시).
> - 처음 보는 툴 `SubagentHandback`(입력: `message`): 서브에이전트가 결과를 넘기는 동작으로 보고 "보고 정리 중" 연출(서류 정리 자세)로 처리합니다. 메시지 내용은 표시하지 않습니다.
> - **서브에이전트 유형 3가지** (`capture.py breakdown`으로 확인):
>   1. **일반 위임** (`general-purpose` 등): `Agent` 위임 → `SubagentStart` → 툴 이벤트(`agent_id` 포함) → `SubagentHandback` → `SubagentStop` → `PostToolUse(Agent)`.
>   2. **신호 없는 위임** (`web-fetch`): `Agent` 위임 → 툴 이벤트만 오고 `SubagentStart`/`SubagentStop`이 없습니다 → `PostToolUse(Agent)`로 끝납니다.
>   3. **Claude Code 내부 작업**: `agent_type`이 빈 `SubagentStop` 하나만 옵니다 (16건 중 14건). 다른 이벤트가 없고 사용자가 맡긴 일이 아니므로 **무시**합니다.
> - 그래서 팀원 종료 규칙을 이렇게 정했습니다: `SubagentStart`를 받은 팀원과 백그라운드 위임은 `SubagentStop`으로, 그 밖에는 `PostToolUse(Agent)`로 끝냅니다. 종류가 빈 신호는 무시합니다. 안전장치로, 팀장의 응답이 끝날 때(`Stop`) 남은 포그라운드 팀원은 보고하고 퇴근합니다.
> - 메인의 `Bash` 하나가 끝나지 않은 채 남은 경우가 있었습니다 (중단 추정). 팀장의 `Stop`/새 프롬프트에서 진행 중인 툴을 비우므로 화면에 남지 않습니다.
> - `TERM_PROGRAM`: iTerm2는 `iTerm.app`, VS Code 터미널은 `vscode`.
> - `idle_prompt` 알림은 이번 수집에 없었습니다 (파서는 처리함).
>
> **끝 이벤트가 오지 않는 경우** (개선 4, 2026-11-11. Claude Code 훅 문서와 2.1.321 실행 파일의 코드로 확인, 실제 중단을 수집해 보지는 못함)
> - 사용자가 Esc로 중단하면 **`Stop`은 오지 않습니다** (문서: "Does not run if the stoppage occurred due to a user interrupt"). 돌던 도구를 취소해도 `PostToolUse`·`PostToolUseFailure`가 오지 않습니다(문서). 중단된 서브에이전트의 `SubagentStop`은 정리 단계에서 보내는 코드가 있지만(실행 파일) 수집으로 확인하지 못했습니다.
> - **실패한 도구는 `PostToolUseFailure`로만 끝납니다.** 기본 9종만 설치돼 있으면 실패한 도구에는 끝 이벤트가 없습니다.
> - **`Notification`에는 `agent_id`가 없습니다** (실행 파일: 공통 필드를 만들 때 서브에이전트 정보를 넘기지 않음). 서브가 낸 승인 요청도 메인 스레드의 `permission_prompt`로 오고, 승인 창이 뜨고 6초 안에 답하지 않았을 때만 옵니다. `PermissionRequest`에는 `agent_id`가 붙습니다.
> - `idle_prompt`는 응답이 끝나고 60초쯤 뒤, 그 사이 입력이 없을 때 옵니다(문서). 중단한 뒤에도 오는지는 확인하지 못했습니다.
> - 이 경우들은 리듀서의 암묵적 종료 규칙(§5.3)이 맡습니다.
>
> ⚠️ **M0에서 반드시 확인할 것:** 필드 구성은 Claude Code 버전마다 다를 수 있습니다. 구현 전에 사용 중인 버전에서 실제 페이로드를 수집해 테스트 픽스처로 저장하고([M0 안내](M0-capture.md)), 파서는 그 픽스처를 기준으로 만듭니다.

### 4.2 훅 스크립트

`~/.claude/hooks/claude-office.sh`에 설치합니다. 원본은 `Sources/OfficeServer/Resources/claude-office.sh`이고 앱 번들에 들어 있습니다 (아래는 요약). 테스트용으로 `CLAUDE_OFFICE_ENDPOINT` 환경 변수로 엔드포인트 파일 위치를 바꿀 수 있습니다.

```sh
#!/bin/sh
# 아무것도 출력하지 않고 항상 exit 0. 앱이 꺼져 있으면 연결이 바로 거부되어 즉시 끝납니다.
ENDPOINT_FILE="${CLAUDE_OFFICE_ENDPOINT:-$HOME/Library/Application Support/ClaudeOffice/endpoint}"
[ -r "$ENDPOINT_FILE" ] || { cat >/dev/null; exit 0; }
read -r PORT TOKEN < "$ENDPOINT_FILE"
case "$PORT" in '' | *[!0-9]*) cat >/dev/null; exit 0 ;; esac   # 비었거나 깨진 파일 (개선 7)
curl -s --connect-timeout 0.3 -m 1 -X POST \
  -H "Content-Type: application/json" \
  -H "X-Office-Token: $TOKEN" \
  -H "X-Office-Term: ${TERM_PROGRAM:-unknown}" \
  -H "X-Office-Host-Session: ${CLAUDE_CODE_HOST_SESSION_ID:-}" \
  -H "X-Office-Pid: $PPID" \
  -H "X-Office-App: ${__CFBundleIdentifier:-}" \
  --data-binary @- "http://127.0.0.1:$PORT/v1/hook" >/dev/null 2>&1
exit 0
```

> **동기 전송인 이유 (M2 첫 실행에서 발견):** 처음에는 curl을 백그라운드로 띄우고 바로 끝냈는데, Claude Code는 훅을 별도 프로세스 그룹에서 실행하고 훅이 끝나면 그룹 전체를 종료합니다. 그래서 백그라운드 curl이 보내기 전에 죽어 훅이 하나도 도착하지 않았습니다. 지금은 응답(202)을 받을 때까지 기다리며, 앱이 응답하기 전에 바로 202를 돌려주므로 보통 수 밀리초 안에 끝납니다. 이벤트가 순서대로 도착하는 효과도 있습니다. `OfficeServerTests`의 "프로세스 그룹이 종료되어도" 테스트가 이 경우를 재현합니다.

- `X-Office-Term`으로 iTerm2, Apple Terminal, VS Code, Ghostty 등을 구분합니다. "터미널로 이동" 기능에 씁니다.
- `X-Office-Host-Session`(M4.5a)은 Claude 데스크톱 앱 세션의 id(`local_…`)입니다. 데스크톱 앱이 훅 프로세스에 `CLAUDE_CODE_HOST_SESSION_ID`로 넘겨 주며, 터미널 세션에서는 비어 있습니다. 서버는 `local_` + 영숫자·하이픈 형식일 때만 받습니다 (파일 경로에 쓰기 때문). 이 헤더가 추가되어 스크립트 내용이 바뀌었으므로, 이전 스크립트가 설치된 맥에서는 메뉴바에 "훅 스크립트를 업데이트해야 해요"가 뜹니다.
- `endpoint` 파일에는 앱이 실행될 때마다 `포트 토큰`을 기록합니다. 기본 포트는 47821이며, 사용 중이면 다른 포트를 고르고 파일을 갱신합니다.
- **엔드포인트 파일 안전 (개선 7)** — 같은 폴더의 임시 파일을 `rename(2)`로 옮겨 씁니다. 끌 때는 내용이 자기 포트·토큰일 때만 지웁니다(설치된 앱이 켜진 채 `make serve`를 돌렸다 끄면 앱의 파일을 지우던 것). 앱은 5초마다 파일을 읽어, 없어졌으면 다시 쓰고, 다른 포트·토큰이면(다른 프로세스가 가로챔) 다투지 않고 연동 경고(`HookAlert.endpointLost`, 빨강)와 설정 → 연동의 "엔드포인트 파일" 항목으로 알립니다. "서버 다시 시작"이 되찾습니다.
- **`X-Office-Pid`·`X-Office-App` (개선 7)** — 스크립트의 `$PPID`와 `__CFBundleIdentifier`(macOS가 앱에서 띄운 프로세스에 넣는 값). Claude Code 2.1.321에서 훅 스크립트의 부모는 Claude Code 자신입니다(실측: `/bin/sh` 스크립트 → 부모 `claude`). 서버는 숫자·번들 id 꼴만 받고, 훅이 아직 응답을 기다리는 동안 `sysctl`로 그 프로세스를 읽어 셸(`sh`·`bash`·`zsh` 등)이면 부모로 올라가 Claude Code 프로세스(번호 + 시작 시각)를 찾습니다(조회 한 번에 약 9마이크로초, 프로세스를 더 띄우지 않음). 데스크톱 앱 세션은 보지 않습니다. 번들 id는 VS Code·Insiders·Cursor(모두 `TERM_PROGRAM=vscode`) 중 그 세션을 띄운 앱으로 이동하는 데 씁니다(`SessionDestination.resolve(…, app:)`). 스크립트가 바뀌었으므로 이전 스크립트가 설치된 맥에서는 "훅 스크립트를 업데이트해야 해요"가 뜹니다. 옛 스크립트도 그대로 동작하며 PID 퇴근·앱 구별만 빠집니다.

### 4.3 settings.json 훅 등록 (앱의 "훅 설치" 버튼이 자동으로 처리)

```json
{
  "hooks": {
    "SessionStart":     [{ "hooks": [{ "type": "command", "command": "~/.claude/hooks/claude-office.sh" }] }],
    "SessionEnd":       [{ "hooks": [{ "type": "command", "command": "~/.claude/hooks/claude-office.sh" }] }],
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "~/.claude/hooks/claude-office.sh" }] }],
    "PreToolUse":       [{ "matcher": "*", "hooks": [{ "type": "command", "command": "~/.claude/hooks/claude-office.sh" }] }],
    "PostToolUse":      [{ "matcher": "*", "hooks": [{ "type": "command", "command": "~/.claude/hooks/claude-office.sh" }] }],
    "Notification":     [{ "hooks": [{ "type": "command", "command": "~/.claude/hooks/claude-office.sh" }] }],
    "Stop":             [{ "hooks": [{ "type": "command", "command": "~/.claude/hooks/claude-office.sh" }] }],
    "SubagentStop":     [{ "hooks": [{ "type": "command", "command": "~/.claude/hooks/claude-office.sh" }] }],
    "PreCompact":       [{ "hooks": [{ "type": "command", "command": "~/.claude/hooks/claude-office.sh" }] }]
  }
}
```

설치기는 `claude --version`을 확인해서 2.1.318 이상이면 `SubagentStart`, `PermissionRequest`, `PermissionDenied`, `PostToolUseFailure`, `StopFailure`를 함께 등록합니다. 그보다 낮으면 위 기본 이벤트만 등록합니다. 지원하지 않는 이벤트 이름이 설정 검증 오류를 일으킬 수 있기 때문입니다. 버전은 `~/.local/bin/claude`·`~/.claude/local/claude`·`/opt/homebrew/bin/claude`·`/usr/local/bin/claude`·PATH를 먼저 직접 실행해 읽고, 없을 때만 로그인 셸(`$SHELL -lc`)을 씁니다. GUI 앱의 PATH(`/usr/bin:/bin:/usr/sbin:/sbin`)와 로그인 zsh로는 `~/.local/bin`을 못 찾기 때문입니다. 출력에서는 "Claude Code"가 든 줄(없으면 버전으로 시작하는 마지막 줄)의 x.y.z만 받아 셸 배너의 다른 버전을 집지 않습니다. 앱은 켤 때와 메뉴·연동 탭을 열 때(10분에 한 번) 버전을 다시 보고, 등록된 이벤트가 이 버전에 권하는 것보다 모자라면 "다시 설치"를 권합니다(버전을 모르면 따지지 않음).

**설치기 동작 규칙**

1. `~/.claude/settings.json`을 `settings.json.bak-YYYYMMDD-HHMMSS`로 백업합니다. 바뀐 것이 없으면(이미 같은 훅) 쓰지도 백업하지도 않고, 백업은 이 이름 꼴만 최근 5개를 남깁니다(개선 7).
2. 기존 훅은 그대로 두고, 우리 항목만 추가합니다. 우리 항목은 명령 경로(`claude-office.sh`)로 구분합니다.
3. 여러 번 실행해도 결과가 같아야 합니다(멱등성).
4. 제거·재설치는 우리 **핸들러**만 지웁니다. 사용자가 같은 그룹에 넣어 둔 다른 훅과 matcher는 남고, 핸들러가 모두 빠진 그룹만 지웁니다(개선 7).
5. 프로젝트별 `.claude/settings.json`과 관리형(managed) 설정은 건드리지 않습니다.
6. `settings.json`이 심볼릭 링크(dotfiles 등)면 링크를 풀어 대상 파일에 쓰고 권한을 지킵니다(원자적 쓰기가 링크를 일반 파일로 바꾸던 것, 개선 7). 번들 스크립트는 한 번만 읽고, 없으면 설치가 오류를 낼 뿐 앱은 죽지 않습니다.

### 4.4 서브에이전트 식별

| 상황 | 처리 |
|---|---|
| 페이로드에 `agent_id` / `agent_type`이 있음 (2.1.318 확인) | 그대로 사용합니다. 툴 이벤트에 `agent_id`가 있으면 그 팀원의 활동, 없으면 팀장의 활동입니다 |
| `PreToolUse(Task/Agent)`만 있음 | `tool_input.subagent_type`, `description`으로 팀원을 만들고, `tool_use_id`로 시작과 종료를 짝짓습니다 |
| (구버전 대비) `agent_id`가 없어 누가 했는지 알 수 없음 | 그 세션에 활성 팀원이 한 명이면 그 팀원에게, 여러 명이면 "팀 공용 활동"으로 처리합니다 (팀 구역에 아이콘만 표시) |

툴 이름은 버전에 따라 `Task` 또는 `Agent`일 수 있으므로 둘 다 처리합니다.

**세션의 부모 (M4.5a).** 훅 페이로드에는 "이 세션을 어느 세션이 띄웠는지"가 없습니다. 그래서 데스크톱 앱이 남기는 세션 정보 파일을 **읽기만** 합니다 (공개 API가 아니므로 형식이 바뀌면 조용히 폴더 규칙으로 대체).

- 위치: `~/Library/Application Support/Claude/claude-code-sessions/<계정>/<조직>/<local_id>.json`
- 쓰는 필드: `cliSessionId`(= 훅 `session_id`), `spawnedFrom.sessionId`(부모 `local_id`, 사용자가 직접 연 메인 세션에는 없음), `title`, `originCwd`/`cwd`
- 앱(`OfficeServer.DesktopSessionDirectory`)이 헤더의 `local_id`로 파일을 찾고, 부모를 따라 최상위까지 올라가(최대 8단계, 순환 방지) `SessionHint { ancestors(가까운 부모부터, 훅 session_id), rootCwd(최상위 세션 폴더), title }`를 만들어 이벤트에 붙입니다. 파일은 10초 캐시하고, 못 찾으면 2초 뒤 다시 찾습니다 (SessionStart 시점에 파일이 아직 없을 수도 있어서).
- 코어(`OfficeCore`)는 파일을 모르고 힌트만 받습니다. 힌트가 늦게 와도(파일이 나중에 생김) 다음 이벤트에서 반영합니다 (§5.1).

### 4.5 고정 직원 프로필 수집

- `~/.claude/agents/*.md`와 각 팀 `cwd`의 `.claude/agents/*.md`를 읽어 frontmatter의 `name`, `description`을 가져옵니다.
  - 구현(`OfficeServer.AgentDefinitionDirectory`): 행 폴더 → 그 위 폴더들(홈 직전까지) → `~/.claude/agents` 순서로 찾고, 같은 이름은 가까운 쪽이 이깁니다. 심볼릭 링크 파일도 읽고, 폴더마다 10초 캐시합니다.
  - 직접 만든 에이전트 서브의 신원 카드 "에이전트" 줄 아래에 설명을 보여 줍니다 (`<example>` 같은 태그 블록 앞까지, 4줄까지, 전체는 마우스를 올리면). 설명은 작업 내용이 아니라 정의이므로 표시 수준과 관계없이 보입니다.
- `name`이 고정 직원의 키가 됩니다. 외형은 이름 해시로 결정해서 항상 같게 유지하고, 사용자가 앱에서 바꿀 수 있습니다(§9.4).
- `general-purpose`처럼 기본 제공되는 서브에이전트는 **임시 직원**으로 처리합니다. 출근할 때마다 외형이 바뀌고, 머리에 새싹 🌱 액세서리를 답니다.

---

## 5. 도메인 모델 (OfficeCore)

```swift
// 정규화된 이벤트 (HookParser의 출력)
public enum OfficeEvent: Equatable, Sendable {
    case sessionStarted(SessionRef, cwd: String, term: String?)
    case sessionEnded(SessionRef)
    case promptSubmitted(SessionRef)
    case toolStarted(ActorRef, ToolCall)
    case toolFinished(ActorRef, ToolCall, outcome: ToolOutcome)
    case subagentSpawned(parent: SessionRef, member: MemberRef, task: String?)
    case subagentFinished(MemberRef)
    case permissionRequested(ActorRef, summary: String?)
    case waitingForInput(SessionRef)
    case turnEnded(SessionRef)
    case compacting(SessionRef)
}

public struct ToolCall: Equatable, Sendable {
    public var id: String?           // tool_use_id
    public var name: String          // "Read", "Edit", "Bash", "mcp__x__y" …
    public var category: ToolCategory
    public var subject: String?      // 파일명, 명령어 앞부분, 검색어 등 (표시용으로 요약됨). MCP는 nil — 문구는 MCPNames (§10.2)
}

public enum ToolCategory: Sendable {
    case read        // Read, Grep, Glob, LS, NotebookRead
    case write       // Edit, Write, MultiEdit, NotebookEdit
    case shell       // Bash, BashOutput
    case web         // WebSearch, WebFetch
    case plan        // TodoWrite, ExitPlanMode
    case delegate    // Task, Agent
    case mcp         // mcp__*
    case other
}

public struct Agent: Identifiable, Sendable {
    public let id: AgentID
    public var role: Role                // .lead / .member
    public var profile: AgentProfile     // 이름, 외형, 고정 여부
    public var teamID: TeamID
    public var activity: Activity
    public var mood: Mood                // 표정 선택에 영향 (연속 오류 → 곤란 등)
    public var activitySince: Date
}

public enum Activity: Equatable, Sendable {
    case arriving, idle, thinking
    case reading(String?), writing(String?), running(String?), browsing(String?)
    case planning, delegating(to: AgentID), reporting(to: AgentID)
    case waitingForPermission(String?), waitingForInput
    case celebrating, troubled, compacting, onBreak, napping, leaving
}

public struct Team: Identifiable, Sendable {
    public let id: TeamID          // cwd 경로 해시
    public var name: String        // 폴더 이름 (예: "a-sdn-portal")
    public var leadIDs: [AgentID]  // 같은 프로젝트에서 세션 여러 개 가능
    public var memberIDs: [AgentID]
    public var deskIsland: Int     // 사무실의 책상 섬 슬롯 번호
    public var color: TeamColor    // 러그·명패 색
}
```

- `OfficeReducer.apply(_ event: OfficeEvent, at: Date, state: inout OfficeState) -> [Directive]`: 상태를 바꾸고 연출 지시를 돌려주는 **순수 함수**입니다.
- 시간은 `Clock` 프로토콜로 주입합니다. 테스트에서는 가짜 시계로 "3초 경과"를 재현합니다.
- ~~같은 프로젝트에서 세션을 여러 개 열면 같은 팀에 팀장이 여러 명 생깁니다(공동 팀장석).~~ → M4.5a에서 방·파트·직함으로, M5(1)에서 메인·서브·행으로 바꿨습니다 (§5.1).

> 위 코드는 처음 설계안입니다. 실제 구현은 `Sources/OfficeCore/Model/`을 보세요 (`OfficeEvent`는 구조체 + `Kind`, 행은 `Team`, 아래 §5.1의 `Part`·`JobTitle`·`Seat`·`SessionHint`).

### 5.1 메인·서브·행 (M5(1), 2026-11-08 개정)

사용자는 Claude 데스크톱 앱에서 메인 세션을 여러 개 열고, 거기서 세션을 더 띄워 일합니다. 사무실의 단위는 **메인 하나 = 행 하나**입니다.
(M4.5a의 "같은 폴더 = 한 방, 나중 세션 = 파트장/팀원" 규칙과 M4.5b의 팀장실·파트 칸은 이것으로 바뀌었습니다. 기록은 §6.8·§6.9.)

| 개념 | 코드 | 설명 |
|---|---|---|
| 행 | `Team` (`TeamID` = `<폴더>#<열린 순번>`) | 메인 하나와 그 서브들. `name`(폴더 이름), `folder`, `island`(메인 번호 자리, 메인 번호 = island + 1), `order`(열린 순서 = 위에서 아래로) |
| 세션 기록 | `Part` (`state.parts[session]`) | 세션 하나(메인 또는 서브 세션). `order`(들어온 순서), `ancestors`(데스크톱 정보의 조상), `title`(데스크톱 세션 제목) |
| 직함 | `JobTitle` (`Agent.title`), `Agent.number` | `.main(n)`("메인" 또는 "메인1·2…", number 0), `.sub(n)`("서브" 또는 "서브1·2…", 행마다 따로) |
| 책상 | `Seat(desk:)` (`Agent.seat`) | 0 = 메인 책상(가장 왼쪽), 서브는 1번부터 빈자리 없이 |

규칙:

1. **메인 판별** — 데스크톱 세션 정보에 부모(`spawnedFrom`)가 없거나 부모가 사무실에 없으면 새 행을 열고 메인이 됩니다. 같은 폴더에서 직접 연 두 번째 세션, 터미널 CLI 세션(데스크톱 정보 없음)도 각자 메인입니다. 행 이름은 최상위 세션 폴더(없으면 자기 폴더) 이름이고, `…/.claude/worktrees/<이름>`은 원래 폴더로 합칩니다.
2. **서브** — 조상 중 사무실에 있는 가장 가까운 세션의 행에 서브로 들어갑니다 (손자 세션도 같은 메인의 서브). 그 행의 세션들(메인·서브 세션)이 부른 모든 서브에이전트(기본·직접 만든 에이전트)도 그 행의 서브입니다.
3. **번호** — 메인은 사무실 전체에서 1명이면 "메인", 2명 이상이면 "메인N"(행이 열릴 때 비어 있는 가장 작은 번호, 고정). 서브는 행마다 1명이면 "서브", 2명 이상이면 "서브N"이고, **서브 번호 = 책상 번호**입니다(M6(14), 그전에는 "출근 때 비어 있는 가장 작은 번호, 고정"이라 서브1~4 중 1·3이 빠지면 "서브4 · 서브2"가 남았음). 그래서 행은 언제나 왼쪽부터 서브1..n이고, 가운데 서브가 빠지면 그 책상으로 옮겨 앉는 오른쪽 끝 사람만 이름이 바뀝니다(`Beat.reseated`가 새 자리와 직함을 함께 실음). 1명 ↔ 여럿이 바뀌면 표시가 바뀝니다 (`Beat.retitled`). 에이전트 종류는 신원 카드의 "에이전트" 줄에만 보여 줍니다. 메인 번호를 다시 써도 행 순서는 메인이 온 순서라, 새 메인은 언제나 맨 아래 행입니다.
4. **책상** — 메인은 0번, 새 서브는 오른쪽 끝(사람 수 번째) 책상. 가운데 서브가 퇴근하면 **오른쪽 끝 사람만** 그 책상으로 옮겨 앉고(`Beat.reseated`) 끝 책상을 치웁니다. 앉아 있는 사람들이 줄줄이 밀려나지 않고, 빈 책상도 남지 않습니다. 옮겨 앉은 사람은 그 책상 번호를 서브 번호로 받습니다(3번). 미니 칸은 따로 고르므로(§10.1) 미니에서는 "서브2 · 서브1"처럼 번호 순이 아닐 수 있습니다.
5. **늦게 온 부모** — 하위 세션이 먼저 이벤트를 보내 자기 행의 메인이 되었다가 부모가 오면, 부모가 메인 책상을 넘겨받고 먼저 온 세션은 오른쪽 끝 서브가 됩니다. 하위 세션 여럿이 각자 행을 열었으면 부모의 행 하나로 합칩니다. 정보 파일이 늦게 생겨 다른 메인의 하위로 밝혀진 메인도 그 행으로 옮기고(사람들은 책상 순서대로 오른쪽 끝에 서브로), 원래 행은 닫습니다 (`Beat.teamClosed`). 정보가 서로를 부모로 가리키면(순환) 그대로 둡니다.
   - **쉬고 있는 메인 불러오기 (M5(4) 화면 확인, 2026-11-08):** 부모(메인)가 데스크톱 앱에 열려 있지만 쉬고 있어서 훅을 보내지 않으면, 앱을 다시 켠 뒤 서브 세션만 일할 때 서브가 계속 메인으로 보였습니다. 그래서 서브 세션의 힌트에 최상위 세션의 데스크톱 id·제목·열림 여부(`SessionHint.rootHostSession`·`rootTitle`·`rootIsOpen`, 보관하지 않았으면 열림)를 싣고, 그 메인이 사무실에 없으면 **먼저 입력 대기로 앉힌 뒤** 서브를 그 행에 넣습니다(`OfficeState.summonRoot`). 서브가 이미 메인 자리에 와 있었으면 다음 훅 때 위의 규칙대로 메인 자리를 넘겨받습니다. 보관한(닫은) 메인은 불러오지 않습니다.
6. **승진** — 메인 세션이 끝나면 그 메인의 서브에이전트도 함께 퇴근하고, 남은 서브 세션 중 가장 먼저 온 세션이 메인 책상으로 승진합니다 (`Beat.promoted` → 정보 갱신, 이동, "제가 메인 자리를 맡을게요!"). 사람이 모두 떠난 행은 닫힙니다.
7. **얼굴** — 세션 직원은 세션 id(`session#<id>`), 직접 만든 에이전트는 종류 이름, 기본 에이전트는 출근 순번으로 1순위 외형이 정해집니다. 출근할 때 지금 사무실에 있는 사람과 겹치면 다른 조합을 고르고(`AppearanceAllocator`, §9.4), 한번 정한 얼굴은 퇴근할 때까지 그대로입니다. 메인 ↔ 서브가 바뀌거나 행이 합쳐져도 얼굴은 그대로입니다.

---|---|---|
| 방 | `Team` (`TeamID` = 방 폴더) | 메인 세션 하나와 그 세션이 띄운 세션들. 같은 폴더에서 직접 연 두 번째 메인 세션과 터미널(CLI) 세션도 같은 방에 파트장으로 합류합니다. 사무실에서는 팀장실 + 파트 칸 (M4.5b, §8.1) |
| 파트 (내부 개념) | `Part` (`state.parts[session]`) | 세션 하나와 그 세션이 부른 서브에이전트 묶음. `number` 0 = 팀장의 파트, 1… = 다른 세션의 파트 = 칸 번호 (출근 때 고정, 빈 번호 재사용). `order`(방에 들어온 순서), `ancestors`, `title`(데스크톱 세션 제목). 화면에는 "파트"라는 말을 쓰지 않고 "팀장 칸", "팀원1 칸"으로 보입니다 |
| 직함 | `JobTitle` (`Agent.title`), `Agent.number` | `.teamLead`("팀장", number 0), `.teammate(n)`("팀원" 또는 "팀원1·2…"). 세션 팀원과 서브에이전트가 한 번호 줄(`Agent.number`)을 씁니다 |
| 소속 파트 | `Agent.part` | 서브에이전트는 자기를 부른 세션의 파트 = 그 세션의 칸에 앉음 |
| 자리 | `Seat` (`Agent.seat`) | `Seat.office`(팀장실) 또는 `Seat(part:desk:)`: 칸 번호 + 칸 안 책상 번호(0 = 세션 팀원 자리, 서브에이전트는 1번부터, 4번 이상은 칸 앞에 서는 자리) (M4.5b) |

규칙:

1. **방 정하기** — 힌트의 조상 중 사무실에 있는 가장 가까운 세션의 방 → 힌트의 최상위 세션 폴더 방 → 자기 `cwd` 폴더 방. 폴더는 끝의 `/`를 떼고, `…/.claude/worktrees/<이름>`은 원래 폴더로 합칩니다 (방 이름도 원래 폴더 이름).
2. **직함** — 방의 첫 세션(메인 세션)이 팀장, 그 밖의 모든 사람(다른 세션, 서브에이전트)은 팀원입니다. 팀원 번호는 출근 때 비어 있는 가장 작은 번호로 정해 고정합니다. 방에 팀원이 1명이면 "팀원", 2명 이상이면 "팀원1", "팀원2"로 표시하므로, 두 번째 팀원이 오면 첫 팀원의 표시가 "팀원" → "팀원1"로 바뀝니다 (`Beat.retitled`). 에이전트 종류(code-reviewer, Explore …)는 이름에 쓰지 않고 신원 카드의 "에이전트" 줄에만 보여 줍니다 ("code-reviewer · 직접 만든 에이전트", "Explore · 기본 에이전트").
3. **메인 세션이 늦게 나타나면** (하위 세션이 먼저 이벤트를 보냄, 또는 정보 파일이 늦게 생김) — 지금 팀장이 그 세션의 하위 세션이면 팀장 자리를 넘겨받고, 먼저 와 있던 하위 세션은 팀원이 됩니다 (자리와 칸 맞바꿈, 빈 팀원 번호를 받음).
4. **승진** — 팀장 세션이 끝나면 방은 남은 세션이 있는 동안 유지되고, 가장 먼저 온 세션 팀원(order가 가장 작은)이 팀장으로 승진해 팀장실로 걸어가 앉습니다 (`Beat.promoted` → 정보 갱신, 이동, 환호·"제가 팀장 자리를 맡을게요!"). 팀원 번호는 내놓고, 그 세션의 서브에이전트는 팀장 칸(0번)으로 옮깁니다.
5. **방 닫기** — 사람이 모두 떠난 방은 닫힙니다 (`Beat.teamClosed` → `closeTeam`). 무대는 남은 직원이 문을 나간 뒤 그 방의 띠와 명패를 비우고(그 자리에 아무도 없을 때), 아래 방들은 직원과 함께 올라옵니다. 새 방은 비어 있는 가장 작은 방 번호(`island`, 색에 씀)를 다시 쓰고, 띠는 맨 아래에 붙습니다 (M4.5b, §8.1).
6. **이름 겹침 방지** — 화면 이름은 팀원 번호 규칙으로 겹치지 않습니다. 내부 프로필 이름(같은 종류의 고정 직원 "code-reviewer (2)")도 빈 번호를 다시 씁니다. 외형 키는 팀장 `lead@<방>`, 세션 팀원 `part@<방>#<칸 번호>`이고, 승진해도 얼굴은 그대로입니다 (같은 얼굴이 둘이 되면 출근 순번으로 바꿈).

---

### 5.2 데스크톱 세션 미리 출근 (M5(5), 2026-11-08)

직원은 훅 이벤트가 와야 출근하고 상태는 앱 메모리에만 있어서, 앱을 다시 켜면 사무실이 비어 있었습니다. 데스크톱 앱에는 디렉토리 4개가 열려 있는데 사무실에는 앱을 켠 뒤 움직인 세션 하나만 보였습니다. 그래서 앱이 디렉토리 목록을 새로 읽을 때(켤 때 + 5초마다) 데스크톱 앱에 열려 있는 세션을 **"쉬는 중"으로 미리 앉힙니다.**

- **대상 (`DesktopResidents.roll`, OfficeServer, 순수 계산)** — 보관하지 않았고(`!isArchived`) 훅과 이어 줄 `cliSessionId`가 있는 세션. **활동 기간은 따지지 않습니다**: 처음엔 24시간 안에 활동한 세션만 앉히려 했지만, 실제 목록(2026-11-08)에서 열린 디렉토리 4개 중 3개가 3~11일 전 활동이라 그 기준으로는 여전히 하나만 보였습니다. 데스크톱 앱 사이드바·디렉토리 드롭다운과 같은 기준으로 맞춥니다. 서브에이전트는 훅으로만 알 수 있어 앉히지 않습니다.
- **관계와 순서** — 부모(`spawnedFrom`)를 따라 조상의 CLI 세션 id를 모으고(§5.1 규칙 그대로: 사무실에 있는 가장 가까운 조상의 서브, 없으면 메인), 최근에 활동한 행이 먼저(위 행·작은 메인 번호), 행 안에서는 부모 먼저, 그다음 만든 순서(`createdAt`).
- **조용히 출근 (`OfficeState.syncResidents` → `Beat.settled`)** — 활동은 `.idle`, `activitySince` = 데스크톱 앱의 마지막 활동 시각. 연출(`Choreographer.settle`)은 출입문에서 걸어 들어오지 않고, 인사·말풍선·효과음·알림·현황 줄 기록 없이 쉰 시간에 맞는 쉼 단계 자리에 바로 놓습니다: 10분 이상 → 자기 책상에서 잠듦(💤), 3분 이상 → 안마 의자(비었으면), 1분 이상 → 소파, 아니면 자기 책상. 그 뒤는 평소 쉼 흐름(§6.2)이 이어 갑니다. 상태 칩·패널·현황 줄은 "쉬는 중", 패널에는 세션 제목.
- **응답 중에 앱을 켠 세션 (`ResidentSession.isResponding`, 2026-11-19)** — 응답 중(도구 없이 긴 글을 만드는 동안은 훅이 몇 분씩 없음)에 앱을 다시 켜면 다음 훅이 올 때까지 "쉬는 중"으로 앉아 있었습니다. 정보 파일의 `lastTurnEdgeAt`은 응답이 시작할 때와 끝날 때 찍히고 `lastActivityAt`은 응답이 도는 동안 계속 올라가므로(수십 초 간격, 불규칙), **마지막 활동이 응답 경계보다 1초 넘게 뒤이고 5분 안**이면 응답 중으로 봅니다. 실측(이 맥의 세션 255개): 끝난 응답은 차이 0.013~0.06초, 응답 중인 두 세션은 2.4초·498초, 예외 하나는 26시간 전에 멈춘 세션(3.8시간)이라 최근 조건으로 걸러집니다. `latestUserFrameAt`과의 비교는 응답 중인 두 세션에서 부호가 달라 쓰지 않습니다. 응답 중이면 `.thinking`(시작 = 응답 경계)으로 자기 책상에 앉히고, `lastPromptAt` = 응답 경계·`completedAt` 없음(배지 없음), `lastHeardAt` = 마지막 활동이라 훅이 끝내 없으면 그때부터 `silenceLimit`(1시간) 뒤에 쉬는 상태로 풀립니다. 한계: 5분 넘게 활동 기록이 없는 응답은 여전히 쉬는 중으로 앉고, 서브에이전트는 정보 파일에 없어 다음 훅에 나타나며, 문서에 없는 필드라 없으면 쉬는 중으로 앉힙니다.
- **같은 사람으로 이어 가기** — 훅의 `session_id`가 `cliSessionId`와 같으므로 그대로 같은 캐릭터가 깨어나 일합니다(번호·행 그대로). 데스크톱 앱이 같은 데스크톱 세션의 CLI 세션 id를 바꾸면(정보 파일의 `cliSessionId`가 새 id) 같은 데스크톱 세션으로 앉아 있던 사람을 새 id로 이어 갑니다(`OfficeState.rekey`. 훅 쪽은 `SessionHint.hostCliSession`이 훅의 `session_id`와 같을 때만 — 세션 안에서 실행한 `claude` 명령도 같은 데스크톱 세션 id를 물려받기 때문). 이미 훅으로 온 세션은 다시 앉히지 않고 제목·부모만 맞춥니다. 새 id의 첫 훅이 정보 파일보다 먼저 오면(파일을 늦게 썼거나 10초 캐시가 낡음) 새 사람으로 앉아 메인이 둘이 되므로 두 겹으로 막습니다(2026-11-19, work-stats 행이 둘로 보인 증상): ① 훅 쪽은 캐시한 `cliSessionId`가 훅의 `session_id`와 다르면 캐시를 2초(`missTTL`)까지만 믿고 다시 읽습니다. ② 5초마다 맞출 때 정보 파일의 `priorCliSessionIds`(전에 쓰던 CLI 세션 id)로 앉아 있는 같은 데스크톱 세션의 사람을 찾아, 새 id가 아직 없으면 일하는 중이어도 이어 가고(`rekey`), 이미 둘 다 있으면 옛 사람을 내보내고 그 행을 새 사람의 행에 합칩니다(`OfficeState.retire`: 조상 id 바꾸기 → `endSession` → `reconcileTeams`). 세션 안에서 실행한 `claude` 명령은 그 목록에 없어 건드리지 않습니다.
- **퇴근** — 보관했거나 목록에서 사라진 데스크톱 세션(`Part.hostSession`이 열린 목록에 없음)은 평소처럼 퇴근합니다(§5.1 승진 규칙 포함). 다만 파일을 읽기 시작한 뒤 훅이 왔거나, 훅으로 일하는 중(마지막 활동이 10분 안)이면 그대로 둡니다. 파일을 하나도 읽지 못한 결과로는 아무도 퇴근시키지 않습니다. 기간 기준이 없으니 "오래 쉬어서 퇴근"도 없습니다.
- **화면에 보일 행 (화면 확인 뒤)** — 행 순서와 메인 번호는 메인이 온 순서로 고정이라, 앱을 켠 뒤 새로 연 세션은 맨 아래(메인5)가 되어 3행 창에서는 숨고 며칠째 자는 메인이 화면을 차지했습니다. 그래서 행이 다 들어가지 않으면 **가장 최근에 활동한 행**들을 보여 주고 가장 오래 조용한 행부터 숨깁니다(§6.10 `FloorPlan`). 보이는 행끼리의 위아래 순서와 번호는 그대로입니다. 개선 5(2026-11-11)부터 보이던 행은 쉬거나 45초 넘게 조용할 때만 밀려납니다(바쁜 행이 넷 이상이면 훅마다 행이 통째로 바뀌었음, §6.10).
- **영향 없는 것** — 터미널 CLI 세션과 `office-sim replay`의 가짜 세션은 데스크톱 id가 없어 건드리지 않습니다 (SessionEnd를 못 받은 터미널 세션도 시간으로 퇴근시키지 않습니다, §5.3).
- **죽은 터미널 세션 퇴근 (개선 7, PID 확인)** — 앱(`SessionProcessTracker`, OfficeServer)이 데스크톱 id가 없는 세션마다 마지막 훅의 Claude Code 프로세스(§4.2 `X-Office-Pid`)를 기억하고, 디렉토리 목록을 읽는 5초 주기에 그 프로세스가 아직 있는지 봅니다(같은 번호라도 시작 시각이 다르면 없는 것). 없으면 그 세션의 `sessionEnded`(reason `process_exited`)를 엔진에 넣어 SessionEnd를 받은 것처럼 퇴근시킵니다(승진·행 닫기·알림 지우기, 30초 안의 늦은 훅 버림, §5.3). 코어 `OfficeState`는 프로세스를 모릅니다. PID를 받지 못한 세션(옛 스크립트, 앱을 켠 뒤 아직 훅이 없음)은 그대로 둡니다. `claude --resume`이 같은 세션을 다른 프로세스로 이으면 새 PID로 바꿉니다. 미니 사무실(§10.1)의 우선순위는 요청·완료·답변 대기 시각으로만 정하므로 미리 앉힌 사람(요청 기록 없음)이 최근 요청한 행을 밀어내지 않고, 훅을 보낸 행이 없을 때만 첫 행(가장 최근에 활동한 데스크톱 세션)을 보여 줍니다.

### 5.3 암묵적 종료: 끝 이벤트 없는 턴·도구·서브·세션 (개선 4, 2026-11-11)

바쁜 상태는 끝 이벤트(`Stop`, `PostToolUse`, `SubagentStop`, `SessionEnd`)가 와야 풀리는데, 그 이벤트는 오지 않을 수 있습니다(§4.1 "끝 이벤트가 오지 않는 경우"). 그래서 **뒤따르는 신호로 끝을 미루어 압니다** (`OfficeState`, 상수는 `OfficeState.toolBatchWindow` 등).

| 끝나지 않은 것 | 끝난 것으로 보는 신호 | 처리 |
|---|---|---|
| 턴 (Stop 없음) | 쉬지 않는 세션에 `idle_prompt` 또는 새 요청(`UserPromptSubmit`), 또는 세션 전체가 1시간 조용함 | `abandonTurn` → `Beat.turnAbandoned`: 남은 도구를 비우고, 포그라운드 서브는 보고 없이 퇴근(`left`), 열린 기록을 닫고, 승인 대기 알림을 지우고, 쉬는 상태로. 사용자가 멈춘 턴으로 보아 "확인 안 함"·"답변 필요"·응답 완료 알림은 없음 |
| 도구 (PostToolUse 없음) | 그 사람의 앞 `PreToolUse`로부터 2초 넘게 지나서 온 `PreToolUse` (새 묶음) | 남아 있던 도구를 버림(`beginTool`), 그 기록은 "닫힘". 2초 안에 이어 온 `PreToolUse`는 같은 묶음의 병렬 도구라 그대로 |
| 서브 (SubagentStop 없음) | 그 세션의 턴이 닫힘(포그라운드), 또는 그 서브의 훅이 1시간 없음(백그라운드 포함) | 보고 없이 퇴근 |
| 세션 (SessionEnd 뒤 늦은 훅) | SessionEnd 뒤 30초 안에 온 그 세션의 훅 (64개까지 기억) | 버림. `SessionStart`·새 요청이면 다시 출근 |
| 압축 (끝 신호 없음) | 5분 (M6(2)), 또는 위의 턴 신호 | 쉬던 중의 압축이면 쉬던 상태로, 응답 중이면 턴을 닫음 |
| 출근 중 | 10초 | 세션은 쉬는 중(쉰 시간은 출근 때부터), 서브는 생각 중 |

- **승인 알림의 주인:** `agent_id` 없는 `permission_prompt`는 그 세션에서 가장 최근에 도구를 시작해 아직 끝내지 않은 사람(메인 또는 서브)의 요청으로 보고 그 도구를 붙입니다. 이미 누가 승인을 기다리는 중이면(`PermissionRequest`가 먼저 옴) 같은 요청이라 넘깁니다. 도는 도구가 없으면 전처럼 메인의 "무엇인지 모르는 승인 대기"입니다. 병렬 서브가 여럿이면 주인을 틀릴 수 있습니다(같은 세션 안에서).
- **기다리는 세션은 건드리지 않음:** 누군가 승인·질문 답을 기다리는 세션에는 1시간 규칙을 쓰지 않습니다(사용자를 기다리는 것).
- **세션은 시간으로 퇴근시키지 않음 (§5.2와 같은 까닭):** 열어 둔 채 며칠 쉬는 세션이 흔해서, 훅이 없다는 것만으로는 죽은 세션(kill -9)과 쉬는 세션을 가릴 수 없습니다. 죽은 터미널 세션은 바쁜 채로 남지는 않고(1시간 뒤 쉬는 중) 자리에는 남습니다(프로세스가 살아 있는지 확인해 퇴근시키는 것은 개선 7번에서). 서브에이전트는 원래 잠깐 있다 가는 사람이라 1시간 규칙을 둡니다. 잘못 퇴근시킨 서브는 다음 훅에 다시 나타납니다.
- **묶음 경계는 추정입니다:** 병렬 도구의 `PreToolUse`는 이어서 오고(스트리밍 실행이면 다음 도구 블록이 다 올 때까지의 간격), 다음 응답의 도구는 모델 왕복 뒤에 옵니다. `PostToolBatch` 훅(2.1.321에 있음)을 받으면 정확히 알 수 있지만 설치 목록에 없습니다.

## 6. 연출 엔진 (Choreographer)

### 6.1 연출 지시 (Directive)

```swift
public enum Directive: Equatable, Sendable {
    case spawn(AgentID, at: Spot)                     // 문 앞에 등장
    case walk(AgentID, to: Spot)                      // 길찾기 이동
    case sit(AgentID), stand(AgentID)
    case pose(AgentID, Pose)                          // 지속 동작: typing, reading, holdingCup …
    case gesture(AgentID, Gesture)                    // 1회성 동작: wave, nod, thumbsUp …
    case express(AgentID, Expression, for: Duration?) // 표정
    case emote(AgentID, Emote)                        // 머리 위 아이콘: ❗ ❓ 💡 💦 ✨ 💤 ♪
    case say(AgentID, Bubble)                         // 말풍선
    case status(AgentID, StatusPill?)                 // 머리 위 상태 칩 ("Edit · RouterConfig.java")
    case prop(AgentID, Prop?)                         // 들고 있는 소품: 책, 서류, 커피, 노트북
    case effect(Effect)                               // 종이비행기, 하이파이브 반짝임 등
    case sound(SoundCue)                              // 효과음 (§11). 재생 여부는 SoundPlayer가 설정을 보고 결정
    case despawn(AgentID)
}
```

### 6.2 이벤트 → 연출 매핑

| 이벤트 / 상태 | 위치 | 자세·제스처 | 표정 | 말풍선·아이콘 |
|---|---|---|---|---|
| 세션 시작 | 문 → 메인 책상 | 걷기 → 앉기, 손 흔들기 | 기본 | "좋은 아침이에요!" |
| 프롬프트 입력 | 메인 책상 | 종이비행기 받기 | 놀람 → 기쁨 | 💡 |
| 생각 중 (프롬프트 후 첫 툴 전) | 자리 | 턱 괴기 | 생각 | 생각 풍선 "음…" |
| read (Read/Grep/Glob) | 자기 자리 (책장은 2026-11-08에 없앰) | 책 펴 읽기 | 집중 | 상태 칩 "Read · auth.ts" |
| write (Edit/Write) | 자리 | 타이핑 | 집중 | 상태 칩 "Edit · RouterConfig.java" |
| shell (Bash) 2초 이내 | 자리 | 타이핑 (모니터 초록 빛) | 집중 | 상태 칩 "Bash · git status" |
| shell (Bash) 2초 초과 | **자기 책상** (M4.5b: 서버랙 없앰) | 모니터를 보며 기다리기, 모니터 진행 표시 깜빡임 | 기본 → 끝나면 기쁨(성공)·곤란(실패) | ⏳ + 상태 칩 "Bash · swift build" |
| web (WebSearch/WebFetch) | **자기 책상** (M5(1): 리서치 데스크 없앰) | 타이핑 | 집중 | 상태 칩 "WebSearch · …" |
| plan (TodoWrite) | **화이트보드** | 마커로 쓰기 | 집중 | "할 일 정리!" |
| delegate (Task/Agent) | 메인 책상 | 일어나서 손짓 | 기쁨 | 부른 사람 "○○ 부탁해요!" (§7.3 대화 스크립트) |
| 서브 출근 | 문 → 부른 사람 옆 → 오른쪽 끝 새 책상 | 걷기, 고개 끄덕 | 의욕 | 서브 "맡겨주세요!" |
| **권한 승인 대기** | 자리 | **일어나서 손 들기** (반복) | 간절 | 외침 풍선 "`npm test` 실행해도 될까요?" + ❗ (MCP: "브라우저 써도 될까요?", "새 세션 시작 해도 될까요?") |
| 툴 오류 | 자리 | 머리 긁적 | 곤란 | 💦 "어라…?" |
| 연속 오류 3회 이상 | 자리 | 머리 감싸기 | 슬픔 | 💦 "으으…" (mood = troubled) |
| 서브에이전트 완료 | 자기 책상 → 부른 사람 옆 | 하이파이브 | 뿌듯 | 서브 "다 했어요!" / 부른 사람 "고마워요!" ✨. 부른 사람이 승인 대기·쉬는 중(소파·안마 의자·잠)·정리 중이면 그 사람 쪽 연출을 건너뛰어 "!"·Zz·♪를 지우지 않고, 서브는 자리에서 뿌듯해한 뒤 퇴근(신호·`await` 없음, 개선 8) |
| 서브 퇴근 | 부른 사람 옆 → (가끔 탕비 코너에서 물 한 잔) → 문 | 손 흔들기, 컵 들고 마시기 | 기쁨 | (책상과 명패를 치움. 가운데 책상이면 오른쪽 끝 서브가 옮겨 앉음) |
| 응답 완료 (Stop) | 자리 | 기지개 | 뿌듯 | ✨ "끝!" |
| 끝 신호 없이 닫힌 턴 (중단 등, §5.3 `turnAbandoned`) | 자기 책상으로 | 앉기 (축하·효과음 없음) | 기본 | 칩·⏳·💡·외침 풍선·소품을 거둠. 쉼 단계는 이때부터 다시 셈. 남은 서브는 손 흔들고 퇴근 (하이파이브 없음) |
| **답변 필요** (응답이 질문·결정 요청으로 끝남, M6(4)) | **자기 책상에서 기다림** (쉬러 가지 않고, 잠들지 않음) | 갸웃 한 번 | 기본 | 머리 왼쪽 위 파란 말풍선 "?" 배지 |
| **확인 안 함** (응답을 끝냈는데 그 세션을 아직 안 봄, M6(4)) | 아래 쉼 단계 그대로 | 쉼 단계 그대로 | 쉼 단계 그대로 | 머리 왼쪽 위 ✉ 배지 (Zz·♪는 오른쪽 위 그대로) |
| 입력 대기 60초 이상 | **휴게 공간** (가끔 탕비 코너 냉장고를 들러 음료) | 커피·음료 마시기 | 편안 | ♪ |
| 입력 대기 3분 이상 | **안마 의자** (빈 의자가 있으면, 2개) | 안마받기 (몸 미세 진동, 느린 고개 흔들림, 팔은 팔걸이) | 기쁨 | ♪ |
| 입력 대기 10분 이상 | 안마 의자(앉아 있었으면) 또는 자기 자리 | 꾸벅꾸벅 | 졸림 | 💤 |
| 컨텍스트 정리 (PreCompact) | 그 자리 (책상·소파·안마 의자, 걷지 않음) | 서류 정리 (Zz·♪·컵을 내림) | 집중 | "서류 정리 중…" |
| 세션 종료 | 자리 → 문 | 손 흔들기 | 기쁨 | "수고하셨습니다!" |

### 6.3 깜빡임 방지 규칙 (가장 중요한 튜닝 포인트)

툴 호출은 수십 밀리초 단위로 연달아 일어나기 때문에, 그대로 그리면 캐릭터가 정신없이 움직입니다.

1. **최소 유지 시간:** 한 활동은 최소 2.5초 유지합니다. 그 사이 들어온 이벤트는 카테고리별로 최신 것만 남기고 합칩니다.
2. **이동 문턱:** 자리를 떠나는 이동은 "그 활동이 계속될 것"이라는 근거가 있을 때만 합니다.
   - read: 10초 안에 5회 이상
   - shell: `PostToolUse`가 2초 안에 오지 않음
   - web, plan: 즉시 이동 (보통 오래 걸리기 때문)
3. **우선순위:** 권한 대기 > 오류 > 위임·보고 대화 > 일반 활동 > 잡담. 높은 우선순위가 오면 이동 중이어도 즉시 반영합니다.
4. **이동 취소:** 목적지에 도착하기 전에 활동이 끝나면 그 자리에서 돌아섭니다.
5. **동시 이동 제한:** 한 팀에서 동시에 걷는 캐릭터는 최대 2명입니다.

### 6.4 M1 구현 메모 (설계에서 구체화하거나 바뀐 점)

- **모습 규칙은 한 곳 (개선 11):** 상태 → 모습(자세·손에 든 것·표정·늘 따라붙는 아이콘)은 `Choreographer.look(for:)` 하나가 정합니다. 앞선 것이 이깁니다: 승인 대기(손 들기) → 대화 정리(서류) → 보이는 활동(일하는 중은 툴 종류별, 긴 셸 명령은 모니터 보기·⏳, 생각 중) → 쉼 단계(소파·안마·잠) → 자리에서 쉼. 일을 시작할 때·쉼 단계에 들어갈 때·조용히 앉힐 때·자리를 옮긴 뒤·화면에 다시 세울 때(`restoreDirectives`) 모두 이 값을 써서, 다시 세워도 일하던 모습 그대로입니다(웹 검색은 타이핑, 냉장고에서 꺼낸 음료는 음료 그대로, 긴 명령 기다림은 평온한 표정, 화이트보드 앞에서 생각 중이면 생각하는 모습). 인사·축하·놀람 같은 잠깐의 표정·제스처·아이콘(💡·❓·💦·✨)은 상태가 아니라서 각 비트가 따로 냅니다.
- **두 단계 구조:** `OfficeState`(리듀서)가 이벤트를 받아 의미 단위의 `Beat`(출근, 위임, 보고, 승인 요청 …)를 내고, `Choreographer`가 `Beat`를 `Directive`로 바꿉니다. 앱은 `OfficeEngine` 하나만 들고 `handle(hookPayload:)`와 `tick(at:)`(0.25초 주기)만 부르면 됩니다.
- **직원별 대기열:** 씬은 직원마다 지시를 순서대로 실행합니다. `walk`와 `wait`는 다음 지시를 막고, 두 직원의 타이밍은 `signal`/`await`로 맞춥니다 (보고하러 온 팀원이 도착한 뒤 팀장이 하이파이브). `await`부터 `awaitEnd`까지는 함께하는 연출이라, 신호를 보낼 사람이 그 무대에 없으면(화면 밖 서브, `Stage.withdraw`) 기다리지 않고 건너뜁니다(개선 5). 받는 사람 없이 남은 신호는 보낸 사람이 무대를 떠날 때 지웁니다. 승인 요청·보고·퇴근처럼 급한 연출은 `clearQueue`로 시작합니다. `agent`가 없는 지시(팀 열기, 종이비행기, 알림성 효과음)는 바로 실행합니다.
- **유지 시간의 예외:** 더 바쁜 활동으로 바뀔 때(대기 → 생각 → 작업)는 2.5초를 기다리지 않고 바로 보여줍니다. 같은 등급끼리나 덜 바쁜 쪽으로 바뀔 때만 기다리고, 그 사이 들어온 활동은 최신 것만 남깁니다.
- ~~**읽기 횟수:** 책장 이동 판단(10초 안에 5회)~~ → 2026-11-08 책장을 없애 파일 읽기는 늘 자기 책상에서 합니다.
- **위임은 팀장 자리에서:** 팀장이 책장이나 서버랙에 있을 때 위임하면 먼저 자리로 돌아오고, 팀원은 팀장 자리로 찾아옵니다.
- **서브에이전트 연결:** `Agent` 툴의 PreToolUse로 팀원을 먼저 만들고, `SubagentStart`나 툴 이벤트의 `agent_id`를 같은 종류의 대기 중인 팀원에 묶습니다. `SubagentStart`를 받은 팀원과 백그라운드 위임(`run_in_background`)은 `PostToolUse(Agent)`가 먼저 와도 `SubagentStop`까지 남고, 그 밖의 팀원은 `PostToolUse(Agent)`에서 보고합니다 (§4.1 M0 결과).
- **공동 팀장:** 같은 폴더에서 세션을 여러 개 열면 같은 팀에 "팀장 2", "팀장 3"이 생깁니다.
- **대사 선택:** 주어진 정보(작업 이름, 직원 이름, 명령)를 가장 많이 쓰는 줄을 우선 고릅니다. 모든 대사는 해요체이며, 테스트가 반말 대사를 잡아냅니다.
- **효과음 위치:** 직원 대기열 안의 효과음(말풍선 블립, 문 종, 보고 소리)은 그 동작과 함께 울리고, 알림성 소리(노크, 뾰롱, 띠리링)는 바로 울립니다. 승인 요청 노크는 말풍선 블립 없이 노크만 울립니다.

### 6.5 M2 구현 메모

- **훅 서버는 Network.framework 대신 BSD 소켓으로** 만들었습니다 (`OfficeServer`). macOS와 Linux에서 같은 코드가 돌아서, 서버·토큰 검증·훅 스크립트를 클라우드에서도 끝에서 끝까지 테스트할 수 있습니다. `poll` 기반 대기 루프라 멈출 때 깔끔하게 끝납니다.
- 훅은 연결마다 동시에 받되 **도착 순서대로** 엔진에 넘깁니다. 병렬 툴 호출처럼 훅 자체가 동시에 실행되면 순서가 뒤바뀔 수 있어, 리듀서가 이미 끝난 `tool_use_id`의 늦은 시작을 무시합니다.
- **훅 스크립트는 동기 전송입니다** (§4.2). 백그라운드 curl은 Claude Code의 프로세스 그룹 정리 때문에 도착하지 못했습니다.
- 훅 스크립트는 앱 번들(패키지 리소스)에 들어 있고, 설치할 때 `~/.claude/hooks/claude-office.sh`로 복사합니다. 앱이 업데이트되어 스크립트가 바뀌면 "다시 설치" 배너가 뜹니다.
- 메뉴바 목록은 코어의 `Roster`가 만듭니다 (상태 이름, 승인 대기 모음, 표시 수준 적용). 앱은 그리기만 합니다.
- 앱 타깃은 Swift 5 언어 모드 + 최소 동시성 검사로 둡니다 (코어 패키지는 Swift 6). 서버 콜백은 `DispatchQueue.main`으로 옮겨 순서를 지킵니다.

### 6.6 M3 구현 메모

- **무대(Stage)를 렌더러와 분리했습니다** (`OfficeStage`, 순수 Swift). 직원별 대기열, 걷기 시간(거리 ÷ 120pt/초), `wait`, `signal`/`await`, 자리 예약을 무대가 처리하고, SpriteKit은 매 프레임 무대 상태를 그대로 옮겨 그리기만 합니다. 덕분에 Linux에서 시간을 흘려가며 테스트하고, 같은 그림 데이터로 SVG 스냅숏을 찍어 맥 없이 장면을 확인할 수 있습니다 (`make snapshot`, [예시](m3/)).
- **그림은 데이터입니다** (`OfficeArt`, `CharacterArt`). 미리보기의 SVG 도형을 그대로 옮겼고, SpriteKit(`SKShapeNode`)과 SVG 렌더러가 같은 데이터를 씁니다. 자세는 `RigAnimator`가 시각과 상태로 계산합니다 (숨쉬기, 깜빡임, 걷기, 타이핑, 손 들기, 제스처).
- **길찾기는 GameplayKit 대신 직접 구현한 A\***입니다 (16pt 격자, 8방향, 직선 줄이기). 책상·의자처럼 가구와 겹치는 자리는 "입구(approach)"까지 걸어간 뒤 한 걸음 들어갑니다.
- **배치:** 책상 섬은 두 열, 섬마다 책상 4개(팀장석은 가운데 왼쪽), 팀이 늘면 아래로 줄이 늘고 리서치 코너·휴게실이 따라 내려갑니다. 책상이 모자라면 섬 앞에 서서 일합니다.
- **급한 연출(clearQueue) 중에도 걷기는 목적지까지 계속합니다.** 중간에 멈추면 연출 엔진이 아는 위치와 어긋나기 때문입니다 (스냅숏에서 발견).
- 무대는 사무실 창이 닫혀 있어도 앱 모델이 30fps로 흘립니다. 창을 열면 그때의 모습이 바로 보입니다.
- 이름 충돌을 피하려고 `Expression`→`FacialExpression`, `Gesture`→`BodyGesture`로 바꿨습니다 (macOS의 Foundation·SwiftUI와 충돌).
- **캐릭터를 클릭하면 신원 카드**가 창 오른쪽 위에 뜹니다 (역할, 팀, 폴더, 지금 하는 일, 세션, 터미널). 고른 캐릭터는 몸 둘레 외곽선(밝은 테 + 팀 색 테)과 머리 위 팀 색 ▼로 표시하고(M6(15), 그전 발밑 고리는 책상·소파·안마 의자 앞판에 가려졌음), 빈 곳 클릭·✕·Esc로 닫습니다. 폴더와 세부 내용은 표시 수준이 "상세"일 때만 보입니다. 세션 직원의 카드에는 그 세션이 부른 서브에이전트를 **"맡긴 일"** 줄로 보여 줍니다(직함·에이전트 종류·상태 칩, 누르면 그 서브로, `RosterTeam.subagents(calledBy:)`, 2026-11-19): 백그라운드로 맡기면 세션은 응답을 끝내고 쉬는데 서브만 일하고, 서브 세션이 부른 서브도 메인의 행에 한 줄로 앉아 누구 일인지 알 수 없었기 때문입니다. 설계서 §10의 인스펙터는 M5에서 이 카드를 넓혀 만듭니다.
- **사무실 창 오른쪽에 직원 현황 패널**을 둡니다 (팀별 직원, 상태 칩, 지금 하는 일, 경과 시간). 줄을 누르면 사무실에서 그 캐릭터를 고른 것과 같고, 툴바 버튼으로 접습니다. 메뉴 목록·카드·패널의 얼굴은 모두 `CharacterArt.portrait`(사무실 캐릭터와 같은 부위 데이터)로 그립니다.
- 씬은 창 크기를 그대로 따르고(`resizeFill`), 사무실을 창에 맞게 줄여 위쪽 가운데에 둡니다. 창 비율이 달라 남는 곳은 벽과 바닥 무늬를 이어 그려 검은 여백이 없습니다 (`OfficeArt.layers(extent:)`).
- 명패처럼 상자 안 글자는 `SKLabelNode`의 `.center`(줄 높이 기준)가 아니라 "가H"의 글리프 높이 가운데로 맞춥니다.
- Esc는 SpriteKit 뷰가 먼저 받아 `onExitCommand`가 동작하지 않으므로, 사무실 창의 키 입력을 로컬 이벤트 모니터로 가로채 카드를 닫습니다.
- 책상 명패는 9.5pt 굵은 글씨로 키우고, 글자를 세로 가운데(`TextBaseline.central`)에 맞췄습니다. 긴 이름은 책상 폭에 맞춰 "…"로 줄입니다.
- 말풍선·상태 칩·머리 위 아이콘과 효과음 재생은 M4에서 붙였습니다 (§6.7).

### 6.7 M4 구현 메모

- **말풍선 표시 규칙(§7.2)은 무대가 판단합니다.** 팀 구역마다 말풍선은 3개까지이고, 넘치면 덜 중요한 것(외침 > 말 > 생각 > 속삭임)의 자리를 빼앗거나 대기열에서 기다립니다. 밀려난 말풍선은 남은 시간을 들고 기다렸다가 자리가 나면 다시 뜹니다. 6초 넘게 기다린 말은 버리고, 외침 풍선은 버리지 않습니다. `dismissBubble`은 기다리던 말풍선도 함께 지웁니다.
- **말풍선 블립은 말풍선이 실제로 뜰 때 울립니다.** 연출 엔진은 `sound(.bubble)` 다음에 `say`를 내고, 무대는 블립을 말풍선에 붙여 두었다가 화면에 띄울 때 울립니다 (대기열에서 기다리면 그때까지 미룸).
- **배치는 `Overlay`(OfficeStage, 순수 Swift)가 정합니다.** SpriteKit과 SVG 스냅숏은 같은 `OverlayItem`(도형 + 위치·크기·투명도)을 그리기만 합니다.
  - 표시 단계(§10.1): 실제 표시 배율로 32·18·10자, 0.8 미만이면 상태 칩을 숨기고 0.5 미만이면 외침 풍선만 남깁니다. 마우스를 올린 직원은 줄이지 않고 전체를 보여줍니다 (최대 60자).
  - 표시 수준(§7.4): "요약"이면 상태 칩을 그리는 순간 툴 종류("명령 실행 중", MCP는 `StatusPill.summary` "브라우저 사용 중")로 바꾸고, "비공개"면 말풍선과 상태 칩 없이 아이콘·표정만 그립니다. 설정을 바꾸면 이미 떠 있는 칩에도 바로 적용됩니다.
  - 겹침 방지: 상태 칩 → 말풍선(중요한 것, 앞에 선 직원부터) 순서로 자리를 잡습니다. 화면 안으로 밀고, 겹치면 폭의 절반까지 옆으로 비켜 보고, 그래도 겹치면 위로 쌓습니다. 꼬리 끝은 언제나 주인의 머리 위(상태 칩이 있으면 칩 위)를 가리키므로 가장자리에서 밀린 말풍선은 꼬리가 기울어집니다.
  - 말풍선은 0.18초 동안 톡 튀어나오고, 아이콘은 1.8초 주기로 통통 뜁니다. 도형이 그대로이면 SpriteKit 노드를 다시 만들지 않습니다.
- **글자 폭은 어림합니다** (`TextMetrics`, Apple SD Gothic Neo 실측 비율: 한글 0.87em). 렌더러와 무관하게 말풍선 크기를 정하기 위해서이고, SpriteKit은 실제 폭이 더 넓으면 글자를 가로로 살짝 줄여 상자 안에 넣습니다. 글꼴은 따로 번들하지 않고 시스템 글꼴(Apple SD Gothic Neo)을 그대로 씁니다 (M6(13)에서 검토 후 유지, §9.5).
- 그림은 미리보기의 `bubble`·`pill`·`emote`를 옮겼습니다. 속삭임 풍선의 점선 때문에 `ArtShape.dash`를 추가했고, SpriteKit은 `CGPath.copy(dashingWithPhase:)`로 그립니다.
- **효과:** 프롬프트가 오면 종이비행기가 위에서 곡선을 그리며 팀장에게 날아오고(1.3초), 하이파이브에는 반짝임이 터집니다 (두 사람이 함께 해도 하나만). 종이비행기 기울기는 15° 단위로 맞춰(`OverlayArt.snappedPlaneAngle`) 한 번 나는 동안 그림이 7가지쯤이고, 앱의 굽기 캐시가 다음 비행에도 같은 텍스처를 다시 씁니다(예전에는 프레임마다 새 그림, 개선 8).
- **표정 10종과 제스처 12종은 M3 리그에 이미 있었습니다** (타이핑·턱 괴기·손 들기·커피 마시기는 자세로). M4에서 엄지척 손 모양을 그렸고, 연출에 갸웃(입력 대기), 끄덕임(승인됨), 엄지척(보고를 받은 팀장)을 연결했습니다.
- 승인된 뒤 같은 종류의 작업이 이어지면 손 든 자세가 남던 문제를 고쳤습니다. 승인 대기가 풀리면 자세를 되돌리고 보이는 활동을 처음으로 돌려, 이어지는 활동이 자세·소품·표정을 다시 정합니다. 💡❓💦는 작업을 다시 시작하면 내립니다.
- **효과음 재생**은 앱의 `SoundPlayer`가 합니다: 레시피를 앱 안에서 합성해 버퍼로 캐시(블립처럼 무작위 음이 섞인 소리는 4가지 변형), `AVAudioEngine` + 플레이어 노드 4개. 마지막 소리 2초 뒤 엔진을 멈춰 대기 중 CPU를 쓰지 않습니다. "사무실이 보인다"는 사무실 창이 열려 있고 가려지지 않은 상태(`occlusionState`)입니다. 미니 사무실(M5)도 같은 기준을 따릅니다.
- 발소리·타이핑 소리는 무대가 걷는 동안·타이핑 자세에서 냅니다 (둘 다 기본으로 꺼짐).
- 설정 창에 **효과음** 탭(전체 켜기, 음량, 알림·장식 항목별 켜기·끄기와 미리 듣기)을 두고, 메뉴바 드롭다운 아래쪽에 음소거 버튼을 두었습니다. 설정은 `sound.enabled`, `sound.volume`, `sound.<항목>.enabled`로 저장합니다.
- ~~집중 모드 감지(§11.3)는 알림 권한과 함께 M5에서 붙입니다.~~ → M5(3)에서 붙였습니다 (§11.3 "집중 모드 존중").

### 6.8 M4.5a 구현 메모

- **세션 판별 경로:** 훅 스크립트 `X-Office-Host-Session` 헤더 → `HookRequestPolicy`가 형식 검사 → `HookDelivery.hostSession` → 앱(`AppModel`)이 훅 서버 전달 큐에서 `DesktopSessionDirectory.hint(forHostSession:)`로 정보 파일을 읽음 → `OfficeEngine.handle(hookPayload:term:hint:at:)` → `OfficeEvent.hint`. 코어는 파일 시스템을 모릅니다.
- 이 맥에서 확인한 사실 (2026-11-08, 데스크톱 앱 4.23118, CLI 2.1.317): 데스크톱 세션의 훅·Bash 환경에 `CLAUDE_CODE_HOST_SESSION_ID=local_…`, 정보 파일의 `cliSessionId`가 그 세션의 훅 `session_id`와 같음, 하위 세션 파일에만 `spawnedFrom.sessionId`. 워크트리 세션의 `originCwd`는 아직 표본이 없어 폴더 정규화(워크트리 합침)로 함께 처리합니다.
- **연출:** `Beat.promoted`/`retitled` → `Directive.refresh(Agent)`(무대가 직원 정보와 명패를 바꿈) + 좌석이 바뀌었으면 새 자리로 이동. 예전 자리에 앉아 있을 때만 바로 옮기고, 다른 구역에 있거나 손을 들고 있거나 자는 중이면 돌아올 때(또는 `linger` 뒤) 새 자리로 갑니다.
- **명패:** 팀장석은 "★ 팀장", 파트장 자리는 직함("파트장1"), 고정 직원 지정석은 종류 이름. 파트장 명패는 자리를 떠나면 떼고, 팀장석·고정 직원 명패는 방이 닫힐 때까지 남깁니다. (→ 2026-11-08 팀원 규칙으로 바뀜: 세션 팀원 자리만 "팀원1", 서브에이전트 책상에는 명패 없음, §5.1·§6.9)
- **화면:** 메뉴바 목록·신원 카드·직원 현황 패널의 이름이 직함으로 나옵니다. 목록 순서는 팀장 → 팀장의 서브에이전트 → 다른 세션 → 그 서브에이전트 … (칸 순서). 다른 세션이 부른 서브에이전트 줄에는 "팀원1 칸"(예전 "파트장1 파트"), 카드에는 "세션"(데스크톱 세션 제목, 표시 수준 "상세"에서만)과 "방"을 보여줍니다. 메뉴 요약은 "방 N · 직원 N".
- ~~좌석은 아직 기존 섬 구조(섬마다 책상 4개, 0번 팀장석)를 그대로 씁니다.~~ → M4.5b에서 팀장실·파트 칸으로 바꿨습니다 (§6.9). 방 선택기는 M5 첫 단계입니다.
- `office-sim` 시나리오 줄에 `"hint": {"ancestors": [...], "rootCwd": ..., "title": ...}`를 쓸 수 있습니다 (`Scenarios/rooms.jsonl`: 팀장 + 파트장 3명 + 다른 방, 팀장 퇴근 후 승진, 빈 방 정리).
- **빈 책상 빌리기** (`Choreographer.seatSpot`, M4.5b에서 칸 단위로 바꿈 → §6.9): 좌석 번호는 사람마다 그대로 두고, 책상(`ChoreographyConfig.desksPerTeam` = `OfficeLayout.deskOffsets.count` = 4)이 없는 좌석의 직원은 ① 지금 빌려 앉은 책상 ② 빈 책상(아무도 앉지 않았고 주인이 없거나 휴게실에 간 자리; 주인 없는 책상 먼저, 팀장석은 마지막) 순으로 빌려 앉습니다. 빌릴 책상이 하나도 없을 때만 섬 앞에 서서 일합니다. 주인이 자기 책상으로 오면(`move`) 앉아 있던 사람은 다른 빈 책상으로, 없으면 섬 앞으로 옮겨 하던 자세를 이어 갑니다(졸던 사람은 휴게실로). 책상이 없으면 섬 앞에서 졸지 않고 휴게실에서 계속 쉽니다. M4.5b의 파트 칸에서도 "빌릴 수 있는 책상 목록"만 칸 단위로 바꾸면 같은 규칙을 씁니다.
- **명패 위치:** 앞판 보이는 부분의 기하학적 가운데(`y - 9.5`)는 상판 테두리 때문에 아래로 치우쳐 보여(스냅숏 실측 위 8px·아래 6px) `OfficeArt.plateLift` = 1pt 올렸습니다(`y - 10.5`, 앱 화면 확인 후 1.5pt에서 조정). 명패 안 글자는 가운데보다 `plateTextDrop` = 0.5pt 내립니다.

### 6.9 M4.5b 구현 메모 (방 배치)

> M5(1)에서 팀장실·파트 칸·빈 책상 빌리기·리서치 데스크를 없애고 행 배치로 바꿨습니다 (§6.10). 아래는 그때의 기록입니다.

- **자리 모델:** `Seat(part:desk:)`와 `Seat.office`. 파트 번호가 곧 칸 번호라 코어(`OfficeState`)가 자리를 정하고, 무대는 칸 번호를 좌표로 바꾸기만 합니다. 팀장은 팀장실, 세션 팀원은 자기 칸의 0번(★) 책상, 서브에이전트는 자기 칸의 1번 책상부터 앉습니다 (고정 직원은 칸 안 지정석).
- **승진·자리 맞바꿈:** 파트 번호가 바뀌면 그 세션 직원의 자리도 새 칸으로 옮깁니다 (세션 팀원 → 팀장실, 서브에이전트 → 같은 번호 책상). 서브에이전트에게는 `Beat.reseated` → `refresh` + 이동을 냅니다. 팀장이 퇴근하면 팀장 서브에이전트도 함께 퇴근하므로 0번 칸이 비고, 승진한 세션 팀원의 서브에이전트가 그 칸으로 걸어갑니다.
- **빈 책상 빌리기 (칸 단위):** 책상이 없는 자리(칸에 4명 이상)의 서브에이전트는 ① 지금 빌린 책상 ② 자기 칸의 빈 책상(서브에이전트 책상 → ★ 자리) ③ 빈 칸(쓰는 파트가 없는 칸)의 책상 순으로 빌리고, 없으면 칸 앞에 섭니다. 다른 파트의 칸과 팀장실은 빌리지 않습니다. 주인(세션 팀원)이 휴게 공간·안마 의자에 가 있으면 그 ★ 자리도 빌릴 수 있고, 돌아오면 비켜 줍니다 (M4.5a 규칙 그대로).
- **칸 수:** `Choreographer.cellCount(maxPart:)` = 가장 큰 칸 번호가 있는 줄까지(한 줄 2칸). 연출 엔진은 사무실에 있는 직원의 파트로, 무대는 화면에 있는 직원(문으로 나가는 중 포함)의 파트·자리로 셉니다. 무대 쪽이 언제나 같거나 커서 엔진이 없는 칸을 빌리는 일이 없고, 그래도 없는 칸으로 가라는 지시가 오면 무대가 먼저 줄을 늘립니다.
- **띠 늘리기·줄이기 (`Stage.updateLayout`):** 칸이 필요하면 바로 아래로 줄을 늘리고 아래 방들은 직원과 함께 통째로 내려갑니다 (걷던 직원은 새 길로). 맨 아래 줄이 통째로 비거나 방이 닫히면, 그 자리에 서 있거나 지나가는 직원이 없을 때 줄이고 아래 방들이 올라옵니다. 띠 순서는 방이 열린 순서이고 새 방은 맨 아래에 붙습니다 (위 방이 닫히면 다음 방이 왼쪽 위 팀장실로 올라옴).
- **여러 방 표시 (M5 전까지, M5(1)·M5(4)에서 바뀜 — `StageConfig.room`은 만들지 않고 `OfficeFloor`를 여럿 둠):** 사무실 창은 지금처럼 모든 방을 보여 주되, 방마다 띠(팀장실 + 칸)를 아래로 쌓습니다. 첫 띠만 휴게 공간이 있어 최소 2줄이고, 둘째 방부터는 최소 1줄입니다. 방이 둘 이상이면 배율이 작아지는 것(3줄 ≈ 0.76)은 M5 방 선택기로 풉니다. **방 하나만 그리는 무대**는 `StageConfig.room`으로 만듭니다: 다른 방 직원의 지시와 방 열기·닫기를 무시하고, 그 방이 첫 띠(왼쪽 위 팀장실)에 놓입니다. 연출 엔진은 하나를 그대로 쓰고 무대만 방마다 두면 됩니다.
- **팀장실:** 왼쪽 열(x 0~210) 첫 줄 높이. 낮은 유리 칸막이(장애물)로 오른쪽과 아래를 막고, 오른쪽 칸막이에 책상 뒤 통로 높이의 출입구 틈(56pt)을 둡니다. 위임·보고 때 서브에이전트는 출입구로 들어와 팀장 책상 뒤 통로에 섭니다 (`Spot.beside`). 여럿이 오면 옆자리를 나눠 섭니다 (예약 키 `beside:`).
- **휴게 공간:** 첫 띠의 왼쪽 열, 팀장실 아래(y 440~631, 띠가 바뀌어도 움직이지 않음). 소파 2자리 + 서는 자리 2개 + 안마 의자 1개 + 커피 카운터. 아래 띠(리서치 코너·휴게실)를 없애 메인 1 + 세션 팀원 2(2줄)의 높이가 830 → 666이 되어, 사무실 영역 1140×650에서 배율 0.78 → 0.98 (상태 칩이 보이는 단계).
- **쉼 단계:** 60초 → 휴게 공간(소파·커피), 3분 → 안마 의자(비어 있을 때만), 10분 → 안마 의자에 있으면 거기서, 아니면 자기 자리에서 꾸벅꾸벅. 리그 `.massage`: 몸이 잘게 떨리고 고개를 느리게 흔들며 팔은 팔걸이(±30°). 안마 의자 등판 롤러는 앉은 사람이 있을 때만 2.6초 주기로 오르내립니다 (`OfficeArt.liveLayers`: 렌더러가 매 프레임 계산하고 바뀔 때만 다시 그림).
- **서버랙 제거 → 책상에서 기다리기:** 셸 명령이 2초를 넘기면 자리를 옮기지 않고 리그 `.watching`(손은 책상 위, 천천히 갸웃하다 가끔 콕 끄덕) + ⏳ 아이콘 + 상태 칩. 모니터에 진행 막대가 차오르고 불빛이 0.5초마다 깜빡입니다. 끝나면 성공은 기쁨 + 끄덕임, 실패는 기존 오류 연출(💦·곤란). 다른 활동이 보이면 ⏳를 내립니다. 상태 칩이 떠 있으면 머리 위 아이콘은 칩과 겹치지 않게 머리 옆으로 내립니다.
- **탕비 코너:** 서버랙 자리(오른쪽 벽)에 냉장고·정수기·컵 선반. 쉬러 가는 길에 40%는 냉장고에서 캔 음료(`Prop.drink`)를 꺼내 들고 가고, 보고를 마친 서브에이전트의 35%는 정수기에서 물 한 잔(2.4초) 마시고 퇴근합니다. 확률은 난수열 대신 직원 id 해시로 정해 대사 선택에 영향을 주지 않고, 동시에 2명까지만 들릅니다 (§6.3: 이동은 쉬러 가거나 퇴근하는 순간에만 한 번).
- **리서치 데스크:** 지구본·스탠드를 없애고 창문 아래에 스탠딩 테이블(노트북 4대)을 두었습니다. 직원은 데스크 뒤(창 쪽)에 서서 화면 쪽을 봅니다.
- **말풍선 제한 단위:** `maxBubblesPerUnit = 3`을 칸 단위로 셉니다 (`Stage.bubbleUnit`: 팀장실은 따로, 팀장 서브에이전트는 0번 칸, 세션 팀원과 그 서브에이전트는 세션 팀원 칸). 칸이 바뀌면(승진) 기다리던 말풍선도 새 칸에서 다시 셉니다.
- **명패·칸 표지:** 명패는 `nameplates[방][Seat]`. 팀장실 "★ 팀장", 세션 팀원 칸의 첫 책상은 직함("팀원1"). 서브에이전트 책상에는 명패를 달지 않습니다 (에이전트 이름을 화면에 쓰지 않으므로). 칸마다 아래에 표지("팀장 칸", "팀원1 칸", 쓰는 파트가 없으면 옅은 "빈 칸")를 달고 러그도 옅게 깝니다. 팀장실 표지는 방 이름입니다.
- **공용 구역 넘침:** 정해진 자리(책장 3, 리서치 데스크 4, 화이트보드 2, 탕비 코너 2, 휴게 공간 4, 안마 의자 1)가 차면 구역 앞 격자(40×26pt, 걸을 수 있고 정해진 자리와 24pt 이상 떨어진 점)에서 가까운 순으로 예약해 섭니다. 예전처럼 한 점에 겹치지 않습니다.
- **상태 칩 묶기:** 같은 공용 구역에 칩이 3개 이상 뜨면 하나로 묶어 "책장 · 6명 읽는 중"처럼 보여 줍니다 (가장 많은 툴 종류로 동사를 정함). 칩이 위로 쌓여 화면 밖으로 잘리던 문제(혼잡 재현: 서버랙 9명)를 없앴습니다.
- **승인 대기의 이동 보정:** 승인 요청은 `clearQueue`로 시작하는데, 팀장 옆에서 자기 자리로 가는 이동이 대기열에 남아 있으면 함께 사라져 팀장 옆에 "앉는" 일이 있었습니다. 이제 손을 든 채로 연출 엔진이 아는 자리로 다시 걸어갑니다.
- 문(오른쪽 위)에서 왼쪽 위 팀장실까지 출입구로 돌아 들어가므로 팀장이 자리에 앉기까지 약 6.6초 걸립니다 (예전 3초 남짓). `make snapshot` 시각을 그에 맞춰 바꿨습니다 ([장면 예시](m4.5/)). 시나리오: `Scenarios/layout.jsonl`(방 배치), `Scenarios/crowd.jsonl`(혼잡 재현).

### 6.10 M5(1) 구현 메모 (행 배치와 메인 선택기 → 디렉토리 목록)

- **사용자 결정 (2026-11-08):** M4.5b 화면에서 팀원이 많아지자 사무실이 축소되어 보기 어려웠습니다. 그래서 ① 사무실은 줄이지 않고(배율 1) ② 직원 현황 위에서 볼 메인을 고르고 ③ 팀장 → "메인", 팀원 → "서브" ④ 팀장 칸·팀원 칸 분류, 팀장실 칸막이, 리서치 자리를 없애고 ⑤ 메인마다 한 행(가장 왼쪽 메인, 오른쪽 서브), 메인이 늘면 다음 행 ⑥ 사람 수만큼만 책상 ⑦ 넘치는 서브·메인은 우선 표시하지 않기로 했습니다. 이어서 행은 **최대 3개**, 탕비 코너·소파·안마 의자 등은 **위쪽에 모으고** 아래에 행이 나란히 들어가게 했습니다.
- **코어:** §5.1 규칙. `OfficeState.relabel`이 모든 사람의 직함을 한 번에 다시 정하고(메인 수는 사무실 전체, 서브 수는 행마다), `compactDesks`가 가운데 빈 책상을 오른쪽 끝 사람으로 메웁니다. 행 합치기는 `reconcileTeams`(메인의 조상이 다른 행에 있으면 그 행으로). M4.5a의 `reconcileLead`(같은 방 안 자리 맞바꿈)는 폴더 방이 없어져 필요 없어 지웠습니다. 고정 직원 지정석(`reservedSeats`)도 책상이 사람마다 생기므로 없앴습니다.
- **연출:** 빈 책상 빌리기(`makeRoom`·`borrowableDesks`)를 지웠습니다 — 사람마다 책상이 있습니다. 웹 검색은 자기 책상에서 타이핑. 자리가 바뀐 서브(`reseated`)·행이 바뀐 서브(합치기)는 자기 책상에 있으면 바로, 다른 곳에 있으면 돌아올 때 새 책상으로 갑니다. 책상에서 자는 중이어도 바로 옮겨 새 책상에서 이어 자고, 손을 든 채(승인·질문 대기)면 답을 받은 뒤 옮깁니다 (2026-11-10: 깨어날 때까지 미루던 때는 며칠 쉬는 서브가 옛 책상에 남아 그 왼쪽 책상들이 빈 채로 행이 늘어나 있었음). 한 번에 여러 사람이 퇴근해 같은 사람이 빈 책상을 차례로 메우면 마지막 책상으로 바로 갑니다(`Choreographer.latestSeatBeats`). `Choreographer.restoreDirectives(for:entering:)`는 화면에 없던 직원을 엔진이 아는 지금 모습(자리, 앉음, 자세, 소품, 표정, 아이콘, 상태 칩, 승인 대기 외침 풍선)으로 다시 세우는 지시를 만듭니다.
- **배치 (`OfficeLayout`):** 크기 = 사무실 영역(창 − 직원 현황 패널) 크기, 최소 1130×638(3행 높이, 2026-11-08 둘째 수정). 뒷벽 앞 위쪽 띠(y 160~272)에 왼쪽부터 휴게 공간(2인용 소파 둘과 그 사이 큰 화분, 큰 화분, 안마 구역의 안마 의자 둘), 책장, 창문(들어가는 만큼 0~2개), 화이트보드, 출입문, 탕비 코너(오른쪽 벽에 붙임). 행은 책상 줄 y = 342 + 130 × 행 번호, 메인 책상 x 70, 서브 책상은 18pt 더 띄운 뒤 92pt 간격. 기본 창(사무실 영역 1140×648)에서 한 행 11명(메인 + 서브 10), 3행. 행마다 메인 색 러그, 메인 책상 아래 폴더 이름 표지(M6(8) 행 색 칩: 행 색 바탕 + 폴더 아이콘 + 10.5pt 굵은 이름, 높이 20, 모서리 6, 굵은 글자 폭 136에서 "…"), 책상마다 직함 명패("★ 메인1", "서브2"). **같은 폴더의 행이 둘 이상 보이면**(둘 다 "claude-office") 그 행들의 표지 둘째 줄에 메인 세션 제목을 9pt로 덧붙입니다(높이 30, 제목은 글자 폭 76에서 "…"라 첫 서브 책상 앞에 닿지 않음). 표시 수준이 상세일 때만, 제목을 모르면(터미널 세션) 폴더 이름 그대로(`Stage.signTitles` ← `OfficeFloor.signTitles`, `OfficeArt.sign(_:title:…)`, 개선 8).
- **수용 수 (`OfficeLayout.capacity`):** 책상 수 = 마지막 책상과 행 끝 "+N" 자리(46pt)가 화면 폭 안에 들어가는 만큼, 행 수 = 화면 높이에 들어가는 만큼(최대 3). 배율은 `displayScale` = 1 (화면이 최소 크기보다 작을 때만 줄임). 행이 닫히는 동안 잠깐 행이 하나 더 있어도 배율을 바꾸지 않고 아래를 잘라 보여 줍니다.
- **보일 사람 고르기 (`FloorPlan`, `OfficeFloor`):** 고른 메인의 행을 온 순서대로 놓고, 화면 행 수를 넘으면 **가장 오래 조용한 행부터** 숨기고(M5(5) 화면 확인: 행의 마지막 활동 = 사람들의 `activitySince`·세션의 `lastPromptAt` 중 가장 최근, `FloorPlan.lastActivity`. 보이는 행의 위아래 순서·메인 번호는 그대로), 화면 책상 수를 넘는 책상 번호의 서브는 숨깁니다(책상이 빈자리 없이 이어지므로 "책상 번호 < 책상 수"만 보면 됨). 엔진은 모든 사람을 계속 연출하고 `OfficeFloor`가 보이는 사람의 지시만 무대에 넘깁니다. 숨어 있던 사람이 보이게 되면(가운데 서브가 퇴근해 끝 서브가 화면 안 책상으로 옮김, 위 행이 닫힘, 숨은 행이 일을 시작해 다른 행 대신 보임) 출입문으로 들어와 지금 있어야 할 곳으로 걷고, 선택·창 크기가 바뀌면 그 자리에 바로 섭니다. 보이던 사람이 숨으면 바로 사라집니다. 행 끝 "+N"은 `Stage.hiddenCounts`, 직원 현황의 "화면에 다 못 보여 준 N명"은 `FloorPlan.hiddenCount`(넘친 서브 + 숨긴 행의 모든 사람).
  - **행 머무름 (개선 5, 2026-11-11):** `FloorPlan.make`가 이전 계획을 받아, 보이던 행은 그대로 두고 빈자리만 숨은 행으로 채웁니다. 숨은 행은 행의 급함(승인 대기 > 일하는 중·답변 필요 > 쉬는 중·출근 중)과 마지막 활동이 둘 다 앞설 때, 보이던 행 중 **쉬는 행은 바로, 일하는 행은 45초(`FloorPlan.linger`) 넘게 조용할 때만** 밀어냅니다(여럿이면 가장 덜 급하고 가장 오래 조용한 행). **승인을 기다리는 숨은 행**은 조용하지 않은 행도 바로 밀어내고(놓치면 일이 멈춤), 승인을 기다리는 보이는 행은 밀려나지 않습니다. 보이는 행이 모두 승인 대기면 숨은 행의 승인 대기는 현황 줄의 "[화면 밖]" 알림으로만 보입니다(§10.2). 답변 필요는 몇 시간씩 남을 수 있어 바로 올리지 않고 일하는 행처럼 다룹니다. 조용한 시간은 고른 행들의 가장 최근 활동(보통 방금 온 훅)부터 셉니다. 행이 바뀌는 판단은 지시가 올 때만 합니다(시간만 흘러 바뀌지 않음).
  - **화면 밖 서브의 보고:** 숨은 서브(+N, 미니의 칸 밖)의 지시를 버릴 때 그 서브가 보낼 `signal`은 `Stage.withdraw`로 거둬, 보고를 기다리던 메인이 8초 시간 제한까지 대기열을 막지 않고 하이파이브·"고마워요"(`await`~`awaitEnd`)를 건너뜁니다. 걷던 사람이 숨어 무대에서 내려갈 때(`Stage.remove`) 아직 보내지 못한 신호도 같습니다.
  - **길찾기 격자:** 한 번의 지시 묶음(`Stage.enqueue`, `OfficeFloor.apply`·`resync`) 동안 배치가 여러 번 바뀌어도 격자와 걷는 사람의 길은 끝에 한 번만 다시 만들고, 크기·장애물이 같으면("+N"만 바뀜 등) 격자를 그대로 둡니다(`Pathfinder.fits`).
- **무대 (`Stage`):** 행 순서는 메인이 온 순서(`Team.order`). 책상 수 = 그 행 직원의 책상·가는 책상·아직 앉아 있는 책상 중 가장 오른쪽까지. 오른쪽 끝 책상은 사람이 떠나면 바로 치우고, 닫힌 행 아래 행들은 그 자리에 아무도 없을 때 직원과 함께 올라옵니다. 명패는 지금 앉은 사람의 직함을 계산해서 답니다(`nameplates`). 말풍선 제한(`maxBubblesPerUnit = 3`)은 행 단위.
- **메인 선택기 (앱, → 아래 둘째 수정에서 디렉토리 목록으로 바뀜):** 직원 현황 패널 맨 위 메뉴(체크 목록 + "모두", 처음엔 모두). 메인마다 "메인1 · 폴더 — 데스크톱 세션 제목". "모두"이면 새로 온 메인도 자동으로 보이고, 하나라도 끄면 그때 있던 메인 목록으로 고정됩니다. 선택은 UserDefaults에 기억합니다(행 id는 앱을 다시 켜면 바뀌므로 다시 켰을 때는 "모두" 여부만 의미가 있음). 직원 현황 목록도 고른 메인과 그 서브만 보여 주고, 신원 카드는 "행: 메인1 · 폴더", 종류 줄은 "직접 연 세션 · 메인", "메인1에서 띄운 세션 · 서브", "서브에이전트 · 서브 (메인1 호출)".
- **M5(1) 둘째 수정 (2026-11-08, 맥 화면 확인 뒤 사용자 요청):**
  - **언제나 3행:** 직원 현황에 메인이 5명인데 화면에는 2행만 보였습니다(창이 낮아 사무실 영역이 638pt보다 작음). 최소 높이를 3행 높이(342 + 130 × 2 + 36 = 638)로 올리고 사무실 영역(`SpriteView`)이 그보다 낮아지지 않게 막아, 메인이 3명 이상이면 늘 3행이 보입니다. 화면 자체가 더 작을 때만 줄여 보여 줍니다.
  - **명패 번호:** 서브가 둘이 되면 첫 서브의 직함이 "서브" → "서브1"로 바뀌는데, 정보 갱신(`.refresh`) 지시가 걷기 지시 뒤에 줄을 서서 자리에 앉은 뒤에야 명패가 바뀌었습니다. 무대가 `.refresh`를 줄 세우지 않고 바로 반영하도록 바꿔, 책상이 늘어날 때부터 "서브1·서브2"로 보입니다.
  - **디렉토리 목록:** Claude Office는 Claude 데스크톱 앱 전용으로 씁니다. 패널 맨 위 제목은 "디렉토리"이고, 데스크톱 앱 세션 정보 파일 중 보관하지 않은 세션들의 폴더(워크트리·띄운 세션은 최상위 세션의 원래 폴더로 묶음, `DesktopSessionDirectory.openFolders`)를 이름순 체크 목록 + "모두"로 보여 줍니다. 5초마다 백그라운드에서 다시 읽습니다. 디렉토리마다 지금 사무실에 있는 사람 수("메인 2 · 7명")를 붙이고, 줄에 마우스를 올리면 전체 경로와 열린 세션 수가 보입니다. 고른 디렉토리에서 연 메인(`Team.folder`가 같은 행)과 그 서브가 사무실과 직원 현황에 나옵니다(`FloorSelection(all:folders:)`, `Roster.filtered(folders:)`). "모두"면 새 디렉토리도 자동 포함, "모두"를 끄면 아무것도 고르지 않은 상태에서 하나씩 켭니다. 선택은 폴더 경로로 기억하므로 앱을 다시 켜도 이어집니다. 데스크톱 앱 밖(터미널)에서 연 세션은 "모두"에서만 보입니다.
  - **직원 현황:** 디렉토리 목록 아래에 "직원 현황" 제목과 사람 수, "화면에 다 못 보여 준 N명", 메인별 목록.
  - **휴게 공간:** 2인용 소파 둘을 띄워 놓고(사이에 큰 화분), 그 오른쪽에 큰 화분, 이어서 별도 러그를 깐 안마 구역에 안마 의자 둘. 커피 카운터(책상)는 없앴습니다. 소파 자리 4곳, 안마 의자 2곳(`ChoreographerConfig.massageChairs`). 책장은 x 490으로 옮기고, 그만큼 최소 폭이 1130이 되었습니다(기본 사무실 영역 1140에서는 창문 자리가 없어 그리지 않음).
- **M5(1) 셋째 수정 (2026-11-08, 맥 화면 확인 뒤 사용자 요청):**
  - **디렉토리 드롭다운:** 체크 목록 대신 드롭다운으로 "모두" 또는 디렉토리 **하나**만 고릅니다(`AppModel.selectFolder`). 항목은 "claude-office · 메인 2 · 7명"처럼 지금 사무실 인원을 붙이고, 고른 디렉토리가 데스크톱 앱에서 닫혀도 "(닫힘)"으로 남겨 둡니다. 예전에 여럿 골라 둔 값은 첫 번째만 씁니다.
  - **"직원 현황" → "세션":** 디렉토리 아래 제목을 "세션"으로 바꿨습니다 (툴바 버튼은 "세션 패널").
  - **책장·왼쪽 액자 제거:** 책장을 없애 파일 읽기는 늘 자기 책상에서 책을 펴 읽습니다(`Spot.bookshelf`, 연속 읽기 판단 제거). 왼쪽 액자도 없애고 벽시계를 뒷벽 맨 왼쪽으로 옮겼습니다. 시계와 화이트보드 사이 가운데에 가로로 긴 **녹색 정원 그림 액자**(언덕·나무·꽃·오솔길, 최대 폭 460, `OfficeLayout.gardenFrame`)를 걸고, 그 자리에 있던 창문은 뺐습니다.
  - **휴게 공간:** 소파 구역(3인용 소파 둘, 사이 36pt) → 빈 공간 → 안마 구역(안마 의자 둘, 사이 44pt). 큰 화분은 뺐습니다. 소파 자리 6곳.
  - **프린터:** 정수기 오른쪽의 컵·간식 선반을 받침장 위 프린터로 바꿨습니다.
  - **행 간격:** 최소 130 → 150(다섯째 수정에서 140). 화면이 높으면 3행이 아래 빈 공간까지 고르게 쓰도록 `OfficeLayout.rowSpacing(height:)` = (높이 − 36 − 첫 행 y) / 2로 벌립니다. 행이 하나여도 같은 간격 기준이라 행이 늘 때 위 행이 움직이지 않고, 창 높이가 바뀌면 직원도 행과 함께 옮겨집니다.
  - **뒷벽 다시 배치 (넷째 수정):** 순서를 정원 그림 액자(왼쪽, 최대 폭 380, 소파 위) → 벽시계(액자와 화이트보드 사이 가운데) → 화이트보드로 바꿨습니다. 액자와 화이트보드는 윗변 y 22로 올려 안마 의자 등판과 넉넉히 띄우고, 액자가 안마 의자 위로 넘어가지 않게 했습니다. 화이트보드와 출입문 사이는 72pt(이전 34). "입구"와 "탕비 코너" 라벨은 없앴습니다. 최소 폭 1100.
  - **둘레 여백:** 사무실 둘레 위·아래·왼쪽·오른쪽에 20pt 여백(`OfficeLayout.padding`)을 두고 여백에는 벽·바닥만 이어 그립니다(앱의 `OfficeScene.fitWorld`, SVG 스냅숏 모두). 사무실 크기는 여백 안쪽 크기를 따릅니다. 창 기본 크기는 1440×800, 사무실 최소 높이는 682(+ 여백 40)입니다.
  - **시계와 액자 (다섯째 수정):** 시계를 화이트보드 바로 왼쪽(사이 30pt)으로 붙이고, 정원 액자는 왼쪽에서 시계 앞 40pt까지 가로로 넓혔습니다(기본 사무실에서 약 480pt). 액자는 위로 올려 둔 덕분에 안마 의자 등판과 30pt 넘게 떨어져 있습니다.
  - **문과 냉장고 사이:** 출입문과 냉장고 사이를 16pt 넓혔습니다(`doorToPantry` 140). 최소 폭은 1116.
  - **첫 행 내리기 (다섯째 수정):** 첫 행이 소파와 너무 붙어 있어 책상 줄 y를 342 → 366으로 내렸습니다. 행 간격 최솟값은 150 → 140으로 조금 줄였고, 기본 사무실(1140×708)에서 행 간격은 165 → 153입니다.
- **효과음:** 숨긴 사람의 소리는 무대에 오지 않지만, 전역 효과음(승인 요청 노크, 입력 대기, 응답 완료)은 그대로 울립니다.
- 시나리오: `Scenarios/floor.jsonl`(메인 4명, 서브 12명이 넘쳐 +2, 가운데 서브 퇴근 후 숨었던 서브가 들어옴, 메인3의 행이 숨었다가 퇴근). `office-sim snapshot … --size 1400x648`로 창 크기를 바꿔 찍을 수 있습니다 ([장면 예시](m5/)). `office-sim replay`로 앱에 보내면 데스크톱 정보(힌트)는 붙지 않아 모든 세션이 메인으로 보입니다.

### 6.11 M6(4) 구현 메모 (답변 필요·확인 안 함, 2026-11-09)

응답을 끝낸 세션도 몇 분 뒤 소파·안마 의자로 가거나 잠들어 그냥 쉬는 세션과 구별되지 않던 것을 고쳤습니다. 검토한 대안 넷(머리 위 배지 / 자리에서 기다리기 + 노트북 화면 / 명패 색 / 혼합) 중 사용자가 **혼합**을 골랐습니다.

- **표시 (`SessionCue`, `Agent.cue`):** 세션 직원(메인·서브 세션)이 응답을 끝내고 쉬는 중일 때만. 서브에이전트(보고하고 퇴근)와 응답 중·정리 중에는 없음. 둘 다면 답변 필요.
  - **답변 필요 `reply`**: 쉬러 가지 않고 자기 책상에서 깨어 기다림(쉼 단계를 세지 않음), 처음에 갸웃 한 번, 머리 왼쪽 위 파란 말풍선 "?". 이미 쉬러 가 있었으면(데스크톱 앱 요약이 늦게 옴, 앱을 켤 때 앉힘) 책상으로 돌아옴. **새 요청(답함)을 보내거나 그 응답을 보면**(사무실·미니에서 캐릭터를 누름, 데스크톱 앱에서 그 세션을 봄) 풀리고, 풀리면 쉼 단계로 돌아감(2026-12-01, 예전에는 답해야만 풀려 몇 시간씩 남음). 응답이 끝날 때 그 세션을 보고 있었으면 처음부터 붙지 않음.
  - **확인 안 함 `unread`**: 쉼 단계(소파 → 안마 의자 → 잠)는 그대로, 머리 왼쪽 위 ✉ 배지(흰 원 + 편지 + 파란 점). 그 세션을 보면 풀림.
  - 승인 대기 "!"(주황 원 + 외침 풍선 + 손 들기 + 노크)는 응답 **도중** 막힌 것이라 그대로이고, 배지와 한 사람에게 동시에 붙지 않습니다. 질문(AskUserQuestion)·계획 승인(ExitPlanMode) 도중도 "!"입니다.
- **판정 (`OfficeState.cue(for:)`)**: `Part.completedAt`(Stop)이 있고 응답 중이 아니면 → 그 응답을 아직 안 봤으면(`Part.seenAt < completedAt`) `Part.replyRequested`면 답변 필요, 아니면 확인 안 함. 봤으면 둘 다 없음. 바뀌면 `Beat.cueChanged`, 연출은 `Directive.badge`.
  - `replyRequested`: Stop의 `last_assistant_message` 마지막 문단이 물음표로 끝나거나 결정을 바라는 말("골라 주세요", "정해 주세요", "할까요", "Should I …")이 있으면 (`ReplyRequest.asksUser`). "확인해 주세요"는 넣지 않습니다(응답 끝에 흔한 화면 확인 부탁). 답을 기다리지 않는 맺음말도 뺍니다(2026-12-01, 글에 질문이 없는데 "?"가 뜸): 조건이 붙은 "알려 주세요"·"말씀해 주세요"·"let me know"("문제가 있으면 알려 주세요", "Let me know if you'd like …"), 인사처럼 묻는 마지막 문장("더 궁금한 점 있으신가요?", "Anything else?"). 조건 없는 부탁("어느 쪽이 좋은지 알려 주세요")과 맺음말 뒤의 진짜 질문은 그대로 답변 필요입니다. 데스크톱 세션은 **데스크톱 앱의 응답 요약**(`postTurnSummary`가 마지막 응답 `lastAssistantUuid`에 대한 것이고 `status_category == "blocked"` + `needs_action`)이 오면 그 판정을 따릅니다(맞으면 true, 다른 범주면 false). 응답 중에는 지난 응답의 요약이라 따르지 않습니다.
  - `seenAt`(본 때): 데스크톱 정보 파일의 `lastFocusedAt`(그 세션으로 옮겨 온 때), **데스크톱 앱이 맨 앞일 때 가장 최근에 연 세션**은 지금 보는 것으로 쳐서 5초마다 지금 시각(그 세션의 응답이 끝나는 순간에도 본 것으로), 새 요청을 보낸 때, 사무실·미니에서 그 캐릭터를 누르거나 더블클릭한 때(`OfficeEngine.acknowledge`). 터미널(CLI) 세션은 앞의 둘이 없어 새 요청·클릭으로만 풀립니다.
  - 데스크톱 정보 파일에 읽음 필드는 없습니다. 데스크톱 앱 사이드바의 안 읽음 점은 Local Storage(`epitaxy-unread-v1` → `unreadIds`)에 있지만 문서 없는 내부 키이고 LevelDB를 직접 읽어야 해서 쓰지 않았습니다. 대신 `lastFocusedAt` < `lastTurnEdgeAt` 비교가 실제 파일에서 그 목록과 맞았습니다(2026-11-09 확인). `lastTurnEdgeAt`은 응답 시작·끝 모두에서 바뀌고, 앱을 켤 때 조용히 앉히는 세션은 이것을 응답 끝으로 씁니다.
- **배지 그리기 (`Overlay` 4번, `OverlayArt.badge`)**: 발 위치에서 (−25, −86), 상태 칩이 떠 있으면 (−30, −68). 통통 튀지 않고 나타날 때 0.2초만 커져서 쉬는 장면의 그리기 빈도(§8.3: 6·3fps)를 올리지 않습니다(`RenderPacer`는 나타나는 0.3초만 빠름).
- **함께 바뀐 화면**: 직원 현황·메뉴 상태 칩 "답변 필요"(파랑)·"새 응답", 현황 줄 행 순서 승인 대기 > 답변 필요(파란 형광펜) > 일하는 중 > 새 응답 > 쉬는 중, 미니(§10.1)는 "!" → "?" → 확인 안 함 → 최근 요청 순이고 10분 제한·미니 전용 확인 목록(`miniAcknowledged`)은 없앰.
- 서브 세션도 같은 규칙입니다(사이드바와 같이 그 세션을 열어야 확인됨). 사이드 세션 보고가 부모 세션으로 전달되어도 확인으로 치지 않습니다.
- 테스트: `SessionCueTests`(질문 판정, 상태, 연출, 데스크톱 정보, 현황 줄), `DesktopResidentTests`(본 때·요약 읽기), `CueBadgeTests`.
- **알림 (M6(4c)):** 답변 필요가 되면 응답마다 한 번 "메인1 답변 대기" 알림(기본 켬, 보고 있는 세션이면 생략, 답하면 지움). 자세한 규칙은 §10 알림. `make notify-demo`의 둘째 응답이 질문으로 끝납니다. 테스트 `NotificationPlannerTests`.

---

## 7. 말풍선과 대화 시스템

### 7.1 말풍선 종류

| 종류 | 모양 | 용도 |
|---|---|---|
| 말 (speech) | 둥근 사각형 + 꼬리 | 대화, 인사, 보고 |
| 생각 (thought) | 구름 + 작은 동그라미 꼬리 | 생각 중, 기다리는 중 |
| 외침 (shout) | 버터색 배경 + 굵은 테두리 + 터지는 선 (❗는 머리 위 아이콘 하나만, M5(9a)에서 풍선의 ❗ 배지를 없앰) | **권한 승인 대기**, 중요 알림 |
| 속삭임 (whisper) | 작고 옅은 점선 테두리 | 휴게실 잡담 |
| 상태 칩 (status pill) | 머리 위 작은 알약 | 현재 툴과 대상 ("Edit · auth.ts") |

### 7.2 표시 규칙

- 캐릭터당 말풍선은 동시에 1개, 상태 칩은 별도 1개까지입니다.
- 표시 시간: `1.8초 + 글자당 60ms`, 최대 6초. 외침 풍선은 상황이 해결될 때까지 유지합니다.
- 길이: 최대 32자까지 보여주고 나머지는 `…`로 줄입니다. 마우스를 올리면 전체를 보여줍니다. 창 종류가 아니라 실제 표시 배율로 정하며(M4, `OverlayTier`: 0.8 미만 18자, 0.5 미만 외침 풍선 10자), 사무실 창과 미니 사무실은 모두 배율 1이라 보통 32자입니다(M5(4)).
- 겹침 방지: 가까운 말풍선끼리 겹치면 위쪽으로 쌓고, 화면 가장자리에서는 꼬리 방향을 바꿉니다.
- **상태 칩 (개선 8, 2026-11-11):** 칩은 제 머리 위 자기 몫의 가로 자리에 맞춰 줄입니다(말줄임, 최대 28자는 그대로). 몫은 머리 높이가 비슷한(칩 높이 + 간격 안) 옆 사람까지 거리의 절반 − 1.5pt로, 칩이 없는 사람도 셉니다(그 사람의 Zz·배지 자리를 덮지 않고, 옆 칩이 생기고 없어져도 폭이 흔들리지 않게). 책상 간격 92면 칩 89pt("Bash · swift…"), 메인과 첫 서브 사이(110)는 그만큼 넓고, 옆 사람이 없는 쪽은 화면 끝까지라 행 끝 서브·혼자 있는 메인은 예전처럼 다 보입니다. 한쪽이 좁으면 넓은 쪽으로 옮기되 머리는 늘 칩 아래에 둡니다. 겹치면 옆으로 밀지 않고 위로 쌓습니다(옆으로 밀린 칩이 옆 사람 머리 위에 놓여 주인이 헷갈렸음). 너무 붙어 있어도 56pt는 둡니다. **마우스를 올리거나 고른 사람의 칩만** 60자까지 전체를 보여 주고, 다른 칩을 밀지 않고 맨 위에 덮습니다(`Overlay.pillRoom`, `fitPill`). 미니 띠(칸 3개)도 같은 규칙이라 긴 칩 셋이 한 줄에 들어갑니다.
- **글자 폭 어림 (개선 8):** `TextMetrics.width`는 글자를 먼저 합치고(NFC, 맥 파일 이름의 풀어 쓴 한글이 세 배로 재이던 것), 화면에 한 글자로 보이는 묶음(grapheme)마다 첫 글자 폭만 셉니다(이모지 ZWJ 잇기·변형 선택자·피부색·국기는 한 글자).
- 팀 구역당 동시에 보이는 말풍선은 최대 3개입니다. 넘치면 우선순위가 낮은 것부터 대기열에 넣습니다.

### 7.3 대화 스크립트

말풍선 문구는 `OfficeCore/Resources/dialogue.ko.json`에 템플릿으로 둡니다. 같은 상황이라도 여러 문구 중 무작위로 골라 단조롭지 않게 합니다.

```json
{
  "delegate.lead":   ["{task} 부탁해요!", "{member}님, {task} 좀 봐줄래요?", "이거 맡아줄 수 있어요?"],
  "delegate.member": ["맡겨주세요!", "네, 바로 볼게요!", "오케이~"],
  "report.member":   ["다 했어요!", "끝났습니다!", "정리해서 드릴게요"],
  "report.lead":     ["고마워요!", "역시 최고예요", "완벽해요 👍"],
  "permission":      ["{subject} 실행해도 될까요?", "이거 해도 돼요?", "승인 부탁드려요!"],
  "error":           ["어라…?", "앗, 다시 해볼게요", "이상하네…"],
  "idle.chat":       ["커피 맛있어요", "오늘 빌드 잘 되네요", "점심 뭐 먹을까요?"]
}
```

**대화 스크립트 예시 (위임)**

```
t=0.0  팀장   gesture(.beckon)   say("RouterConfig 리뷰 부탁해요!")
t=0.3  팀원   spawn(at: .door) → walk(to: 팀장 옆)
t=2.5  팀원   gesture(.nod)      say("맡겨주세요!")   express(.excited)
t=4.0  팀원   walk(to: 팀원석) → sit → pose(.reading)
```

- **말투는 모든 캐릭터가 밝고 정중한 해요체로 통일합니다** (확정). 감탄사("앗", "오!")와 짧은 문장으로 아기자기한 느낌을 냅니다. 반말, 과한 유행어, 업무와 무관한 농담은 쓰지 않습니다.
- 잡담은 휴게실에 2명 이상 있을 때만, 1분에 최대 1회 나옵니다.
- (v2) LLM으로 잡담을 생성하는 옵션을 검토합니다. 비용과 개인정보 문제로 기본값은 꺼둡니다.

### 7.4 개인정보 표시 수준

말풍선과 상태 칩에는 파일명과 명령어가 나올 수 있습니다. 회의에서 화면을 공유할 때를 생각해서 3단계로 설정할 수 있게 합니다.

| 수준 | 예시 |
|---|---|
| 상세 (기본) | "Edit · RouterConfig.java", "`npm test` 실행해도 될까요?" |
| 요약 | "파일 편집 중", "명령 실행해도 될까요?" |
| 비공개 | 아이콘과 표정만 표시 |

- 프롬프트 내용(`UserPromptSubmit.prompt`)은 어떤 수준에서도 말풍선에 표시하지 않습니다.
- 명령어에 들어 있는 토큰, 비밀번호처럼 보이는 문자열(`--password`, `token=`, 긴 hex/base64)은 상세 수준에서도 가립니다.

---

## 8. 사무실 화면 (SpriteKit)

### 8.1 시점과 맵

- **3/4 탑다운 정면 시점**을 씁니다. 캐릭터는 항상 화면 쪽을 보고 앉도록 책상을 배치해서 **표정이 늘 보이게** 합니다.
- 사무실은 **배율 1**로 그리고, 맵 크기가 사무실 영역(창 크기 − 직원 현황 패널) 크기를 그대로 따릅니다 (둘레 여백 20pt 안쪽, 최소 1116×682, M5(1)). 길찾기 격자는 16pt입니다.
- 사무실은 **메인 하나 = 행 하나**입니다 (§5.1). 위쪽 뒷벽 앞에 공용 공간을 모으고, 아래에 행을 위에서부터 최대 3개 놓습니다. 화면에 들어가지 않는 행·서브는 그리지 않고 행 끝에 "+N"을 답니다 (§6.10).

```
┌──────────────────────────────────────────────────────────────────────────────────────┐
│ [──────── 정원 그림 액자 ────────]  시계 [화이트보드]       [출입문]  [냉장고][정수기][프린터] │ ← 뒷벽
│ [3인용 소파]  [3인용 소파]    (빈 공간)    [안마의자]  [안마의자]          (탕비 코너)     │ ← 공용 공간 (위쪽)
├──────────────────────────────────────────────────────────────────────────────────────┤
│ ★메인1   서브1  서브2  서브3  서브4  서브5  서브6  서브7  서브8  서브9  서브10  +2    │ ← 행 1 (한 행 최대 11명)
│ (폴더)                                                                               │
│ ★메인2   서브1  서브2  서브3                                                         │ ← 행 2
│ ★메인3   서브                                                                        │ ← 행 3 (최대 3행)
└──────────────────────────────────────────────────────────────────────────────────────┘
   둘레 여백 20pt 안쪽의 기본 사무실 1140×708 (창 1440×800). 메인이 늘면 다음 행, 서브가 오면 오른쪽 끝에 책상.
   첫 행 책상 줄 y 366, 행 간격은 최소 140이고 창이 높으면 3행이 아래 빈 공간까지 고르게 벌어짐
```

| 구역 | 연결 활동 |
|---|---|
| 행의 가장 왼쪽 책상 | 메인 자리 (★ 명패, 화분, 아래에 폴더 이름 표지). 위임·보고 때 서브가 부른 사람의 책상 뒤 통로 옆에 섬 |
| 행의 오른쪽 책상들 | 서브 자리 (사람 수만큼, 명패 "서브N"). 기본 업무, 파일 읽기, 오래 걸리는 셸 명령(⏳, 모니터 진행 표시), 웹 검색 |
| 화이트보드 | 계획 수립 (TodoWrite) |
| 휴게 공간 (위쪽 왼쪽: 3인용 소파 둘 · 빈 공간 · 안마 의자 둘) | 대기(60초 소파, 3분 안마 의자, 10분 잠), 잡담 |
| 탕비 코너 (냉장고·정수기·프린터, 오른쪽 벽) | 쉬러 가는 길에 음료, 퇴근 전에 물 한 잔 |
| 출입문 | 출근, 퇴근, 화면에 자리가 나서 다시 보이는 사람 |

- 행마다 메인 색 러그를 사람 수만큼 깔고, 책상 앞에 직함 명패를 답니다.
- 길찾기는 직접 구현한 A\*(16pt 격자)를 씁니다. 책상과 소파·큰 화분·안마 의자는 통과할 수 없고, 행과 행 사이는 행 끝을 돌아 지나갑니다.
- **배치 숫자는 `OfficeLayout`에서만 정의합니다 (개선 11).** 벽과 바닥의 경계(`wallBottom` 160), 책상 발자국(`deskWidth`·`deskTop`·`deskBottom`, 장애물은 `deskFootprint`), 행 띠(`rowAbove`·`rowBelow`), 소파 앉는 자리(`sofaSeatOffsets`·`sofaSeatY`), 화이트보드·출입문·탕비 코너 폭을 그림(`OfficeArt`)과 미니 사무실이 읽어 가고, 머리 위 그림(`Overlay`)은 `CharacterArt.crown`(머리 꼭대기)을 기준으로 놓습니다. 책상 뒤 접근 지점(발 위치에서 46pt 위)은 첫 행에서 길찾기 칸 가운데가 책상 장애물(둘레 여유 4pt)보다 1pt 위라 숫자를 바꾸면 길이 막힐 수 있습니다: 접근 지점이 가구 밖이고 걸을 수 있는 칸임을 테스트(`approachesAreWalkable`·`deskApproachMargin`)가 지킵니다.

### 8.2 시간대와 다크 모드 (밤 조명, M6(6), 2026-11-09)

검토한 시안 셋(저녁 조명 / 전체를 어둡게 / 빈자리 소등) 중 사용자가 **저녁 조명(A)**을 골랐습니다. 아침·노을 같은 중간 단계는 두지 않습니다(바뀌는 순간에만 다시 굽기 위해).

- **켜지는 기준 (`LightingMode`, 설정 → 일반 "사무실 조명", 키 `office.lighting`):** 시스템 모양 따라(기본) / 해 질 녘~새벽(19시~7시 고정, 위치 정보 없음) / 항상 낮 / 항상 밤. 기본이 시스템인 까닭: 사무실 창의 직원 패널·현황 줄이 이미 시스템 모양을 따르고, macOS "자동" 모양이면 위치 기반 해 질 녘에 저절로 바뀝니다. 판정은 `AppModel.refreshLighting`이 0.25초 tick마다 시스템 모양(`NSApp.effectiveAppearance`)과 시각을 읽어 합니다(타이머를 따로 두지 않아 잠자기·시계 변경 뒤에도 맞음). 바뀐 순간에만 장면에 알립니다.
- **그림 (`Lighting`, `NightPalette`, OfficeStage):** 벽·바닥·가구만 밤 팔레트로 칠합니다. 넓은 면(벽 #3E4468, 바닥 #5B4F63, 러그, 창·출입문 하늘)은 손으로 고른 색, 그 밖의 가구 색(그림 데이터에 직접 쓴 색 포함)은 밤 톤 #232846과 45% 섞고, 명패는 밝게(#EFE7DA), 폴더 표지(행 색 칩)는 행 색을 낮 색 그대로 남겨 이름이 읽히게(테두리·글자만 밤 잉크), 화면 불빛은 그대로 둡니다. **직원·말풍선·칩·배지는 낮 색 그대로**(실내 조명 아래). 창밖은 남색 하늘·별(고정 배치, 반짝이지 않음)·초승달·어두운 언덕·먼 마을 불빛(`OfficeArt.nightWindow`), 소파 사이에 켜진 스탠드와 휴게 공간의 은은한 불빛.
- **사람 있는 책상만 불이 켜짐:** 그 책상 자리에 걷지 않고 있는 직원이 있으면(`OfficeArt.litDesks`) 따뜻한 스탠드 빛 웅덩이와 노트북 화면의 푸른 빛(`deskLight`). 불빛은 반투명 타원을 겹친 것(렌더러에 그라데이션이 없어도 됨)이고, 바닥 위·가구 아래에 그립니다.
- **대비 보완 두 가지:** 밤에는 발밑 그림자(잉크 16%)를 옅은 빛 웅덩이(#FFE3A3)로 바꿔 짙은 피부·머리 직원이 어두운 바닥에 묻히지 않게 하고(`CharacterArt.shadow(_:)`), 잉크색 상태 칩에 흰 30% 테두리 1pt를 답니다(`OverlayArt.pill(…, lighting:)`, `OverlayOptions.lighting`). 대비(WCAG): 밝은 피부 대 바닥 1.0 → 5.9, 흰 말풍선 7.7.
- **밤 이모트 (개선 8, 2026-11-11):** 잉크색 선·글자만으로 된 머리 위 아이콘(♪·Zz·전구 빛줄기)과 외침 풍선 바깥의 터지는 선은 밤 벽·바닥 위에서 대비가 1.3~1.6:1이라 묻혔습니다. 밤에는 이것들을 고른 직원 테와 같은 따뜻한 흰색 #FFF3D0(`CharacterArt.nightOutlineEdge`)으로 칠합니다(`OverlayArt.emote(_:lighting:)`, `bubble(…, lighting:)`, `strokeInk`). 색을 채운 도형(전구 알·"!" 원·땀방울·반짝이·⏳)은 그대로. 조명은 `OverlayOptions.lighting`으로 넘어가 SVG와 앱(`OverlayNode`)이 같은 도형을 그리고, 굽기 캐시는 도형이 키라 낮·밤 텍스처를 저절로 구분합니다.
- **미니 사무실:** 같은 조명(휴게 공간이 없어 스탠드 없음). 평소 머리줄은 paper 대신 밤 남색 #33365A + 밝은 글자, 승인 대기 노랑·답변 필요 파랑·새 응답 초록은 그대로입니다.
- **굽기 캐시와 전환:** 밤 변환은 그림 데이터 단계에서 `.swatch`를 `.color(밤색)`으로 바꿔 두므로(`ArtShape.lit`) `ShapeBaker`의 키(도형)가 낮·밤을 저절로 구분합니다. 장면은 `FurnitureKey.lighting`이 바뀌는 순간 가구를 한 번 다시 굽고, 책상 불빛은 책상마다 작은 노드(캐시 텍스처)로 두어 자리가 바뀔 때 그 노드들만 바꿉니다(바닥을 다시 굽지 않음). 바뀌는 순간 보이는 장면은 지금 화면을 한 장 찍어(`SKView.texture(from:crop:)`) 위에 덮고 0.6초 동안 지웁니다(`OfficeScene.setLighting`). 그동안만 "자리 잡는 중"으로 30fps, 끝나면 원래 빈도로 돌아갑니다. 계속 움직이는 효과는 없습니다.
- **성능 (2026-11-09, 밤, 격리 실행):** (a) 미니만 보이는 대기 0.96%(M6(1) 1.35%), (b) 사무실 창 대기 1.32%(M6(1) 1.6%). 늘지 않았습니다.
- **스냅숏:** `office-sim snapshot … --night` (사무실·`--mini` 모두). 테스트: `Tests/OfficeStageTests/LightingTests.swift`, `SettingsTests`의 "사무실 조명 설정".

### 8.3 성능 목표

| 항목 | 목표 |
|---|---|
| 프레임 | 30fps (`preferredFramesPerSecond = 30`), 변화가 없으면 렌더링 일시 정지 |
| CPU 대기 | 창이 안 보이면(메뉴바만·최소화·가려짐) 1% 미만, 미니나 사무실 창이 **보이면** 2% 미만 |
| CPU 활동 | 보통의 일하는 중(타이핑 위주) 5% 미만, 걷기가 계속 섞인 바쁜 상황 10% 미만 |
| 메모리 | 1배율 화면 150MB 미만, 2배율 화면 200MB 미만 (개선 10: 2배율은 화면이 잠긴 상태에서 사무실 창 실측 117MB + 그림판 2장 계산 27MB + 여유. 보이는 상태는 다시 재야 함) |
| 지연 | 훅 발생부터 화면 반영까지 300ms 미만 |
| 가려짐 | 창이 가려지거나 최소화되면 씬을 일시 정지 (`occlusionState`) |

**구현 메모 (M6(1), 2026-11-09)**

측정 도구: `make perf CASE=a DURATION=60`(= `scripts/perf.sh`, `top -l` 1초 표본으로 CPU 평균·최대, 메모리, 깨움/초, `footprint`의 phys_footprint, 결과는 `build/perf/results.md`에 쌓임). 창 조작은 `scripts/perf-window.sh`(open·close·mini·mini-off·minimize·restore, 손쉬운 사용), 다른 세션의 훅이 섞이지 않게 `scripts/perf-launch.sh isolated`(엔드포인트 파일을 `build/perf/endpoint`로 바꾸고 앱 안 계측을 켬. 끝나면 `normal`), 설치된 앱을 끄지 않고 새 빌드를 나란히 재려면 `side-prepare`·`side`·`side-stop`과 `PERF_PID`(개선 10, 번들 ID를 나눈 복사본이라 설정·알림이 섞이지 않음), 바쁜 부하는 `scripts/perf-busy.sh`(위임 시나리오 앞 60초를 2배속으로 되풀이). 앱 안 계측(`PerfProbe`, 기본 꺼짐: `defaults write com.engyjoon.claudeoffice debug.perfProbe -bool true` 또는 `CLAUDE_OFFICE_PERF=1`)은 10초마다 `~/Library/Logs/Claude Office/perf.log`에 프로세스 CPU, 씬별 실제 갱신 빈도와 빈도 단계 비율, 모델 타이머 Hz, 훅→무대·훅→화면 지연 백분위, 텍스처 수를 남기고, `perf.sh`가 훅이 없던 "조용한 구간"만 따로 평균 냅니다.

측정 환경: Apple M4 Mac mini, 주 화면 2560×1440 1배율(QHD) + 1920×1080. 데스크톱 앱에 열린 세션들이 쉬는 중으로 앉아 있는 상태. 수정 전은 b439e70 빌드(격리 기능이 없어 실제 훅이 들어옴. 그때는 늘 30fps라 CPU는 훅과 거의 무관).

| 상황 | CPU 전 → 후 (평균 %) | 메모리 phys_footprint 전 → 후 (MB) | 후: 실제 갱신 빈도 |
|---|---|---|---|
| (a) 사무실 창 닫힘 + 미니, 쉬는 중 | 16.9 → **1.35** (잠잠함 구간 1.1, 깨움/초 58 → 5) | 87 → 86 | 미니 3~6fps |
| (b) 사무실 창 열림, 쉬는 중 | 43.9 → **1.6** (깨움/초 91 → 3) | 154 → **138** | 사무실 3fps (잠잠함) |
| (c) 사무실 창 열림, 바쁨 (2배속 위임 반복) | 51.2 → **8.4** | 157 → 156 | 30fps(걷기) 약 60% · 10fps(타이핑) 약 40% |
| (c') 일하는 중 (타이핑만, 부하 끝난 뒤) | — → **4.1** | 148 | 10fps |
| (d) 사무실 창 최소화 | 50.9 → **0.41** | 156 → 83 | 0 (멈춤) |
| (d) 다른 창에 완전히 가려짐 | 51.4 → **0.31** | 156 → 83 | 0 (멈춤) |
| (e) 메뉴바만 | 19.9 → **0.42** (깨움/초 59 → 2) | 88 → **27** | 0 |

- 지연(훅 서버가 요청을 다 받은 때 → 그 뒤 처음 그리는 장): 바쁜 부하에서 p50 8~41ms, p95 최대 80ms. 훅 → 무대 적용은 p95 10ms 이하. 목표 300ms 안.
- fps: 빠른 움직임 30fps(실측 29.6~30), 타이핑 10, 쉬는 중 6, 20초 넘게 조용하면 3, 안 보이면 0. "변화가 없으면 멈춤"은 안 보일 때 완전히 멈추고, 보일 때는 쉬는 사람의 숨쉬기 때문에 3fps까지만 내림(아래 판단).

원인과 고친 것 (뜨거운 곳은 `sample`로 찾음):
1. **SKShapeNode**: 가구·캐릭터·말풍선 도형 수천 개를 매 프레임 다시 테셀레이션하고 경계 상자를 구하려고 선 경로를 다시 만듦(사무실 창 열림 40%의 대부분). → `ShapeBaker`가 도형 묶음을 CoreGraphics로 비트맵 한 장에 구워 `SKSpriteNode`로 그림(채우기 even-odd, 둥근 이음·끝, 투명도는 덩어리로). 같은 도형·색·배율이면 캐시(개선 10: 장 수 400·픽셀 합 8Mi(2배율 RGBA 32MiB) 상한에서 가장 오래 안 쓴 것부터 버림. 예전에는 300장에서 통째로 비움. 버리는 규칙은 `OfficeStage`의 `TextureCacheLedger`). 깊이가 같은 가구 층(한 행의 책상들 등)은 한 장으로 합치고, 화면에 보이는 영역만 굽고, 큰 층(바닥·벽, 100만 픽셀 넘음)은 캐시하지 않음. 처음에는 큰 층을 화면 밖 SKView로(GPU) 구웠으나, 개선 10 실측(2배율)에서 그 렌더러 몫이 약 113MB 잡혀 내려가지 않아 모두 CoreGraphics로 굽고(CPU 사본은 남지 않음), 반투명 도형의 투명도 층은 도형 경계로 잘라 밤 바탕 굽기를 수십 ms 안으로 둠. 뷰에 붙지 않은 장면은 굽지 않음(처음 보일 때 구움). 배율은 장면이 놓인 창의 `backingScaleFactor`(개선 10, 예전에는 연결된 화면 중 가장 높은 배율이라 1배율 화면의 창도 2배로 구워 텍스처가 4배였음). 창이 다른 배율의 화면으로 옮겨지거나 해상도·화면 구성이 바뀌면 다음 장에서 가구·캐릭터·말풍선을 새 배율로 다시 굽고, 어느 장면도 쓰지 않게 된 배율의 텍스처는 캐시에서 버림. 층(바탕·가구·캐릭터·말풍선)마다 굽는 배율을 따로 정하는 자리(`BakeScalePolicy`)가 있지만 기본은 모두 화면 배율이고, 측정할 때만 환경 변수 `CLAUDE_OFFICE_BAKE_SCALE`(예: `background=1`)로 바꿈. 움직이는 가구(안마 롤러·모니터 진행 막대)는 1/15초·0.25pt 단위로 맞춰 주기마다 같은 텍스처를 다시 씀(안 그러면 부동소수점 오차로 매번 새 텍스처 → 메모리 증가).
2. **안 보이는 SKView가 계속 그림**: 숨긴 미니·닫힌 사무실 창, 장면을 뗀 SKView(`dismantleNSView`의 `presentScene(nil)`), 굽기용 화면 밖 SKView까지 모두 디스플레이 링크가 vsync(120Hz)마다 메인 스레드를 깨움(메뉴바만일 때 22%). → 안 보이면 `isPaused`. 뗀 뷰·창에서 떨어진 뷰·화면 밖 뷰도 멈춤. 가려짐·최소화·다른 Space·꺼진 디스플레이는 `occlusionState`로 판단하고 알림(`didChangeOcclusionState`·`didMiniaturize`)에 바로 반응.
3. **빈도 단계** (`RenderPacer`, 순수 함수·테스트): 안 보임 0 / 잠잠함 3fps / 쉬는 중 6fps / 일하는 중(타이핑·손 들기만) 10fps / 빠른 움직임(걷기·제스처·말풍선 톡·종이비행기)·훅 직후 0.5초 30fps. `preferredFramesPerSecond`만 낮추면 디스플레이 링크가 그대로 120Hz로 돌아 CPU가 줄지 않아서(12fps → 6fps에도 2.6% 그대로), 30fps 아래 단계는 SKView를 멈춰 두고 모델 타이머가 한 장씩 풀어 그림(`renderOneFrame`, 그린 뒤 `didFinishUpdate`에서 다시 멈춤). 멈춘 뷰를 풀었는데 그리지 않는 경우(창을 처음 열 때 재현, M5(4)의 멈춤과 같은 증상)는 껐다 켜서 되살림.
4. **모델 타이머**: 늘 30Hz였던 것을 보이는 장면의 빈도에 맞춤(안 보이면 4Hz). 느려도 무대 시간은 0.1초 조각으로 실제 시간대로 흘림.
   엔진이 바뀐 뒤의 처리(지시를 무대에 → 알림 → 직원 목록 → 미니 초점 → 고른 사람 정리 → 현황 줄)는 `AppModel.commit` 하나이고(개선 11), 0.25초 tick에서는 엔진이 상태를 바꿨을 때만(`OfficeEngine.tickChanges`: 출근 중 → 쉬는 중, 정리 중 시간 초과, 오래 조용한 턴 닫기) 부릅니다. 연출만 흘러가는 tick(쉬러 가기, ⏳)은 지시를 무대에 넘기고 미니 초점만 봅니다. 훅 본문은 전달 큐에서 한 번만 파싱해 메인 스레드에는 결과만 옵니다.
5. **SwiftUI 시계**: 현황 줄·미니 머리줄·인스펙터·세션 패널의 `TimelineView(.periodic)`가 닫히거나 가려진 창에서도 1초마다 창 전체를 다시 배치함. → 글자가 실제로 바뀌는 순간에만 다시 그리는 일정(`StatusLine.nextChange`: 1분 안쪽 1초, 그 뒤 1분, 쉬는 중은 잠드는 순간)과, 창이 안 보이면 멈춤(`liveClock`). 경과 시간 글자와 그 일정은 코어 `ElapsedText` 한 벌입니다(개선 9): 지속 "12초째"→"3분째"→"1시간 5분째"→"3일 2시간째", 지난 "방금"→"12초 전"→"3분 전"→"2시간 전"→"3일 전"; 메뉴·세션 패널·미니 머리줄처럼 30초·1분마다 갱신하는 곳은 `showSeconds: false`(1분 미만 생략/"방금"). 설정 창의 1초 시계는 키 창일 때만 갱신합니다.
6. **데스크톱 세션 파일**: 5초마다 30개·1.1MB를 모두 다시 파싱 → 수정 시각·크기가 같으면 이전 결과를 씀.
7. 사무실 SKView 그림판(drawable) 3장 → 2장. 30초 넘게 안 보이는 장면의 가구 텍스처는 놓음(다시 보이면 다시 구움). 효과음 엔진은 이미 마지막 소리 2초 뒤 멈추고 있어 그대로. 메뉴바 아이콘은 상태가 바뀔 때만 다시 그려 문제 없음.

쉬는 캐릭터 판단: 쉬는 사람도 숨쉬기(2.8초 주기, 1.3pt)·깜빡임·Zz 통통·졸며 고개 끄덕으로 계속 조금씩 움직여서, 완전히 멈추면 화면이 죽어 보입니다. SpriteKit은 장면 크기와 상관없이 한 장에 약 1.5~3ms(메인 스레드 + Metal·디스플레이 링크)를 써서 초당 장 수가 대기 CPU를 거의 정합니다. 그래서 쉬는 중에는 6fps(숨쉬기가 한 장에 최대 0.25pt라 30fps와 구별 안 됨), 20초 넘게 아무 일이 없으면 3fps(숨쉬기 한 장에 최대 0.5pt, Zz는 조금 뚝뚝)로 낮추고, 3fps에서는 0.14초 깜빡임이 대부분 빠지므로 깜빡임을 0.34초로 늘림(쉬는 사람이 천천히 깜빡임). 타이핑 손은 10fps에서 한 주기(0.29초)에 3장이라 고르게 흔들리지 않고 잘게 떨림.

목표 대비 (2026-11-09 사용자 결정으로 목표를 위 표처럼 조정. 처음 목표는 "대기 1% 미만, 활동 5% 미만, M1 맥북 기준"):
- CPU 대기: 아무 창도 안 보이면(d·e) 0.3~0.4%로 1% 미만 충족. 미니나 사무실 창이 **보이는** 대기는 1.1~1.6%로 2% 미만 충족. 그리는 장 수를 더 줄이면(2fps 이하) 숨쉬기가 눈에 띄게 끊겨서 1%를 목표로 두지 않음. 측정은 M4 Mac mini이고, M1에서는 다시 재 보지 않음.
- CPU 활동: 타이핑만인 보통의 일하는 중은 4.1%로 5% 미만 충족. 걷기가 계속 섞인 바쁜 부하(2배속 시나리오)는 8.4%로 10% 미만 충족. 걷기는 30fps 유지(낮추면 한 장에 몇 pt씩 뜀).
- 메모리 150MB: 이 화면(1배율)에서 최대 156MB(바쁜 부하 중 말풍선 텍스처), 쉬는 중 138MB. 큰 몫은 GPU(그림판 2장 + 바닥·벽 텍스처 + 작은 텍스처들, 약 80MB). **레티나(2배율) 화면이면 그림판·텍스처가 4배라 넘을 가능성이 큼.** 레티나 측정은 2026-11-09 사용자 결정으로 미룸(지금 쓰는 모니터가 모두 1배율). 필요해지면 레티나에서 재고, 넘으면 목표를 "1배율 150MB / 2배율 220MB"로 나누거나 바닥 텍스처를 1배율로 굽는 방안을 검토.
- 레티나 실측 (개선 10, 2026-11-12, M3 + 5K 2배율, 화면이 잠겨 장면은 그려지지 않은 상태): 고치기 전 메뉴바만 196MB·미니 205MB·사무실 창 299MB(그래픽 243MB)의 큰 몫은 텍스처가 아니라 큰 층을 GPU로 굽던 화면 밖 SKView와, 보이지 않는 장면이 켤 때 구운 바탕이었음. 고친 뒤 메뉴바만 19MB·미니 31MB·사무실 창 105~117MB, 8분 반복 부하에도 그대로. 바탕 1배율 굽기는 이제 줄이는 효과가 없어 켜지 않음. 목표는 "1배율 150MB / 2배율 200MB". 보이는 상태와 몇 시간 뒤 값은 다시 재야 함(개선 목록 10번).
- 화면이 켜진 상태 실측 (2026-11-16, 같은 맥, 실제 세션 12개·직원 26명, 새로 켠 앱): 미니만 86MB(그리는 뷰가 하나라도 있으면 unmapped graphics 약 50MB가 잡힘), 사무실 창이 보이면 **237~244MB**(그림판·창 백버퍼·텍스처에 더해 구운 텍스처의 CPU 사본 `CG image` 27MB)로 2배율 목표 200MB를 넘음. SwiftUI는 닫은 사무실 창과 그 안의 뷰를 그대로 들고 있어 닫은 뒤에도 214MB였음 → **사무실 창이 닫혀 있는 동안에는 내용(SpriteKit 뷰·패널)을 내려놓고**(`OfficeWindowView.presented`, 창의 닫힘·다시 보임 알림), 장면이 뷰에서 떨어지면 가구 텍스처와 캐시를 바로 놓음(`OfficeScene.willMove(from:)`, `ShapeBaker.purge`). 닫은 뒤 214 → 155~161MB. 보이는 상태는 그대로이며 남은 방안은 개선 목록의 화면 점검에 있음.
- 한 번 관찰: 사무실 창이 보이지 않는 보조 디스플레이에 열렸다가 주 화면으로 옮겨진 뒤 1분 넘게 SwiftUI 창 레이아웃이 계속 돌아 15%를 씀. 표본에 앱 코드(뷰 body·WindowAccessor)는 없고 AppKit 화면 갱신 → `NSHostingView.layout`만 있었으며 다시 만들지 못함. 계측에 `office.screenChanged`(창이 놓인 화면 정보가 바뀐 횟수) 카운터를 둠.

---

## 9. 아트 디렉션: "소프트 플랫 치비"

### 9.1 스타일 원칙

- **아기자기:** 2.2등신 치비 비율, 큰 머리, 짧은 팔다리, 볼 터치
- **세련됨:** 픽셀아트 대신 깔끔한 **플랫 벡터**. 채도를 살짝 낮춘 파스텔 팔레트와 일정한 두께의 부드러운 외곽선(진한 플럼색, 2pt)을 씁니다. 그림자는 반투명 타원 하나로 단순하게 처리합니다.
- **모양 언어:** 모든 모서리를 둥글게 처리하고, 직선과 날카로운 각을 피합니다.
- **절제:** 효과는 표정, 제스처, 말풍선에 집중하고, 배경은 차분하게 둡니다.

### 9.2 팔레트

야간 값은 **가구에만** 씁니다(M6(6), §8.2). 직원·말풍선·칩은 주간 값 그대로이고, 표에 없는 가구 색은 밤 톤 `#232846`과 45% 섞습니다(`NightPalette`).

| 토큰 | 주간 | 야간 (가구) | 용도 |
|---|---|---|---|
| `ink` | `#3A3247` | `#221D2C` | 외곽선, 텍스트 |
| `floor` | `#F1E6D6` | `#5B4F63` | 바닥 |
| `wall` | `#E7EDEF` | `#3E4468` | 벽 |
| `plate` | `#FFF8EC` | `#EFE7DA` | 명패, 폴더 표지의 폴더 아이콘 |
| `mint` | `#9FD8C7` | 섞기 | 팀 색상 1, 식물 |
| `peach` | `#F6B9A0` | 섞기 | 팀 색상 2, 볼 터치 |
| `butter` | `#F7DE8B` | 섞기 | 외침 풍선, 조명 |
| `lavender` | `#C7BCEB` | 섞기 | 팀 색상 3, 생각 풍선 |
| `sky` | `#BFE0F5` | `#2E3A6A` | 창밖, 땀방울 |
| `wood` | `#D9B48F` | 섞기 | 책상, 책장 |
| 스탠드 불빛 | | `#FFD98A` | 사람 있는 책상, 휴게 공간 |
| 화면 불빛 | | `#9FE6FF` | 사람 있는 책상의 노트북 |

### 9.3 캐릭터 리그 (종이인형 방식)

프레임 단위 애니메이션을 그리는 대신, **부위별 노드를 조합하고 움직이는** 방식을 씁니다. 그래야 적은 에셋으로 다양한 표정과 제스처를 만들 수 있습니다.

```
CharacterNode (SKNode)
├─ shadow
├─ legs (L, R)                    ← 걷기: 번갈아 위아래
├─ body                           ← 숨쉬기: 2.4초 주기로 살짝 위아래
├─ armBack  (어깨 기준 회전)       ← 제스처
├─ head (목 기준 회전)             ← 끄덕임, 갸웃
│  ├─ hairBack
│  ├─ face
│  ├─ blush (L, R)
│  ├─ eyes (L, R)                 ← 텍스처 교체로 표정, 2.5~5초마다 깜빡임
│  ├─ brows (L, R)
│  ├─ mouth
│  ├─ hairFront
│  ├─ accessory                   ← 안경, 헤드폰, 비니, 리본, 새싹
│  └─ fx (땀방울, 반짝이)
├─ armFront (어깨 기준 회전)
├─ prop (손에 든 소품)
└─ overlay: emote / statusPill / bubble
```

**표정 10종** (눈 + 눈썹 + 입 + 효과 조합)

| 표정 | 눈 | 입 | 효과 | 쓰이는 상황 |
|---|---|---|---|---|
| 기본 | 동그란 눈 | 작은 미소 | | 기본 |
| 기쁨 | ^ ^ | 활짝 웃는 입 | 볼 진하게 | 인사, 위임 |
| 집중 | 반쯤 감은 눈 | 일자 입 | 눈썹 아래로 | 읽기, 쓰기 |
| 생각 | 위를 보는 눈 | 작은 o | | 생각 중 |
| 놀람 | 큰 원 + 하이라이트 | O | 눈썹 위로 | 프롬프트 도착 |
| 곤란 | 기본 눈 | 물결 입 | 땀방울, 八자 눈썹 | 오류 |
| 졸림 | — — | 작은 입 | 💤 | 장시간 대기 |
| 뿌듯 | ✦ 별 눈 | 넓은 미소 | 반짝이 | 완료 |
| 슬픔 | ㅠ ㅠ | 시무룩 | 눈물 줄 | 연속 오류 |
| 간절 | 반짝이는 큰 눈 | 벌린 입 | ❗ | 권한 승인 대기 |

**제스처 12종**

| 제스처 | 구현 |
|---|---|
| 손 흔들기 | 팔 들고 좌우 회전 반복 |
| 타이핑 | 양팔 앞으로, 빠른 미세 진동 |
| 턱 괴기 | 한 팔 접어 얼굴 아래, 고개 살짝 기울기 |
| 손 들기 | 한 팔 위로 쭉, 몸 살짝 위아래 |
| 엄지척 | 한 팔 앞으로 + 엄지 손 텍스처 |
| 만세 | 양팔 위로 + 작은 점프 |
| 하이파이브 | 두 캐릭터가 마주 보고 손 맞대기 + 반짝 효과 |
| 고개 갸웃 | 머리 15° 회전 |
| 머리 긁적 | 팔을 머리 옆으로, 손 흔들기 |
| 기지개 | 양팔 위로 천천히 + 몸 늘이기 |
| 커피 마시기 | 컵 소품 + 팔 들어 올리기 |
| 끄덕임 | 머리 위아래 2회 |

### 9.4 외형 생성

- 고정 직원은 `name` 해시를 시드로 외형을 정합니다. 피부 톤 4종, 머리 모양 5종, 머리색 8종, 상의색 6종, 소품(없음·안경·헤드폰·비니·리본)입니다. 바지 색은 머리색과 상의색에서 나옵니다.
- **사무실 안에서 겹치지 않게 (M5(6), `AppearanceAllocator`):** 해시로 나온 외형은 1순위 후보입니다. 출근할 때 지금 사무실에 있는 모든 사람(모든 디렉토리, 미리 출근해 쉬는 사람 포함)과 비교해,
  - 눈에 잘 띄는 네 부위(머리 모양·머리색·상의색·소품) 중 **2군데 이상** 다르면 그대로 씁니다. 피부색은 세지 않습니다(피부색만 다르면 같은 사람처럼 보임).
  - 겹치면 그 키로 섞은 순서(`"appearance#" + 키` 해시로 모든 조합을 정렬)대로 다음 조합을 보고 모든 사람과 2군데 이상 다른 첫 조합을 고릅니다. 피부색은 1순위 그대로 둡니다.
  - 그런 조합이 없으면 아무와도 똑같지 않은 조합(1군데만 다름), 그것도 없으면 똑같은 사람·1군데만 다른 사람이 가장 적은 조합으로 물러납니다. 같은 입력이면 언제나 같은 결과입니다.
  - 이미 있는 사람의 외형은 바꾸지 않습니다. 퇴근했다 다시 올 때 1순위가 비어 있으면 1순위로 돌아오므로 같은 세션은 대부분 늘 같은 얼굴입니다.
  - 새싹(임시 직원)은 소품이 고정이라 세 부위로만 구별합니다: 2군데 이상 다른 새싹은 이론상 최대 30명(5×8×6 조합에서 머리색 8을 뺀 5×6), 실제로 측정하면 29~30명까지 들어갑니다. 세션·직접 만든 에이전트는 최대 150명 중 136~148명. 새싹과 다른 직원은 소품에서 이미 1군데 다릅니다.
  - 목소리(블립 음높이 5단계)도 같은 행 사람이 쓰지 않는 단계를 1순위부터 고릅니다(모두 쓰면 1순위).
  - 신원 카드·직원 패널 초상·사무실·미니 사무실·SVG 스냅숏은 모두 `Agent.profile.appearance` 하나를 씁니다.
- 팀장은 가슴에 작은 별 배지를 달고, 책상에 화분이 놓입니다.
- 임시 직원은 머리에 새싹 🌱을 답니다.
- 설정에서 직원마다 외형과 표시 이름(예: `code-reviewer` → "리뷰 담당 지원")을 바꿀 수 있습니다.

### 9.5 에셋 파이프라인

1. 캐릭터 부위와 가구를 **SVG로 직접 제작**합니다. 라이선스 문제가 없습니다.
2. `Assets.xcassets`에 벡터(PDF/SVG, "Preserve Vector Data")로 넣습니다.
3. 실행할 때 화면 배율(2x, 3x)에 맞춰 `SKTexture`로 래스터화하고 캐시합니다.
4. 글꼴은 번들하지 않습니다. **검토 후 시스템 글꼴(Apple SD Gothic Neo) 유지** (M6(13), 2026-11-09). 처음 계획은 말풍선만 고운돋움(Gowun Dodum, OFL)이었습니다.
   - 장면 글자(명패·폴더 칩·상태 칩·말풍선·"+N")는 SpriteKit에서 `AppleSDGothicNeo-Regular`/`-Bold`를 이름으로 지정하고, `TextMetrics`가 이 글꼴의 실측 비율로 폭을 어림합니다. SwiftUI는 시스템 글꼴(영문 SF Pro, 한글은 같은 Apple SD Gothic Neo)이고, SVG 스냅숏도 `font-family="Apple SD Gothic Neo, …"`입니다.
   - Apple SD Gothic Neo는 `/System/Library/Fonts`에 있는 기본 글꼴이라 어느 맥에서나 같습니다(한글 11,172자, 9웨이트). BM Jua·나눔고딕처럼 macOS가 필요할 때 내려받는 글꼴은 다른 맥에 없을 수 있으니 이름으로 쓰지 않습니다.
   - 나중에 글꼴을 넣는다면: 파일은 `OfficeStage` 리소스에 두고 `CTFontManagerRegisterFontsForURL(.process)`로 앱·office-sim·테스트에서 함께 등록하고(NSImage SVG 변환도 등록한 글꼴을 씀), `TextMetrics`에 글꼴별 비율을 넣고, SVG `<text>`에 font-family를 붙이고, OFL.txt를 함께 넣습니다.

**앱 아이콘 (M6(3), 2026-11-09)**

- 그림: 노란(`#F7DE8B`) 둥근 사각형 바탕에 헤드폰을 쓰고 웃는 직원 얼굴과 몸통(가슴에 메인의 별 배지). `AppIconArt`가 직원 현황 초상과 같은 `CharacterArt` 부위(머리·표정·헤드폰·몸통)를 10배로 키워 씁니다. 팔은 뺐습니다(차렷 자세처럼 보임).
- 격자: 1024 캔버스 가운데 824 둥근 사각형(모서리 185, macOS 아이콘 격자), 아래로 옅은 그림자, 잉크 외곽선. 그림은 바탕 안으로 잘라 몸통이 바탕 아래로 이어지게 합니다. macOS 26은 이 바탕 모양을 그대로 받아 유리 테두리만 덧입힙니다(회색 틀에 넣지 않음).
- 작은 크기: 16·32px 칸(16@1x, 16@2x, 32@1x)은 `small` 그림입니다. 얼굴을 12배로 더 키우고, 볼터치·별 배지·뒤 원을 빼고, 모든 선을 1024 기준 32(32px에서 1px) 이상으로 굵게 합니다. 64px 이상은 `full`.
- 만들기: `make icon`(`scripts/make-app-icon.sh`) → `office-sim icon`이 `build/icon/app-icon-{full,small}.svg`를 쓰고 → `scripts/render-icon.swift`(AppKit `NSImage`가 SVG를 직접 읽음, 따로 설치할 도구 없음)가 투명 바탕 PNG 10장(72dpi)을 `App/Assets.xcassets/AppIcon.appiconset`에 씁니다. PNG는 Git에 올려 앱 빌드에 패키지 실행이 필요 없게 합니다. `project.yml`의 `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`으로 `AppIcon.icns`와 `CFBundleIconName`이 들어갑니다.
- 고른 과정: 시안 셋(책상 앞 직원, 헤드폰 얼굴, 창문마다 얼굴이 보이는 건물) 중 16px에서도 얼굴로 읽히는 헤드폰 얼굴. 메뉴바 아이콘(SF Symbol `building.2` + 상태 점)은 흑백 템플릿이라 그대로 둡니다.

### 9.6 디자인 다듬기 (2026-11-16)

처음 그림(미리보기를 옮긴 것)의 리그·크기·팔레트는 그대로 두고, 캐릭터와 사무실을 더 섬세하게 다시 그렸습니다. 층(구운 텍스처) 수는 늘리지 않았습니다: 새 꾸밈은 모두 뒷벽 층(깊이 −∞)이나 기존 가구 층에 얹은 도형입니다.

**캐릭터 (`CharacterArt`)**

- 얼굴: 눈을 조금 키워 아래로(눈높이 `eyeLine` 2.5), 반짝임 두 개. 볼 터치는 넓고 옅게. 귀를 얼굴 원 뒤에 그립니다(긴 머리·헤드폰·비니는 그 위를 덮음).
- 머리 모양 5종: 0 단발(둥근 술 앞머리) · 1 삐죽 머리(정수리 삐침) · 2 긴 생머리(옆머리, 가르마 선) · 3 양갈래 똥머리 · 4 짧은 가르마(바보털). 모두 정수리에 윤기 한 줄. 뒷머리 윗부분은 앞머리 안쪽에 숨겨 선이 두 겹으로 보이지 않습니다.
- 옷차림 4종(`Outfit`, 외형 값의 합으로 정해 같은 직원은 늘 같은 옷): 후드 티(목 둘레 후드·끈·앞주머니), 셔츠(흰 깃·단추), 줄무늬 반소매 티, 카디건(흰 티·단추). 소매 끝 솔기, 흰 운동화.
- 부위 색에서 만든 색(`Paint.skinShade`·`hairShine`·`hairShade`·`topShade`·`topLight`)으로 윤기·솔기·줄무늬를 칠합니다(`Colors`의 계산 값).
- 표정: 웃는 입에 혀, 졸린 눈은 ‿, 슬픔은 눈물방울. 액세서리: 안경 렌즈·다리, 헤드폰 띠 테두리, 비니 골지, 리본 고리, 새싹 잎맥.

**사무실 (`OfficeArt`, `OfficeDecor.swift`)**

- 벽: 허리 판벽(세로 홈)과 걸레받이, 벽 아래 바닥의 옅은 그늘. 마루: 널 몇 장을 조금 짙게, 짧은 나뭇결.
- 풍경 창: 커튼 봉과 묶은 커튼, 창살(약 120pt마다), 창턱과 작은 화분. 창밖은 뭉게구름·새·빨간 지붕 집·뾰족한 나무(밤에는 불 켜진 집).
- 벽 꾸밈: 민트 테 벽시계, 화이트보드(붙임쪽지·막대그래프·마커), 창 달린 문과 현관 매트, 게시판(문과 냉장고 사이), 우산꽂이(화이트보드와 문 사이), 큰 화분(소파와 안마 의자 사이), 냉장고 위 덩굴 화분·바구니, 프린터 위 선반. 바닥에 서는 것은 걷는 영역(`walkTop`)보다 위에만 놓아 길찾기는 그대로입니다.
- 책상: 앞판 홈, 상판 빛 줄, 노트북 본체, 책상 아래 그늘, 의자 쿠션. 메인 책상은 화분, 서브 책상은 자리마다 다른 소품(머그잔·연필꽂이·책과 사과·액자와 선인장).
- 휴게 공간: 소파 솔기·쿠션·나무 다리, 러그 안쪽 테두리와 술, 안마 의자 누빔 선·조작 단추.
- 확인용: `office-sim sheet`가 머리 모양·옷·액세서리·표정·자세를 한 장(`build/sheet/character-sheet.svg`)으로 그립니다.

**메모리 (2026-11-16 실측)** — 바꾸기 전(`d014fa8`)과 바꾼 뒤(`63b19e5`)의 앱을 각각 빌드해, 번들 ID를 나눈 복사본으로 차례로 띄워 `footprint`로 쟀습니다 (§8.3과 같은 순서, 5K 2배율 화면, 밤 조명, 미리 출근한 직원 14명).

| 상태 | 바꾸기 전 | 바꾼 뒤 |
|---|---|---|
| 사무실 창 보임 60초 | 237MB | 228MB |
| 닫고 90초 | 166MB | 99MB |
| 다시 열고 30초 | 280MB | 270MB |
| 다시 닫고 60초 | 107MB | 108MB |

- 보이는 상태는 늘지 않았습니다. 9MB 차이는 앞선 기록(237~244MB)과 같은 측정 오차 수준이고, 항목별로도 거의 같습니다(바꾼 뒤: unmapped graphics 71 · IOSurface 36 · MALLOC_SMALL 33 · IOAccelerator 23 · CoreAnimation 17, 바꾸기 전: 73 · 38 · 33 · 26 · 17). 2배율 목표 200MB를 넘는 것은 그대로입니다(§8.3).
- 닫은 뒤 값은 두 빌드 모두 잴 때마다 크게 달라(99~166MB) 디자인 차이로 볼 수 없습니다.
- 견주지 못한 것: 미니만 켠 상태(바꾸기 전 87MB, 바꾼 뒤 19MB — 19MB는 그리는 뷰가 없을 때의 값이라 미니가 그려지지 않은 것으로 보이며 까닭은 확인하지 못함), 낮 조명(두 번 모두 밤 조명으로 뜸).


---

## 10. 앱 화면 구성 (SwiftUI + AppKit)

| 화면 | 구현 | 내용 |
|---|---|---|
| **메뉴바** | `MenuBarExtra(.window)` | 아이콘: 작은 건물 + 상태 점(초록: 작업 중, 노랑: 승인 대기, 파랑: 일하는 사람 없이 답변 필요만 남음(사무실 "?" 배지와 같은 #5B8DEF, `Roster.Mood.reply`, 개선 8), 회색: 쉬는 중, 아무도 없으면 점 없음). 순서는 승인 대기 > 작업 중 > 답변 필요 > 쉬는 중이고, 고장 느낌표(개선 6)는 오른쪽 위·상태 점은 오른쪽 아래라 겹치지 않습니다. 승인 대기는 아이콘 옆 숫자. 드롭다운에 메인별 목록, 승인 대기 항목은 맨 위에 고정(줄마다 "터미널로"/"앱으로" 버튼, M5(3)). 버튼: 사무실 열기, 미니 사무실 켜기/끄기, 설정 |
| **미니 사무실** (M5(4)) | `NSPanel` (`.borderless` + `.nonactivatingPanel`, `.floating`, `.canJoinAllSpaces`, `.fullScreenAuxiliary`) | 메인 1명 + 쉬지 않는 서브 2명을 사무실 그대로(배율 1) 보여 주는 띠 + 위 20pt 머리줄(상태·다른 메인 칩). 390×200 고정, 화면 오른쪽 아래, 사무실 창이 닫혀 있을 때만. 누르면 사무실 창, 캐릭터를 더블클릭하면 그 세션의 앱·터미널(M5(7)), 끌면 이동, 투명도 조절 (§10.1) |
| **사무실 창** (지금) | `Window` + `SpriteView` + SwiftUI 패널, `.windowResizability(.contentSize)` | **크기 고정**(M5(9)): 사무실 영역 1180×748(배율 1에서 3행이 다 들어가는 기본 크기) + 그 아래 세 줄 **실시간 현황 줄**(66pt, §10.2) + 오른쪽 패널 261. 가장자리 크기 조절·초록 버튼(최대화·전체 화면)은 막고, 패널을 숨기거나 보일 때만 너비가 패널 폭만큼 바뀝니다. 예전에 늘려 둔 창도 이 크기로 돌아오고, 화면이 이보다 작으면(예: 1280×800) 화면 안에 들어가게 사무실 영역만 줄여(사무실은 축소해 그림) 넘치는 행·서브는 "+N". 오른쪽 패널: 위 **디렉토리** 드롭다운(Claude 데스크톱 앱에 열린 디렉토리 하나 또는 "모두"), 아래 **세션**("화면에 다 못 보여 준 N명", 고른 디렉토리의 메인별 목록). 캐릭터·목록을 누르면 오른쪽 위에 **인스펙터**(신원 카드를 넓힘: 지금 하는 일, 서브 목록·소속, 최근 일 타임라인, [앱으로]/[터미널로], §10.3), 더블클릭하면 그 세션의 앱·터미널 (M3, M5(1), M5(7), M5(9)) |
| **메인 창** (처음 설계) | `NavigationSplitView` | 왼쪽 팀 목록 / 가운데 큰 사무실 / 오른쪽 인스펙터(선택한 직원의 현재 작업, 최근 이벤트 타임라인, 서브 목록, "터미널로 이동" 버튼). 지금은 사무실 창의 인스펙터 카드가 이 역할(§10.3) |
| **설정** (M5(8)) | `Settings` scene, `Form` + `.formStyle(.grouped)` | **일반**(로그인 시 실행: `SMAppService.mainApp`, 상태·시스템 설정 열기, 버전, 사무실 창·미니 바로가기), **연동**(훅 상태: settings.json 등록·스크립트·서버 포트·마지막 이벤트·받은 이벤트 수, 훅 설치·다시 설치·제거(확인), 테스트 이벤트 보내기, 서버 다시 시작), **표시**(표시 수준, 동작 줄이기, 사무실 창 오른쪽 패널), **미니 사무실**(보기·자동 전환·투명도·기본 위치로), **알림**, **효과음**(§11). 직원 꾸미기는 M6 이후 (§10.4) |

**상호작용**

- 캐릭터에 마우스 올리기: 이름표와 현재 작업 전체 문구, 도움말 "메인1 · 더블클릭하면 앱으로 이동"(CLI면 "터미널로", 미니는 "누르면 사무실 창"도)
- 클릭: 인스펙터에서 상세 보기 (사무실 창의 캐릭터, 세션 패널의 줄. 미니는 사무실 창을 열고 그 사람을 고름)
- 더블클릭 (M5(7)): 그 사람이 속한 세션을 앞으로 가져오기. 데스크톱 앱 세션(미리 출근해 쉬는 세션 포함)은 Claude 데스크톱 앱에서 그 세션 화면까지(M5(7b), 아래 알림 항목), CLI 세션은 `X-Office-Term` 값으로 고른 터미널 앱. 서브에이전트는 자기가 속한 세션 기준. 사무실 창·미니·세션 패널 줄 모두 같음(§10.3). VS Code `cwd` 열기, 특정 탭까지 찾아가기(iTerm2부터)는 v2.
- macOS **"동작 줄이기"** 설정을 따릅니다. 켜져 있으면 걷기 대신 순간이동하고, 제스처를 생략합니다. 설정 → 표시에서 "시스템 설정 따르기"(기본 켬)를 끄거나 "항상 동작 줄이기"로 앱에서만 켤 수 있습니다 (M5(8), §10.4).

**알림 (UNUserNotification, M5(3) 2026-11-08)**

- **권한 승인 대기:** 누군가 승인을 기다리기 시작하면(리듀서의 `permissionAsked` 비트) 즉시 알림 + 메뉴바 노랑 점·숫자. 같은 사람의 같은 대기에는 한 번만 띄웁니다(Notification과 PermissionRequest가 둘 다 와도 하나). Notification이 먼저 와서 도구를 몰랐다가 PermissionRequest로 알게 되면 같은 알림의 내용만 조용히(`.passive`) 바꿉니다.
  - 문구: 제목 "메인1 승인 대기"(새 직함), 부제 디렉토리 이름, 본문 "Bash npm test · 승인이 필요해요". 표시 수준이 요약·비공개면 "Bash · 승인이 필요해요"(현황 줄과 같은 규칙: 도구 종류만, MCP는 사전의 종류 이름 "브라우저", 모르면 "MCP").
  - 대기가 풀리면(승인받은 도구가 끝남, 거부, 새 요청, 응답 끝, 퇴근) 알림 센터에서 지웁니다. 승인 자체를 알리는 훅은 없어서, 승인한 명령이 오래 걸리면 그 명령이 끝날 때 지워집니다.
- **답변 필요 (M6(4c)):** 기본으로 켭니다. 응답을 끝낸 세션이 내 답을 기다리기 시작하면(§6.11 `SessionCue.reply`) 그 응답에 한 번 "메인1 답변 대기"(부제 디렉토리, 본문 "세션 제목 · 답을 기다려요", 상세가 아니면 "응답을 마치고 답을 기다려요"). 마지막 문장으로 판정한 뒤 데스크톱 앱 요약이 와서 판정이 바뀌었다 돌아와도 같은 응답(`Part.completedAt`)이면 다시 띄우지 않습니다(`NotificationPlanner.repliedTurns`). 데스크톱 앱이 맨 앞이고 그 세션을 보고 있으면(`OfficeState.isViewing`) 띄우지 않고, 질문 도구(AskUserQuestion·ExitPlanMode)의 승인 대기 알림이 떠 있을 때도 띄우지 않습니다. 답하거나(새 요청) 답변 필요가 풀리거나 퇴근하면 지웁니다. 이 응답에는 응답 완료 알림을 따로 띄우지 않습니다. 식별자는 세션마다 하나(`reply.<세션>`). 집중 모드에서 뜰지는 다른 알림처럼 macOS 규칙을 따릅니다.
- **응답 완료(Stop):** 기본은 끄고, 설정에서 켭니다. 세션(메인·서브 세션)마다 하나라 새 완료 알림이 이전 것을 바꾸고, 그 세션에 새 요청이 오거나 세션이 끝나면 지웁니다. 서브에이전트 보고(SubagentStop)는 알리지 않습니다. 본문은 상세일 때만 데스크톱 세션 제목을 씁니다.
- **직함이 바뀌면 (M6(14)):** 띄워 둔 알림(승인 대기·답변 필요·응답 완료)의 주인 직함이 바뀌면(빈 책상으로 옮겨 앉아 서브 번호가 바뀜, 승진, "서브" ↔ "서브1", "메인" ↔ "메인1") 같은 식별자로 제목의 직함만 조용히(`.passive`) 바꿔, 명패와 알림 센터의 이름이 늘 같습니다(`NotificationPlanner.shown`·`retitled`). 앱은 그 알림이 알림 센터에 아직 남아 있을 때만 바꿔(`OfficeNotice.onlyIfDelivered`, `getDeliveredNotifications`) 사용자가 지운 알림을 되살리지 않습니다. 이미 읽어 준 VoiceOver 안내, 이벤트 로그, 앱을 다시 켜기 전에 보낸 알림은 그대로입니다.
- **알림을 누르면** 그 세션으로 갑니다: 데스크톱 앱 세션(X-Office-Host-Session이 있는 세션)은 Claude 데스크톱 앱을 앞으로 가져오고, CLI 세션은 그 터미널을 가져옵니다(개선 6부터 `SessionDestination` → `SessionFocuser`, §10.3). M5(3)에서는 특정 Code 세션을 여는 경로를 찾지 못해 앱 활성화까지만 했지만, **M5(7b)부터 `claude://code/continue?session=local_…` 딥링크로 그 세션 화면까지 엽니다**. 앱(4.23118) 번들에서 확인한 경로로, Dock·Spotlight의 "세션 이어 하기"가 쓰는 것입니다: id는 `local_[A-Za-z0-9-]{1,64}`만 받고, 보관하지 않은 세션 중 id가 같은 세션으로, 못 찾으면 Code 첫 화면으로 갑니다. 공개 문서에 있는 경로는 아니라 앱이 바뀌면 다시 앱 활성화만 될 수 있고, 데스크톱 설정에서 딥링크를 끄면 앱만 앞으로 옵니다(`SessionFocuser.focus`). 사무실 창이 열려 있으면 그 캐릭터도 고릅니다(다른 디렉토리를 보고 있었으면 "모두"로). 개선 6부터 알림을 눌러도 메뉴·사무실 창 경로처럼 응답을 본 것으로 치고(`acknowledge`) 이벤트 로그에 남깁니다.
- **권한:** 처음 알림이 필요할 때(첫 알림, 설정에서 알림을 켤 때) 또는 설정의 "알림 허용 요청" 버튼으로 묻습니다. 앱을 켤 때 무조건 묻지 않습니다. 거부하면 메뉴바·사무실 연출만 합니다. 요청하는 권한은 `.alert`만입니다(배지는 쓰지 않음, 개선 6).
  - **다시 읽기 (개선 6):** 허용되지 않은 상태로 기억하고 있으면 알림을 보내기 직전에 권한을 다시 읽어, 처음에 거부했다가 시스템 설정에서 허용한 경우에도 알림이 나갑니다(읽는 동안 쌓아 두었다가 허용이면 보내고, 거부면 버림). 앱이 활성화될 때도 다시 읽습니다.
  - **조용히 바꾸는 알림:** `.passive`로 내용만 바꾸는 알림(`isUpdate`, 직함 바꿈)은 앱 창이 앞에 있을 때도 배너 없이 알림 센터 목록만 바꿉니다(`willPresent`).
  - **남는 알림 지우기 (개선 6):** 켤 때와 끌 때(`willTerminate`) 이 앱이 띄운 알림을 알림 센터에서 모두 지웁니다. 끌 때 지우기는 프로세스가 끝나기 전에 끝나지 않을 수 있어 켤 때 한 번 더 지웁니다.
- **소리:** 알림에는 소리를 넣지 않습니다. 소리는 앱 효과음(노크·띠리링)이 맡고, 알림이 화면에 뜰지는 macOS 집중 모드 규칙에 맡깁니다.
- **설정 → 알림 탭:** 승인 대기 알림·답변 필요 알림(M6(4c))·응답 완료 알림 켜기/끄기(`notify.permission`, `notify.reply`, `notify.completion`), 알림 권한 상태와 "시스템 설정 열기", 집중 모드(효과음 줄이기 켜기/끄기, 상태 읽기 허용, 지금 상태).
- **구현:** 판단은 `OfficeCore`의 순수 로직 `NotificationPlanner`(언제 띄우고·바꾸고·지울지, 문구)가 하고, `OfficeEngine.handle`이 비트마다 돌려 `drainNotices()`로 내보냅니다. 앱의 `Notifier`가 `UNUserNotificationCenter`에 옮기고(식별자 = 대기 하나·세션 하나), 누르면 `AppModel.open`이 이동합니다. 데스크톱 세션 id는 `Part.hostSession`·`RosterRow.hostSession`에 남깁니다. 테스트 `Tests/OfficeCoreTests/NotificationPlannerTests.swift`.

### 10.1 미니 사무실 (M5(4), 2026-11-08 개정)

**원칙:** 사무실은 줄이지 않습니다(배율 1, §6.10). 처음 설계(기본 360×240, 크기 자유 조절, 창에 맞춰 확대·축소하는 카메라, 배율에 따른 표시 단계)는 축소를 전제로 해서 바꿨습니다.
첫 구현(한 행 띠 + 휴게 공간, 620×284, 폭 조절, 승인 대기 → 고정 → 최근 활동)을 화면에서 확인한 뒤 사용자가 다음처럼 줄였습니다(v2): 소파·안마 의자는 보이지 않아도 되고, 쉬지 않는 메인 1명과 서브 2명만, 메인은 **내 답변이 필요한 세션 → 완료한 세션 → 가장 마지막에 요청한 세션** 순.

```
┌──────────────────────────────────────────────┐
│ 서브3 승인 대기 12초째                 (✓3)(1)  ✕ │ ← 머리줄 20pt (답변 필요 노랑, 완료 초록)
│        [Bash · rm -rf build]                         │ ← 상태 칩 (지도 y 226~, 말풍선은 없음 M6(19))
│ ★메인2     서브3      서브2     +1                    │ ← 고른 행 (지도 첫 행 자리, ~406)
│ (a-sdn-portal)                                       │
└──────────────────────────────────────────────┘
   390×200 고정. 메인 + 서브 2칸 + 행 끝 "+N"
```

**무엇을 보여 주나**

- 패널은 지도 영역 x −20~370, y 226~406(첫 행 직원의 머리 위 칩부터 행 아래까지)을 배율 1로 보여 줍니다(`MiniOffice.extent`). 휴게 공간은 그리지 않습니다.
- 미니 전용 `OfficeFloor`(한 행 띠, `band: true`)가 고른 행(`FloorSelection.only(team)`)의 메인과 서브 2명만 첫 행 자리에 앉힙니다. 엔진은 하나이고, 사무실 창의 floor와 같은 지시를 받습니다.
- **서브 2칸 (`MiniCast.pick`):** 답변을 기다리는 서브 → 일하는 서브(최근에 일한 순) → 쉬는 서브(쉬는 중·입력 대기) 순으로 칸을 채웁니다. 일하는 서브가 모자라 칸이 남으면 쉬는 서브도 보여 줍니다(화면 확인: 쉬는 서브를 빼니 메인만 보이고 "+1"만 남아 어색함). 한 번 칸을 받은 서브는 퇴근할 때까지 그 칸을 지키지만, 더 급한 서브가 칸을 못 받으면 덜 급한 서브(쉬는 서브부터, 같으면 가장 오래 조용한 서브)의 칸을 넘겨받고 오른쪽에서 걸어 들어옵니다. 나머지는 행 끝 "+N".
  - 칸은 실제 책상 번호와 다르므로 미니 무대에서만 바꿔 앉힙니다(`Stage.seatMap`, 명패·책상 수도 바꾼 칸 기준). 사무실 창은 그대로입니다.
- **메인**은 쉬는 중이어도 보여 줍니다(완료한 세션의 메인은 바로 쉬는 상태이므로).
- **초점이 바뀔 때 (개선 5):** 띠에서는 고른 행이 아닌 행의 퇴근하던 사람(보고하고 문으로 나가던 서브 등)을 바로 치웁니다. 남겨 두면 그 행이 닫히지 않고 지도 첫 행 자리를 차지해 새로 고른 행이 띠 아래(보이지 않는 곳)로 내려갔습니다. 사무실 창은 그대로 문까지 걸어 나갑니다. 칸 밖 서브가 보고하면 메인은 하이파이브 없이 바로 다음 일을 합니다(§6.10 "화면 밖 서브의 보고").
- **책상에서 쉬기 (`StageConfig.commonAreasAtDesk`):** 미니 무대에서는 소파·안마 의자·탕비 코너·화이트보드로 가는 대신 자기 책상에서 합니다(컵 들기, 안마 → 졸기, 화이트보드 쓰기 → 타이핑). 쉬러 가거나 자리로 돌아오는 걸음이 제자리이므로 **일어나지 않고 앉은 채로** 자세만 바꿉니다(`Stage.staysPut`, 화면 확인: 일어났다 다시 앉는 모습이 어색함). 출입문은 패널 오른쪽 밖이라 출근·퇴근은 오른쪽 가장자리로 들어오고 나갑니다.
- 상태 칩은 패널 안에 가둡니다(`OverlayOptions.bounds`). 배율 1이라 사무실 창과 같은 크기입니다.
- **말풍선 없음 (M6(19), `StageConfig.showsBubbles`):** 미니 무대는 말풍선을 띄우지 않습니다(`OfficeFloor(band: true)`가 끔, `say`를 버림). 띠가 낮아 상태 칩이 머리 위를 차지하면 말풍선 자리가 없고, 머리 옆으로 밀린 말풍선이 다른 직원 위를 가로질러 긴 꼬리를 달았습니다(화면 확인: "답을 알려 주세요"가 메인·서브1 위에 뜸). 급한 외침 풍선의 내용은 머리줄("서브3: 질문 답 대기 12초째"), 손 들기·"!", 상태 칩, 마우스 도움말이 이미 보여 주고, 잡담·생각은 장식입니다. 말풍선 데이터가 생기지 않으므로 튀어나오기 애니메이션 때문에 그리기 빈도가 오르지 않고, 말풍선 블립도 미니 소리(사무실 창이 안 보일 때)에서 울리지 않습니다. 승인 요청 노크·완료 같은 알림 소리는 그대로입니다. 띠 위쪽 여백(`MiniOffice.top`)은 아직 그대로 둡니다.

**보여 줄 메인 (`MiniFocus.next`, 순수 함수, 0.25초마다와 훅을 받을 때)**

1. **답변 필요** (설정 "내 답변이 필요하면 그 메인으로 바꾸기", 기본 켬): 행 안에 내 답을 기다리는 사람이 있음 — 승인 대기(PermissionRequest·permission_prompt), **질문(AskUserQuestion)·계획 승인(ExitPlanMode)**. 지금 보는 행에도 있으면 그대로, 아니면 가장 오래 기다린 사람의 행.
   - 질문·계획 승인은 툴이 시작될 때(PreToolUse)부터 끝날 때(PostToolUse)까지 승인 대기와 같은 상태로 봅니다(`ToolCall.asksUser`, 리듀서). 손 들기·외침 풍선("여쭤볼 게 있어요!", "계획 봐 주세요!"), 알림("메인1 질문 답 대기 / 질문에 답해 주세요"), 메뉴 승인 대기 목록도 같이 따라옵니다. **실제 훅 순서는 맥에서 확인 필요.**
   - M6(4): 응답 도중 막힌 승인·질문("!")이 있는 행이 먼저이고, 없으면 **응답을 끝내고 답을 기다리는**("?" 답변 필요, §6.11) 사람이 있는 행.
2. **완료 → 확인 안 한 응답 (M6(4))**: 행 안에 확인하지 않은 응답(✉, §6.11)이 있음(메인·서브 세션). 가장 최근에 끝난 행. 그 세션을 데스크톱 앱에서 보거나, 새 요청을 보내거나, 미니·사무실에서 누르면 풀립니다. 예전의 10분 제한(`completionWindow`)과 미니 전용 확인 목록은 없앴습니다. 머리줄은 "메인: 새 응답 · 1분 전"(초록), 답변 필요는 "메인: 답변 필요 · 3분 전"(파랑), 칩은 "?"·"✉".
3. **가장 마지막에 요청**: 행 안 세션(메인·서브 세션) 중 가장 최근 요청(UserPromptSubmit, `Part.lastPromptAt`). 요청을 보낼 때만 바뀌므로 머무름 규칙이 필요 없습니다.
4. 아무것도 없으면 먼저 온 행.
- **고른 디렉토리 안에서만 (M6(16)):** 사무실 창 오른쪽 패널의 디렉토리 드롭다운에서 디렉토리 하나를 골랐으면, 위 1~4는 그 디렉토리의 행(`Team.folder`가 같은 행)만 후보로 삼습니다(`MiniFocus.next(selection:)`, 사무실 창과 같은 `FloorSelection`). 다른 디렉토리에서 답변이 필요해도 미니는 그쪽으로 바꾸지 않습니다(메뉴바·알림은 그대로 알려 줌). "모두"면 예전과 같고, 데스크톱 앱 밖(터미널)에서 연 세션도 사무실 창과 같은 규칙(그 폴더를 고른 때나 "모두")을 따릅니다. 드롭다운을 바꾸면 바로 다시 고릅니다(`setSelection` → `refreshMiniFocus`).
  - 고른 디렉토리에 아무도 없으면 "모두"로 대신 보여 주지 않고 빈 띠에 머리줄 "claude-office에는 출근한 직원이 없어요"(사무실 창과 같은 범위를 지킴).
- (첫 구현의 "고정" — 머리줄에서 메인을 골라 고정 — 은 v2 화면 확인 뒤 머리줄에서 뺐고, 쓰는 곳이 없던 `MiniFocus.next(pinned:)`도 개선 11에서 없앴습니다.)
- 흐름: 답변 필요 → (내가 답함) → 일함 → 완료 → (다음 요청) → 최근 요청. 미니는 "지금 내가 봐야 할 세션"을 보여 주는 할 일 목록처럼 동작합니다.
- 행을 바꾸면 그 행 사람들은 걷지 않고 지금 자리에 바로 섭니다(`restoreDirectives`).

**머리줄 (20pt, SwiftUI, 보여 주기만 함)**

- 상태: **한 사람의 직함과 짧은 상태**. 답변을 기다리는 사람이 있으면 가장 오래 기다린 사람("서브3: 승인 대기 12초째", 질문 답 대기·계획 승인 대기, 여럿이면 "(외 N명)", 노랑 바탕), 아니면 **가장 마지막으로 상태가 바뀐 사람**("서브: 요청 받음 · 방금", "메인: 쉬는 중 · 3분 전", "서브1: 편집 중 · 방금"). 완료를 보여 주는 중이고 그 사람이 메인이면 "메인: 응답 완료 · 1분 전"(초록 바탕). (화면 확인 전에는 "쉬는 중 · 요청 방금"처럼 메인 상태와 행의 요청 시각을 이어 붙여 헷갈렸음)
- 메인·디렉토리 이름은 쓰지 않습니다(명패 "★ 메인2"와 폴더 표지에 이미 있음).
- 다른 메인 칩(최대 3개 + "+N", 답변 필요 → 완료 → 그 밖 순): "?2"(노랑), "✓3"(초록), "1". 디렉토리를 골랐으면 그 디렉토리의 메인만(M6(16), `AppModel.visibleRoster`).
- 오른쪽 끝 ✕: 미니 사무실 끄기 (메뉴바·설정에서 다시 켬).

**상호작용 (v2 화면 확인 뒤)**

- 미니의 **어디든 누르면** 미니를 숨기고 사무실 창을 엽니다. 캐릭터를 눌렀으면 그 사람을 고릅니다(미니는 고른 디렉토리 안만 보여 주므로 보통 디렉토리는 그대로이고, 그 사이 디렉토리를 바꿨을 때만 "모두"로, M6(16)). 완료를 보여 주던 중이었으면 확인한 것으로 칩니다.
- **사무실 창은 항상 맨 앞에 (M6(17)):** 미니는 앱을 활성화하지 않는 패널이라, 누른 뒤 macOS 14의 협력 활성화 `NSApp.activate()`가 거절되면 사무실 창이 다른 앱 창 뒤에 깔렸습니다(사용자 제보). 이제 `WindowFront.bring`이 `activate(ignoringOtherApps:)`로 앱을 앞으로 가져오고, 창을 연 뒤 0·0.1·0.3·0.6초에 다시 맨 앞의 키 창으로 올립니다(SwiftUI `openWindow`가 창을 늦게 만들 때 대비). 최소화돼 있으면 Dock에서 꺼내고, 다른 Space에 있으면 그 Space로 화면을 넘기지 않고 잠깐 `.moveToActiveSpace`를 켜서 지금 Space로 데려옵니다. 메뉴바 "사무실 창 열기"·"이벤트 로그", 설정의 "사무실 창 열기", 미니 오른쪽 클릭 메뉴("사무실 창 열기"·"사무실 창에서 이 직원 보기"·"설정…")도 같은 도우미를 씁니다. 알림 클릭은 데스크톱 앱·터미널로 가므로 바뀌지 않습니다. 실제로 맨 앞에 오는지는 맥 화면 확인이 필요합니다.
- **창이 떠 있는 동안은 앱 전환기에 (2026-11-19):** 메뉴바 앱(LSUIElement)은 창이 떠 있어도 앱 전환기(⌘Tab)와 Dock에 없어서, 사무실 창을 보다가 다른 앱 창을 누르면 키보드로 돌아올 수 없었습니다(사용자 제보). `SwitcherPresence`가 보통 창(사무실·이벤트 로그·설정·환영 창)이 하나라도 떠 있거나 최소화돼 있는 동안 활성화 정책을 `.regular`로, 다 닫히면 `.accessory`로 되돌립니다. 그동안 Dock에도 아이콘이 보입니다. 미니 사무실·메뉴바 드롭다운은 패널이라 세지 않습니다(미니만 떠 있으면 전처럼 메뉴바 아이콘만). 창을 열 때는 `WindowFront.bring`이 활성화하기 전에 먼저 `.regular`로 바꿉니다. 실제로 ⌘Tab에 뜨는지는 맥 화면 확인이 필요합니다.
- **사무실 창 → 미니:** 사무실 창 도구 막대의 **"미니 사무실로"** 버튼(PiP 아이콘, ⇧⌘M). 미니를 켜고(꺼 두었어도) 사무실 창을 닫습니다.
- 미니는 **켜져 있고 사무실 창이 닫혀 있을 때만** 보입니다(0.25초마다 확인). 켜 둔 상태에서 사무실 창을 닫으면 미니가 나타나고, 사무실 창을 열면(메뉴바 "사무실 창 열기" 포함) 미니가 숨습니다. **최소화(노랑 버튼)는 그냥 최소화**이고 미니를 띄우지 않습니다(화면 확인 뒤).
- 미니의 ✕는 **끄기**입니다. 끈 뒤에는 사무실 창을 닫아도 나타나지 않고, "미니 사무실로" 버튼·메뉴바 PiP 버튼·설정에서 다시 켭니다(사용자 확인 2026-11-08: ✕ 뒤 최소화로는 안 나타나 전환 방법이 헷갈림 → 버튼 추가).
- 끌면(3pt 넘게 움직이면) 패널을 옮깁니다(`MiniWindowDrag`, 클릭과 구별).
- **오른쪽 클릭 메뉴 (M6(11)):** 오른쪽 클릭·두 손가락 클릭·Ctrl+클릭·VoiceOver 메뉴 보기(VO+Shift+M)에서 엽니다(Ctrl+클릭은 전에 사무실 창을 열었음).
  - 빈 곳: 사무실 창 열기 ⌘O / 디렉토리 ▸(M6(18)) / 위치 ▸(오른쪽 아래·왼쪽 아래·오른쪽 위·왼쪽 위) / 투명도 ▸(100~50% 6단계, "마우스를 올리면 진하게") / 설정… ⌘, / 미니 사무실 끄기 / Claude Office 종료 ⌘Q
  - **디렉토리 ▸ (M6(18)):** 사무실 창 오른쪽 패널의 디렉토리 드롭다운과 같은 항목·같은 문구입니다: "모두 · 9명", 구분선, 열린 디렉토리 "claude-office · 메인 2 · 7명"(데스크톱 앱 목록 순서), 닫혔지만 골라 둔 디렉토리는 맨 끝에 "(닫힘)". 지금 고른 항목에 체크, 마우스를 올리면 전체 경로. 열린 디렉토리가 없으면 "모두" 아래 흐린 "열린 디렉토리가 없어요". 고르면 `AppModel.selectFolder`를 그대로 불러 사무실 창과 미니가 한 선택을 함께 쓰고(UserDefaults에 기억), 미니는 바로 그 디렉토리 안에서 보여 줄 메인을 다시 고릅니다(M6(16)). 항목은 순수 함수 `DirectoryChoice.list`(OfficeServer)가 만들고 드롭다운도 같은 함수를 씁니다. 바뀌는 내용이라 "사무실 창 열기" 바로 아래 자기 묶음에 두었고, 위치·투명도는 그 아래 패널 묶음입니다. 디렉토리가 많아 화면을 넘으면 macOS 하위 메뉴가 스스로 스크롤합니다. VoiceOver 메뉴 보기에서도 같은 메뉴라 그대로 고를 수 있습니다(체크 상태를 읽어 줌).
  - 직원 위: 맨 위에 흐린 제목 줄 "서브 · 생각 중"(승인 대기면 "승인 대기"·"질문 답 대기"), "사무실 창에서 이 직원 보기"(= 한 번 누르기), "앱으로 가기"·"터미널로 가기"(= 더블클릭, 갈 곳을 모르면 흐림), 구분선 뒤 빈 곳 메뉴
  - 단축키는 메뉴가 열린 동안만 동작합니다(LSUIElement, 패널은 키 창이 안 됨). 메뉴바 드롭다운과 같은 ⌘O·⌘,·⌘Q만 쓰고, ⇧⌘M("미니 사무실로", 반대 방향)은 쓰지 않습니다.
  - VoiceOver로 열면 패널 가운데(직원은 그 자리)에서 열되 보이는 영역 안으로 당깁니다(구석 미니에서 아래로 넘쳐 스크롤 메뉴가 되지 않게). 사무실 창 직원에는 메뉴 보기 동작이 없습니다.
  - 메뉴바 드롭다운에는 "위치" 메뉴를 더하지 않았습니다(사용자 결정).
- 패널은 제목줄 없는 패널(`.borderless` + `.nonactivatingPanel`, 둥근 모서리는 레이어)입니다. 첫 구현의 투명 제목줄은 머리줄을 제목줄 높이만큼 아래로 밀고 그 위 버튼을 덮어 눌리지 않았습니다.
- 첫 클릭이 바로 들어갑니다(`acceptsFirstMouse`). 패널은 앱을 앞으로 가져오지 않습니다.

**위치와 크기**

- 크기 390×200 고정(머리줄 20 + 사무실 180, 메인 + 서브 2명 + "+N").
- 기본 위치는 화면(메뉴바가 있는 화면) **오른쪽 아래 구석**, 여백 없이 끝에 붙음(M6(10), 전에는 16pt). 옮기고 0.3초 뒤(마우스를 놓은 뒤) 가장자리 40pt 안이면 그 끝에 딱 붙이고(기준은 `visibleFrame`: 위는 메뉴바 아래, 아래는 Dock 위·자동 숨김이면 화면 끝, 둥근 모서리 10pt는 그대로), 켤 때 저장 자리에도 같은 붙이기를 한 번 하며, **디스플레이마다** 위치를 기억합니다(`mini.frame.<디스플레이 ID>`).
- 해상도·Dock이 바뀌어 화면 밖으로 나가면 패널이 놓인 화면 안으로 가장 가까운 자리까지만 당깁니다(초기화하지 않음, 개선 9). 그 화면이 사라졌으면(모니터를 뺌) 메인 화면에서 기억한 자리, 없으면 오른쪽 아래.
- 오른쪽 클릭 메뉴 "위치"(M6(11)): 패널이 놓인 화면 `visibleFrame`의 그 구석(여백 0, 붙이기 결과와 같은 자리)으로 0.25초에 옮기고(동작 줄이기면 바로) 그 화면 자리로 저장합니다. 지금 프레임이 구석과 0.5pt 안이면 체크, 끌어 둔 자리면 체크 없음.
- 투명도: 설정값(`mini.opacity`)이지만 "마우스를 올리면 진하게"(`mini.hoverOpaque`, 기본 켬)면 마우스가 패널 위에 있거나 메뉴가 열린 동안 0.15초에 100%(M6(11)).
- 설정 → 표시 → 미니 사무실: 보기 켜기·끄기(기본 켬, `mini.enabled`), 자동 전환(`mini.autoSwitch`), 투명도 50~100%(`mini.opacity`), 마우스를 올리면 진하게(`mini.hoverOpaque`, M6(11)), "기본 위치로". 메뉴바 드롭다운 아래 줄에 켜기·끄기 버튼(PiP 아이콘).

**구현**

- OfficeCore: `ToolCall.asksUser`·`waitLabel`·`waitRequest`, 리듀서(질문·계획 승인 = 승인 대기, `Part.lastPromptAt`·`completedAt`), 문구(Roster·StatusLine·NotificationPlanner·대사 `permission.question`·`permission.plan`).
- OfficeStage: `MiniOffice`(보이는 영역·패널 크기·서브 칸 수), `MiniCast`(서브 2칸), `MiniFocus`(보여 줄 메인·행마다 상태), `OfficeFloor(band:)`·`FloorPlan.band`, `Stage.seatMap`·`StageConfig.commonAreasAtDesk`, `OfficeArt.layers(lounge:)`, `SVGRenderer.render(stage:crop:)`.
- 앱: `MiniOfficePanel.swift`(`MiniOfficePanelController` — NSPanel·위치 기억·붙이기, `MiniContainerView`·`MiniWindowDrag`(누르기·끌기), `MiniHeaderView`, `MiniOfficeSettings`), `OfficeScene(framing: .band(top:))`, `AppModel.miniStore`/`miniScene`/`miniFocus`/`miniAcknowledged`/`openOfficeFromMini`/`syncMiniPanel`.
- 효과음: 두 무대가 같은 지시를 받으므로 한쪽에서만 꺼냅니다. 사무실 창이 보이면 사무실 창의 무대, 아니면 미니가 보일 때 미니의 무대. 장식성 소리의 "보인다"는 둘 중 하나라도 보이는 것(§11.3).
- 사무실 창 열기: SwiftUI `openWindow`를 메뉴바 아이콘·메뉴가 나타날 때 모델에 넘겨 둡니다(`registerOpenWindow`).
- 확인: `swift run office-sim snapshot Scenarios/mini.jsonl --at 8,12,20,45,65 --mini 390`(머리줄은 빼고 띠만 SVG로, 보여 줄 메인·까닭·칸을 출력), 테스트 `Tests/OfficeStageTests/MiniOfficeTests.swift`.

### 10.2 실시간 현황 줄 (M5(2) 한 줄 → M5(9) 세 줄, 2026-11-09)

사무실 영역 바로 아래 세 줄(줄마다 18pt, 위아래 여백 6pt, 모두 66pt). 신원 카드가 "누구"라면 현황 줄은 "무엇을 하고 있는지"입니다.
M5(2)~M5(7a)의 한 줄은 여러 일을 이어 붙이다 보니 디렉토리가 섞이고, 같은 서브의 일이 연달아 줄을 차지하고, 금방 "…"로 잘려서 M5(9)에서 줄마다 하나씩으로 바꿨습니다.

- **아무도 고르지 않았을 때: 행마다 한 줄.** 사무실에 보이는 행(최대 3개)과 **같은 순서**로, 줄마다 그 메인 행의 지금.
  ```
  ● claude-coworker · 메인2 · 서브가 Bash make sim (3초째)
  ● claude-office · 메인1 · 서브2가 Edit StaffPanel.swift (방금)
  ● workspace · 메인3 · 쉬는 중
  ```
  - 맨 앞은 행 색 점, 디렉토리 이름(흐리게, 드롭다운이 "모두"일 때만), 메인 직함. 그 뒤에 그 행(메인 + 서브, 퇴근한 서브 포함)의 **가장 최근 일 하나**와 시간: 진행 중이면 경과 시간("12초째"), 끝났으면 상대 시간("방금", "3초 전", 그 일을 시작한 때 기준). 메인이 한 일은 그냥, 서브가 한 일은 "서브2가 …". 같은 사람이 같은 도구를 이어 쓰면 "Read 3개"로 묶습니다.
  - **승인 대기가 있으면** 더 최근 일보다 먼저 그 승인 대기(노랑, 요청이 온 때부터 경과 시간). 실패·거부는 빨강.
  - 기록 없이 생각만 하는 중이면 지금 상태("생각 중 (3초째)").
  - **조용한 행**(그 행 모두 쉬는 중·입력 대기)은 "쉬는 중"(흐리게), 메인이 쉬기 시작하고 10분이 지나면(연출의 잠듦과 같은 `napAfter`) "잠든 중".
  - **M6(4):** 응답을 끝내고 답을 기다리는 사람이 있으면 승인 대기 다음으로 "답변 필요"(파란 형광펜, 끝난 때부터 "3분 전"), 확인하지 않은 응답이 있으면 일하는 중 다음으로 "새 응답"("서브2가 새 응답 (방금)", §6.11).
  - 보이는 행이 3개보다 적으면 남는 줄은 비웁니다(행이 하나면 한 줄만). 줄 위치는 고정이고, 내용이 바뀔 때 움직임 없이 바로 바꿉니다.
  - **행 순서·색의 출처:** 사무실 화면의 `FloorPlan.rows`(보이는 행, 위에서부터)와 `hiddenTeams`(숨긴 행)를 그대로 넘깁니다. 화면과 줄이 어긋나지 않게 행 판단을 다시 하지 않습니다. 사무실 영역 크기가 바뀌어 보이는 행이 바뀌면 줄도 다시 만듭니다.
  - **화면 밖 행의 승인 대기:** 숨긴 행(+N)의 일은 줄에 넣지 않지만, 숨긴 행에서 승인을 기다리면 놓치지 않게 **빈 줄(없으면 셋째 줄)을 그 알림으로** 씁니다: `[화면 밖] four · 메인4 · Bash deploy 승인 대기 (12초째)`(맨 앞 눈 가림 아이콘 칩). 여러 행이 기다리면 가장 오래 기다린 행 하나와 "화면 밖 외 N행". 보통은 승인 요청이 그 행의 마지막 활동이 되어 행이 다시 보이므로(§17 "화면에 보일 행"), 4행 이상이 함께 기다릴 때를 위한 장치입니다.
  - 직원이 없으면 "아직 출근한 직원이 없어요"(고른 디렉토리만 비었으면 "고른 디렉토리에 출근한 직원이 없어요") 한 줄.
- **캐릭터를 골랐을 때** (사무실 클릭 또는 세션 패널 줄 클릭): 그 사람의 **최근 일 세 개를 한 줄에 하나씩**, 최신이 아래.
  ```
  ● claude-office · 메인1 · Read 3개 (26초 전)
                            Edit auth.ts (24초 전)
                            Bash npm test (12초째)
  ```
  - 첫 줄 맨 앞에 행 색 점, 디렉토리(모두일 때), 직함. 둘째·셋째 줄은 머리 칸을 비워 본문 시작을 맞춥니다(`Grid`).
  - 같은 도구가 이어지면 "Read 3개"처럼 묶습니다(끝난 것끼리만, 진행 중·승인 대기·오류는 따로). 위임은 서브가 보고할 때까지 진행 중("서브2에게 위임 (40초째)").
  - 아직 기록이 없으면 지금 상태("생각 중"). 더 오래된 일은 인스펙터 타임라인(§10.3)에서 봅니다.
- **디렉토리 이름 (M5(7a)):** 서브 번호는 메인마다 따로라 "모두"에서는 어느 디렉토리 일인지 알 수 없어서 붙입니다. **디렉토리를 하나 골랐으면 붙이지 않습니다**(바로 위 드롭다운에 보이므로, 행 색 점은 그대로). 이름은 패널·드롭다운과 같은 폴더 이름(`Team.name`), 16자를 넘으면 앞 15자 + "…"(`StatusLine.shortFolder`). 표시 수준과 상관없이 보입니다.
- **문구 다듬기 (M5(9)):** 현황 줄·인스펙터 타임라인·승인 대기 알림이 같은 말 함수(`StatusLine.Words`)를 씁니다.
  - **MCP 도구**(`mcp__서버__도구`)는 사람이 읽는 말로(`MCPNames`, M5(9) → M6(5)에서 모든 화면). 아래 "MCP 도구 이름" 참고.
  - **Bash 명령의 절대 경로**는 마지막 폴더·파일 이름으로 줄인 뒤 40자로 자릅니다(`ToolCatalog.shortenPaths`): `cd /Users/…/claude-office` → `cd claude-office`, `open "/Applications/Claude Office.app"` → `open "Claude Office.app"`, `~/notes/todo.md` → `todo.md`. URL·상대 경로·`/dev/null`은 그대로. 훅을 받을 때 대상(`ToolCall.subject`)에 넣으므로 말풍선·세션 패널도 같습니다.
- **MCP 도구 이름 (M6(5)):** MCP 도구 이름이 보이는 모든 곳이 `MCPNames`(`OfficeCore/Model/ToolCall.swift`) 한 곳의 말을 씁니다. `ToolCatalog.subject`는 MCP에 대상을 두지 않습니다(예전 "server · tool"은 원래 이름을 다른 곳으로 퍼뜨리는 통로였음).
  - 말 만들기: **종류 이름**(`label`, 묶는 기준) = 알려진 도구의 한 동작인 말("할 일 목록 정리") → 알려진 서버의 말("브라우저") → UUID처럼 생긴 서버는 "커넥터" → 그 밖의 서버는 상세에서만 서버 이름을 읽기 좋게(앞머리 `claude_ai_`·`plugin_`을 떼고 `_`·`-`를 띄어 쓰고 이어 겹친 낱말은 하나로: `plugin_context7_context7` → "context7"), 요약·비공개면 "MCP". **덧붙이는 말**(`detail`, 상세에서만) = 서버별 동작 사전("페이지 이동", "화면 보기", 끝의 `_mcp`는 뗌) → 없으면 도구 이름을 띄어 씀("create issue"). **전체**(`text`) = 종류 + 덧붙이는 말. **좁은 곳**(`short`, 칩) = 종류·덧붙이는 말을 각각 14자로 자름. **요약 칩**(`summary`) = 한 동작인 말은 그대로, 서버·커넥터는 "브라우저 사용 중", 모르면 종류 말 "도구 사용 중".
  - 사전: 이 맥의 세션 기록에서 실제 호출이 많은 것부터(update_plan, wrap_up, 세션 관리 list_events, start_session, computer-use, 브라우저 …). 데스크톱 앱 `ccd_*`, `Claude_Browser`·`claude-in-chrome`(같은 동작 사전), `computer-use`, `terminal`, `scheduled-tasks`, `Claude_Code_iOS_Simulator`, `visualize`, `mcp-registry`, Docs 커넥터(`claude_ai_Claude_Docs`, 이 맥 데스크톱 앱의 커넥터 ID `1a59c906-…`)는 "문서".

  | 보이는 곳 | 전 (b03b2eb) | 후 (상세 / 요약) |
  |---|---|---|
  | 머리 위 상태 칩 (`Choreographer.pill`) | `MCP · ccd_turn · update_plan`, `MCP · Claude_Browser · navigate` | "할 일 목록 정리", "브라우저 페이지 이동" / "할 일 목록 정리", "브라우저 사용 중" |
  | 공용 구역 묶음 칩 | "화이트보드 · 3명 일하는 중" (이름 없음) | 그대로 |
  | 승인 대기 외침 풍선 | `mcp__computer-use__app_click 해도 돼요?` | "화면 조작 써도 될까요?", "새 세션 시작 해도 될까요?" / 이름 없이 "이거 해도 될까요?" (그대로) |
  | 직원 패널·인스펙터 "지금"·메뉴 드롭다운 (`Roster.detail`, 상세만) | 일하는 중 `ccd_turn · update_plan`, 승인 대기 `mcp__ccd_turn__update_plan · ccd_turn · update_plan` | "할 일 목록 정리", "터미널 읽기" / 없음 |
  | 현황 줄·인스펙터 타임라인·활동 기록 (`StatusLine.Words`) | "브라우저 navigate", 모르는 것 "create_issue" | "브라우저 페이지 이동", "my server create issue", "커넥터 create issue" / "브라우저", "MCP", "커넥터" |
  | 승인 대기 알림 본문 | "브라우저 navigate · 승인이 필요해요" | "브라우저 페이지 이동 · 승인이 필요해요" / "브라우저 · 승인이 필요해요" |
  | 미니 사무실 머리줄 | 상태만("승인 대기 12초째") | 그대로 |
  | 이벤트 로그 창(개발용) | 훅의 `tool_name` 원문 | 그대로 (훅 확인용이라 원문을 남김) |
- **표시 수준(§7.4):** 상세가 아니면(요약·비공개) 파일명·명령·검색어를 숨기고 도구 종류만 씁니다(`메인1 · Bash (12초째)`). 맡긴 일(위임 설명)과 에이전트 종류는 어느 수준에서도 쓰지 않습니다(에이전트 종류는 신원 카드에만).
- **구현:** `OfficeCore`의 `ActivityJournal`(사무실 전체 최근 400개, 사람·직함·폴더·**행**·시각·종류·결과)을 `OfficeEngine.handle`이 리듀서 비트로 채웁니다. 줄은 순수 함수 `StatusLine.make(state:journal:privacy:selected:folder:rows:hiddenRows:)` → `lines: [Line]`(최대 3, `Line` = 색·폴더·직함·`Segment`·화면 밖 표시). `Segment`는 진행 중 시작 시각(`since`), 끝난 때(`at`), 쉬기 시작한 때(`restingSince`)만 들고 있어 앱의 `StatusLineView`가 `TimelineView`로 1초마다 시간과 "잠든 중"을 붙입니다. 앱은 훅을 받을 때·고른 사람·디렉토리·표시 수준·사무실 영역 크기가 바뀔 때 줄을 다시 만듭니다(`AppModel.statusLine`).
- **높이:** 줄은 `SpriteView` 아래 형제 뷰이고, 사무실 영역(1180×748)은 줄어들지 않습니다. 창 높이에 66pt를 더합니다(M5(9) 창 고정, §10 표).

### 10.3 인스펙터와 더블클릭 이동 (M5(7), 2026-11-08)

M3의 신원 카드(사무실 창 오른쪽 위, Esc·✕·빈 곳 클릭으로 닫기)를 넓혀 처음 설계의 인스펙터 역할을 맡깁니다. 위쪽은 지금까지처럼 간결하고, 아래에 정보가 붙습니다.

- **누구:** 초상·직함·종류("직접 연 세션 · 메인", "서브에이전트 · 서브 (메인 호출)"), ✕.
- **소속 (메인이 아닐 때):** "메인1의 서브 ›" — 누르면 메인으로 선택이 바뀝니다.
- **에이전트 종류 (서브에이전트):** 화면 이름에는 쓰지 않고 여기에만. **제목 (세션 직원):** 데스크톱 세션 제목(표시 수준 상세일 때, `RosterRow.sessionTitle` 그대로).
- **행 / 폴더 / 지금 / 세션 / 어디서:** 폴더는 상세일 때만. "지금"은 상태 칩 + 경과 시간("12초째", 1초마다) + 세부(상세일 때). "어디서"는 "Claude 데스크톱 앱" 또는 터미널 이름 + **[앱으로]/[터미널로]** 버튼(예전 "앞으로" 버튼 대신, `AppModel.focusAgent` → `focusSession`). 갈 곳을 모르면 버튼 없음.
- **서브 N명 (메인일 때):** 같은 행의 서브(서브 세션·서브에이전트)를 작은 초상·직함·상태 칩으로. 누르면 그 서브로 선택이 바뀝니다.
- **최근 일:** 그 사람의 최근 일 최대 15줄을 시간 순서대로(새 일이 아래). "12초 전 · Edit auth.ts", 진행 중이면 "지금 · Bash npm test (12초째)". 승인 대기 노랑 형광펜, 실패·거부 빨강. 기본은 최근 3줄만, "모두 보기 (N)"로 펼침(`inspector.timelineExpanded`로 기억). 더 오래된 일이 있으면 "…". 기록이 없으면 "아직 기록이 없어요"(미리 출근한 쉬는 세션 등).
- **색:** 카드 배경은 창 배경색을 꽉 채움(반투명 재질은 다크 모드에서 밝은 사무실 위에 탁한 회색이 되어 소제목이 묻혔음, M5(7b) 화면 확인). 소제목·시각은 `.secondary`보다 진한 `primary` 68%.
- **길이:** 카드 폭 288. 창이 낮아 다 들어가지 않을 때만 카드 전체가 스크롤됩니다(`ViewThatFits`).
- **표시 수준:** 타임라인은 현황 줄과 같은 말이라 요약·비공개면 파일명·명령을 숨기고 도구 종류만. 맡긴 일·에이전트 종류는 타임라인에 쓰지 않습니다.
- **세션 패널:** 줄을 누르면 같은 인스펙터(고르기/다시 누르면 풀기), 더블클릭하면 그 세션으로 이동.

**더블클릭 이동과 한 번 클릭**

- 사무실 창: 첫 클릭에서 바로 고르고(인스펙터), 두 번째 클릭(`clickCount >= 2`)에서 그 세션의 앱·터미널을 앞으로. 기다림 없음.
- 세션 패널 줄: SwiftUI 탭 제스처에서 `NSApp.currentEvent.clickCount`로 가름. 한 번은 고르기/풀기, 두 번째 클릭은 고른 채로 이동(두 번 누르기 제스처를 따로 두면 한 번 누르기가 늦어져서).
- 미니 사무실: 예전에는 누르면 곧바로 미니를 숨기고 사무실 창을 열어 두 번째 클릭을 받을 수 없었습니다. 이제 **캐릭터를 누르면 더블클릭 간격(시스템 값, 최대 0.4초)만큼 기다려** 두 번째 클릭이 없으면 예전처럼 미니를 숨기고 사무실 창을 열어 그 사람을 고르고, 있으면 **미니는 그대로 두고** 그 세션의 앱·터미널로 갑니다(완료를 보여 주던 중이면 확인한 것으로 침). 빈 곳 클릭은 기다리지 않고 바로 사무실 창, 끌기는 패널 이동 그대로.
- 도움말: 캐릭터에 마우스를 올리면 뷰의 `toolTip`으로 "메인1 · 더블클릭하면 앱으로 이동"(미니는 "메인1 · 누르면 사무실 창 · 더블클릭하면 앱으로 이동"). 세션 패널 줄도 같은 문구를 붙입니다.

**구현:** 타임라인 가공은 OfficeCore의 순수 함수 `AgentTimeline.make(agent:state:journal:privacy:limit:)`가 합니다. 현황 줄의 고른 사람 흐름과 같은 묶기(`StatusLine.agentGroups`, 이어진 끝난 같은 도구)·같은 말(`StatusLine.Words.agentSegment`)을 쓰고, 줄마다 시각(묶음이면 마지막 기록이 시작한 때)과 진행 중이면 `since`를 붙입니다. 상대 시간 `AgentTimeline.ago`("방금"(5초 미만)·"12초 전"·"3분 전"·"2시간 전"·"3일 전"). 앱은 현황 줄과 같은 때(훅·선택·디렉토리·표시 수준·미리 출근) `AppModel.inspectorTimeline`을 다시 만들고, 카드의 `TimelineView`가 1초마다 상대 시간을 다시 그립니다. 이동은 `AppModel.focusAgent(_:)`, 미니는 `focusFromMini`. 버튼·도움말 문구는 `RosterRow.focusLabel`(데스크톱 세션 "앱으로", 아는 터미널 "터미널로").

**갈 곳 한 곳에서 (개선 6, 2026-11-11):** 이동할 수 있는지·버튼 문구·도움말·앞으로 가져올 앱은 OfficeCore의 `SessionDestination.resolve(hostSession:term:)`(`RosterRow.destination`·`canFocus`·`focusLabel`)가 정하고, 앱의 `SessionFocuser.focus`가 실제로 엽니다. 예전에는 메뉴가 `term`만 있으면 "터미널로" 버튼과 "tmux을(를) 앞으로" 도움말을 보여 줬지만 열 앱이 없어 아무 일도 없었습니다. 이제 모르는 `TERM_PROGRAM`(tmux·zed 등)이면 버튼·도움말·VoiceOver 동작을 보여 주지 않습니다. 메뉴 승인 대기 줄의 버튼·더블클릭, 알림 클릭도 `focusAgent`처럼 응답 확인(`acknowledge`)과 이벤트 로그("세션으로 이동 · 메인1: iTerm2")를 거치고, 갈 곳을 모르거나 앱을 열지 못하면 그 까닭도 로그에 남깁니다. 앞으로 가져오기는 `NSRunningApplication.activate()`(macOS 14 협력 활성화에서 거절될 수 있음) 대신 `NSWorkspace.openApplication(at:configuration:)`(`activates = true`)으로 합니다. VS Code 계열(VS Code·Insiders·Cursor)은 모두 `TERM_PROGRAM=vscode`이고 훅은 이 값만 보내므로(`X-Office-Term`) 구별할 수 없어, 후보 중 실행 중인 첫 앱(VS Code → Insiders → Cursor)을 고릅니다. 테스트 `Tests/OfficeCoreTests/SessionDestinationTests.swift`. 테스트 `Tests/OfficeCoreTests/AgentTimelineTests.swift`.


### 10.4 설정 정리 (M5(8), 2026-11-08)

탭은 **일반 · 연동 · 표시 · 미니 사무실 · 알림 · 효과음** 여섯 개입니다(아이콘 + 한국어 이름). 모든 탭이 `Form` + `.formStyle(.grouped)`이고, 항목마다 제목 아래 짧은 설명(`Footnote`, `DetailToggle`), 구역 아래 설명을 답니다. 색은 시스템 색(`.secondary`, 상태 점의 green·orange·red)만 써서 밝은·어두운 모드를 따릅니다. 마지막에 본 탭은 `settings.tab`에 기억하고, 사무실 창의 경고 띠 "연동 설정…"은 연동 탭으로 바꿔 엽니다(개선 6).

- **일반:** "로그인 시 실행" 토글은 `SMAppService.mainApp.register()`/`unregister()`. 상태는 켜짐 / 꺼짐 / 승인 필요(노랑) / 등록되지 않음이고, 승인이 필요하거나 실패하면 "시스템 설정 열기"(`SMAppService.openSystemSettingsLoginItems()`). 앱이 활성화될 때마다 상태를 다시 읽습니다(시스템 설정에서 승인하고 돌아왔을 때). 로컬(ad-hoc) 서명 앱이라 macOS가 승인을 따로 요구하거나 다시 설치한 뒤 꺼질 수 있다는 한계를 설명에 적고, `/Applications` 밖에서 실행 중이면 경고합니다. "사무실 조명"(M6(6), §8.2)은 시스템 모양 따라 / 해 질 녘~새벽 / 항상 낮 / 항상 밤 중 고르기와 지금 상태입니다. "앱 정보"에는 버전(`CFBundleShortVersionString (CFBundleVersion)`), 사무실 창 열기, 미니 사무실 켜기/끄기만 둡니다.
- **연동:** 맨 위 "훅 상태"는 한 줄 판정 + 다섯 항목(settings.json 등록, 훅 스크립트, 서버, 마지막 이벤트 "12초 전", 받은 이벤트 수(앱을 켠 뒤))이고 1초마다 다시 판정합니다. 판정은 OfficeServer의 순수 함수 `HookHealth.evaluate`(settings.json 못 읽음·서버 멈춤 = 오류, 설치 안 됨 = 안내, 스크립트 없음·실행 권한 없음·앱과 다른 버전 = "다시 설치" 권함, 이벤트 없음 = "세션을 다시 시작해야 와요", `disableAllHooks`·관리 설정의 `allowManagedHooksOnly` = 오류와 구체적인 문구, Claude Code 버전에 견줘 이벤트가 빠짐 = "다시 설치" 권함). 항목 끝에 "Claude Code"(버전)와, 막혀 있으면 "훅 실행"이 붙습니다. 관리 설정은 `/Library/Application Support/ClaudeCode/managed-settings.json`과 `managed-settings.d/*.json`을 읽을 수 있을 때만 봅니다. 메뉴 드롭다운 배너도 같은 두 경우(막힘, 이벤트 빠짐)를 보여 줍니다.
  - **고장이 보이게 (개선 6):** 서버 멈춤·settings.json 못 읽음·막힘(빨강)과 설치 안 됨·스크립트 낡음·이벤트 빠짐(주황) 가운데 가장 급한 하나를 OfficeServer의 `HookAlert.evaluate`가 고르고(정상이거나 이벤트가 아직 없을 뿐이면 없음), 세 곳이 같은 판정을 씁니다: **메뉴 배너**(자세한 문장 + [설치]/[다시 설치]/[연동 설정…]), **사무실 창 위쪽 띠**(30pt, 한 줄 + 같은 버튼 + "자세히…", 띠만큼 창이 높아짐), **메뉴바 아이콘**(오른쪽 위 느낌표 원, VoiceOver는 "Claude Office, 연동 문제: …"를 먼저 읽음). 미니 사무실에는 넣지 않습니다(머리줄이 상태·다른 메인 칩으로 차 있고, 미니가 보일 때도 메뉴바 아이콘이 늘 보임). 메뉴·띠·환영 창에서 설치하면 결과(성공이면 "이미 실행 중인 Claude Code 세션은 다시 시작해야 적용돼요", 실패면 까닭)를 닫을 때까지 보여 줍니다(`AppModel.installOutcome`). 테스트 `Tests/OfficeServerTests/HookAlertTests.swift`.
  - **첫 실행 안내 (개선 6):** 훅이 설치돼 있지 않고 스크립트도 없는 첫 실행에 작은 환영 창(무엇을 하는 앱인지 두 줄, [훅 설치], [사무실 창 열기], [닫기])을 한 번 엽니다. `MenuBarExtra` 드롭다운은 코드로 열 API가 없어 창으로 했습니다. 본 것은 `onboarding.welcomeShown`에 기억하고, 이미 훅이 설치된 사용자는 처음 켤 때 본 것으로 쳐서 열지 않습니다. 스크립트 상태는 `HookInstaller.scriptState()`(없음 / 실행 권한 없음 / 다른 내용 / 정상). 조작은 훅 설치·다시 설치, **제거…(확인 대화상자)**, **테스트 이벤트 보내기**, 서버 다시 시작. 포트는 앱을 켤 때 빈 포트를 골라 엔드포인트 파일에 적으므로(§4.2) 직접 고르는 칸은 두지 않고 보여 주기만 합니다.
- **테스트 이벤트:** 예전 "연결 확인"(출근 → 퇴근 두 이벤트)을 넓혀, 설치된 훅 스크립트를 실제로 실행해 `HookTestScenario.steps`의 짧은 시나리오를 보냅니다: SessionStart → UserPromptSubmit → Read → Stop → SessionEnd (약 11초, "Claude Office 테스트" 디렉토리). 스크립트 → 엔드포인트 → 서버 → 사무실 경로를 모두 지나고, 세션 id가 `claude-office-test-`로 시작하는 알림은 `HookTestScenario.withoutTestNotices`로 걸러 띄우지 않습니다(응답 완료 알림을 켜 둬도). 다 도착하면 "연결 확인 완료!", 덜 오면 몇 개가 왔는지와 할 일을 알려 줍니다. 도착한 수는 그 테스트 세션 id의 훅만 셉니다(그 사이 온 실제 훅은 세지 않음, 개선 9).
- **표시:** 표시 수준(상세 / 요약 / 비공개, 항목마다 예시가 있는 설명), 동작 줄이기, 사무실 창 오른쪽 패널 보이기(사무실 창 도구 막대와 같은 `office.showStaffPanel`).
- **미니 사무실은 따로 탭:** 표시 탭 안 구역으로 묶으면 한 탭이 표시 수준·동작 줄이기·패널·미니 네 묶음이 되어 기본 창 높이에서 스크롤이 생기고, 미니는 따로 떠 있는 창이라 설정 단위도 다릅니다. 탭을 나누면 표시 탭은 "무엇을 어떻게 보여 줄지"만, 미니 탭은 "작은 창 하나"만 다룹니다.
- **동작 줄이기:** `MotionSettings`(OfficeCore, `display.reduceMotion.followSystem` 기본 켬, `display.reduceMotion.always` 기본 끔). 판단은 `reducesMotion(systemReduceMotion:) = always || (followSystem && 시스템)`. 시스템 값은 `NSWorkspace.accessibilityDisplayShouldReduceMotion`, 바뀌면 `accessibilityDisplayOptionsDidChangeNotification`으로 바로 다시 적용합니다. 무대는 `StageConfig.reducedMotion`: `walk`가 길을 만들지 않고 도착할 자리로 바로 옮기며(앉기·다음 지시는 그대로 이어짐, 발소리 없음), `gesture`를 버립니다(하이파이브 반짝임도). 걷는 중에 켜면 그 자리로 옮기고 제스처를 멈춥니다(`Stage.setReducedMotion`). 사무실 창·미니 두 무대에 같이 적용합니다. 종이비행기·말풍선·표정은 그대로입니다.
- **설정 키 이전:** `SettingsMigration`(OfficeCore)이 앱을 켤 때 `settings.version`보다 새 단계만 돕니다. 1단계: `privacy` → `display.privacy`(새 키에 값이 있으면 새 값을 지킴), 쓰지 않는 `office.widenedTo1400` 삭제. 나머지 키(`mini.*`, `notify.*`, `sound.*`, `office.*`, `inspector.*`)는 그대로입니다.
- **설정 창 앞으로:** 메뉴바 앱(LSUIElement)은 `openSettings()` 뒤 활성화가 늦게 끝나 설정 창이 다른 앱 창 뒤에 깔리기 쉽습니다. 메뉴의 "설정…"과 설정 창의 `onAppear`에서 `SettingsWindow.bringToFront()`가 앱을 활성화하고, 0·0.1·0.3·0.6초에 설정 창(`com_apple_SwiftUI_Settings_window`)을 `makeKeyAndOrderFront` + `orderFrontRegardless`로 올립니다.
- **직원 꾸미기:** 하지 않습니다. 2026-11-09 사용자가 "지금도 충분하다"고 해서 M6 범위에서 뺐습니다(이름·외형 고정·색 바꾸기).
- **테스트:** `Tests/OfficeCoreTests/SettingsTests.swift`(이전·동작 줄이기·테스트 시나리오), `Tests/OfficeServerTests/HookHealthTests.swift`, `Tests/OfficeStageTests/StageTests.swift`의 "무대: 동작 줄이기".

### 10.5 손쉬운 사용 (M6(7), 2026-11-09)

점검표(영역 × VoiceOver·키보드·대비·동작 줄이기·색 의존)는 노트 `m6-7-review.md`에 있습니다. 읽을 문구는 모두 OfficeCore `AccessibilityText`(순수 함수, `AccessibilityTextTests`)가 만들고, 화면은 붙이기만 합니다.

- **사무실 장면 VoiceOver:** SKView(`AccessibleSKView`, 사무실 창 `OfficeSKView`·미니 `FirstMouseSKView` 공통)가 묶음 하나("사무실, 2행 5명")이고, 그 안에 사람마다 `CharacterAccessibilityElement`(역할 "직원", 버튼).
  - 읽는 순서는 `SceneNavigation.rows`(OfficeStage): 행(위에서부터) → 책상(왼쪽부터). 쉬러 가 걷거나 소파에 앉아도 자기 행·책상 자리로 셉니다.
  - 문구: "메인1, claude-office, 편집 중, Stage.swift"(이름, 디렉토리, 상태, 상세). 상세는 표시 수준이 "상세"일 때만이고, 답변 필요·새 응답·승인 대기·정리 중은 상태 이름 그대로. 서브는 끝에 "메인1 호출". 고른 사람은 값 "선택됨".
  - 행 끝 "+N"은 글자 요소 "claude-office 행, 화면에 못 보여 준 2명 더 있음", 행이 모자라 통째로 숨긴 행은 맨 끝에 "화면에 못 보여 준 행 1개: docs 메인3 2명".
  - 동작: 누르기(VO-Space) = 고르기(미니는 사무실 창을 열고 고르기), 확인과 동작 메뉴 "앱으로 이동"/"터미널로 이동" = 그 세션으로 이동.
  - **그리기 빈도를 건드리지 않음:** 요소는 사람마다 한 번 만들어 다시 쓰고, 이름·위치는 VoiceOver가 물을 때(`accessibilityLabel()`·`accessibilityFrame()`)만 지금 `Roster`와 노드 위치로 셉니다. 사람이 오가거나 "+N"이 바뀌면 `layoutChanged`, 목록이 바뀌어 문구가 달라진 요소에는 `titleChanged`(둘 다 VoiceOver가 켜져 있을 때만). 대기 CPU는 그대로(미니 1.06%, 사무실 창 1.34%).
- **키보드 (사무실 창):** 창을 열면 장면이 초점을 받고(초점 테두리), ←→·Tab ⇧Tab 앞뒤 사람, ↑↓ 옆 행의 가장 가까운 책상, Return·Enter 그 세션으로 이동, Esc 고르기 풀기(창 단위 감시). Tab은 마지막 사람을 넘으면 다음 조작으로 초점을 넘기고(⌃Tab·⌥Tab은 바로 넘김), 세션 목록은 Tab 한 자리로 ↑↓ 고르기(고른 줄이 보이게 스크롤)·Return 이동. 키보드로 고르면 VoiceOver 커서도 따라갑니다(`focusedUIElementChanged`). 고르면 0.5초 동안 30fps로 그려 외곽선·▼가 늦게 나오지 않게 합니다.
- **나머지 라벨:** 직원 패널·메뉴 줄은 한 문장(얼굴·칩·부제를 합침), 행 머리·소제목은 머리글, 상태 칩 "상태: 승인 대기", 현황 줄은 "실시간 현황" 하나에 세 줄을 값으로("화면 밖"을 말로), 인스펙터 "인스펙터: 메인1"·"인스펙터 닫기"·"소속: 메인1의 서브", 디렉토리 팝업 "디렉토리", 미니 머리줄 "미니 사무실 머리줄"·칩 "메인2, 답변 기다림", 메뉴바 아이콘 "Claude Office, 승인 대기 1명, 일하는 중 2명, 쉬는 중 3명"(상태 점의 색을 말로). 장식 아이콘은 숨김. 메뉴 드롭다운에 ⌘O·⌘L·⌘,·⌘Q.
  - **M6(7b) 접근성 API로 확인한 뒤 고침:** 미니 머리줄은 묶기만 하고 라벨을 덮어써 화면 문구와 칩을 읽지 않았습니다(AXUnknown, 값 없음). 이제 정적 텍스트 한 요소에 라벨 "미니 사무실 머리줄", 값 = 화면 문구 + "다른 메인: 메인2, 답변 기다림 · 메인3 · 외 1개"(`AccessibilityText.miniHeader`)이고, 값이 화면과 같은 시각을 쓰도록 칩까지 `TimelineView` 안에 둡니다. 현황 줄도 정적 텍스트 역할로 바꿨습니다. `.help`는 `.accessibilityElement(children: .combine)` **뒤에** 붙입니다(앞에 붙이면 안쪽 Text마다 붙어 인스펙터 "최근 일" 줄의 AXHelp가 두 번 겹쳤음).
- **안내:** `AccessibilityAnnouncer`가 승인 대기·답변 필요가 새로 생길 때 한 번 "메인1 승인 대기, claude-office"를 높은 우선순위로 안내합니다(같은 대기는 한 번, 앱을 켤 때 이미 기다리던 것은 안내하지 않음). 그 종류 macOS 알림이 켜져 있고 허용돼 있으면 VoiceOver가 알림을 읽으므로 안내하지 않습니다.
- **대비 증가:** `NSWorkspace.accessibilityDisplayShouldIncreaseContrast`를 따라 장면은 상태 칩 테두리(낮 흰색, 밤 흰 85%, 1.5pt), "?" 풍선 테두리(낮 잉크, 밤 흰색), ✉ 원 테두리 2.6pt, 명패·행 표지(행 색 칩)·"+N" 테두리 2.2pt(`OverlayOptions.highContrast`, `OfficeArt.layers(contrast:)`, 가구는 한 번 다시 구움). SwiftUI 칩은 파스텔을 불투명하게 하고 진한 테두리, 미니 칩은 잉크 테두리. 밤 가구 팔레트는 그대로입니다.
- **미니 사무실 키보드:** 포커스를 빼앗지 않는 떠 있는 패널이라 키보드 초점을 받지 않습니다(그대로 둠). VoiceOver로는 읽고 누를 수 있습니다.

---

## 11. 효과음

### 11.1 원칙

- **작고 아기자기하게:** 길이 0.05~0.6초, 기본 음량 35%. 실로폰, 마림바, 오르골처럼 부드러운 톤만 씁니다. 날카로운 고음, 경고음, 긴 소리는 쓰지 않습니다.
- **종류별로 켜고 끕니다.** 전체 음소거와 전체 음량은 따로 있습니다.
- **알림성과 장식성을 구분합니다.** 놓치면 안 되는 소리(승인 요청, 완료)는 사무실이 안 보여도 울리고, 분위기용 소리는 사무실이 화면에 보일 때만 울립니다.
- **모두 직접 합성합니다.** 녹음 파일이나 외부 음원을 쓰지 않아 라이선스 문제가 없습니다.

### 11.2 효과음 목록

| 설정 항목 | 소리 | 언제 | 기본값 | 구분 |
|---|---|---|---|---|
| 승인 요청 | **똑똑** (나무 노크 2번) | 권한 승인 대기가 시작될 때. 30초마다 최대 2회 더 | 켬 | 알림 |
| 입력 대기 | **뾰롱** (부드러운 2음 하강) | Claude가 응답을 마치고 내 입력을 기다릴 때 | 켬 | 알림 |
| 작업 완료 | **띠리링** (실로폰 3음 상승) | 팀장 응답 완료(Stop). 팀원 보고(SubagentStop)는 더 짧은 2음 | 켬 | 알림 |
| 말풍선 | **톡 + 짧은 음절 블립 2~4개** | 말풍선이 뜰 때 (잡담 제외) | 켬 | 장식 |
| 출근·퇴근 | **딸랑** (작은 문 종) | 세션 시작·종료, 팀원 출근·퇴근 | 켬 | 장식 |
| 오류 | **뿅?** (낮은 음이 살짝 내려감) | 툴 오류 | 켬 | 장식 |
| 잡담 | 아주 작은 블립 | 휴게실 속삭임 | 끔 | 장식 |
| 발소리 | **톡톡** | 캐릭터가 걸을 때 | 끔 | 장식 |
| 타이핑 | 아주 작은 키보드 소리 | 편집 중 | 끔 | 장식 |

### 11.3 재생 규칙

- **전체 음소거:** 설정과 메뉴바 드롭다운에서 바로 켜고 끕니다.
- **전체 음량:** 0~100%, 기본 35%. 각 항목에는 미리 듣기 버튼이 있습니다.
- **장식성 소리:** 미니 사무실이나 메인 창이 화면에 보일 때만 재생합니다.
- **집중 모드 존중** (기본 켬): macOS 집중 모드가 켜져 있으면 알림성 소리도 끕니다. 시각 알림은 그대로 둡니다(뜰지는 macOS 집중 모드 규칙). M5(3): 공개 API `INFocusStatusCenter`로 읽습니다. 사용자가 "집중 모드 상태 읽기"를 허용해야 하고(알림 권한을 물은 뒤 이어서, 또는 설정 → 알림 탭에서), 허용하지 않았거나 읽을 수 없으면 집중 모드가 아닌 것으로 보고 평소대로 울립니다. 켜기/끄기는 `sound.respectFocus`.
- **연속 재생 제한:** 같은 항목은 최소 간격을 둡니다(말풍선 0.4초, 완료 2초, 출근 1초). 동시에 울리는 소리는 최대 3개입니다.
- **우선순위:** 승인 요청 > 입력 대기 > 작업 완료 > 오류 > 나머지. 슬롯이 꽉 차면 낮은 소리부터 생략합니다.

### 11.4 캐릭터 목소리 (말풍선 블립)

- 직원마다 기본 음높이가 있습니다. 프로필 키의 해시로 5단계 중 하나를 고르며, 고정 직원은 항상 같은 목소리입니다.
- 말풍선 글자 수에 따라 블립을 2~4개 재생하고, 블립마다 ±2반음 범위에서 무작위로 음을 바꿉니다.
- 단어를 흉내 내는 음성 합성은 하지 않습니다. 짧은 톤만 씁니다.

### 11.5 구현

- `OfficeCore`에 `SoundCue`(무엇을 울릴지)와 `SoundRecipe`(파형, 음 목록, 엔벨로프)를 **데이터로** 정의합니다. 리눅스에서도 테스트할 수 있습니다.
- 연출 엔진은 `Directive.sound(SoundCue)`를 내보내고, 앱의 `SoundPlayer`가 설정(켜짐 여부, 음량, 연속 재생 제한)을 확인한 뒤 재생합니다.
- 앱이 시작될 때 레시피로 `AVAudioPCMBuffer`를 미리 합성해 둡니다. 재생은 `AVAudioEngine` + `AVAudioPlayerNode` 4개 풀, 캐릭터별 음높이는 `AVAudioUnitTimePitch`를 씁니다.
- 설정은 `UserDefaults`에 `sound.enabled`, `sound.volume`, `sound.<항목>.enabled`로 저장합니다.
- [스타일 미리보기](preview/index.html)의 효과음 섹션은 같은 레시피를 Web Audio로 들려주는 시안입니다.

---

## 12. 보안과 배포

### 12.1 로컬 서버 보안

- `127.0.0.1`에만 바인딩합니다. 외부 네트워크에서는 접근할 수 없습니다.
- 모든 요청에 `X-Office-Token`을 검증합니다. 토큰은 앱이 실행될 때마다 새로 만들어 `endpoint` 파일(권한 600)에 기록합니다.
- `Origin` 헤더가 있는 요청은 거부합니다. 웹 페이지가 브라우저를 통해 로컬 서버를 호출하는 공격(CSRF, DNS 리바인딩)을 막기 위해서입니다.
- 본문 크기는 1MB로 제한하고, JSON만 받습니다. (올리려면 curl이 1MB 넘는 본문에 붙이는 `Expect: 100-continue`에 답해야 합니다.)
- 연결 하나는 모두 합쳐 3초 안에 끝나야 하고(넘으면 408, `recv`마다가 아니라 전체), 동시에 32개까지 받습니다(넘으면 503). `accept`가 실패하면(파일 서술자 바닥 등) 0.1초 쉽니다. 머리줄을 다 받으면 본문을 기다리기 전에 Origin·경로·메서드·토큰·Content-Type부터 검사합니다(개선 7).
- 거절한 요청 수는 상태 코드별로 세어 설정 → 연동의 "거절한 요청"에 보여 줍니다(앱을 켠 뒤).
- 받은 데이터는 메모리에만 두고(세션당 최근 1,000건), 디스크에는 직원 프로필과 설정만 저장합니다.

### 12.2 배포

- **샌드박스를 쓰지 않는 앱**입니다. `~/.claude`를 읽고 `settings.json`을 수정해야 하기 때문입니다. 따라서 App Store에는 내지 않습니다.
- 1단계: **소스 빌드** (`make install`). 연회비가 필요 없습니다.
- 2단계(선택): Developer ID 서명 + 공증, DMG, Sparkle 자동 업데이트, Homebrew Cask
- 앱 이름에 "Claude"가 들어가므로, 불특정 다수에게 공개 배포할 때는 Anthropic의 상표 사용 정책을 먼저 확인합니다. 본인용과 소스 빌드 단계에서는 해당 없습니다.

---

## 13. 저장소 구조

```
claude-office/
├─ Package.swift                    # OfficeCore 라이브러리 + 테스트 + 도구 (Linux 빌드 가능)
├─ Sources/
│  ├─ OfficeCore/
│  │  ├─ Support/      JSONValue(키 순서 보존 파서), StableHash, SeededRandom
│  │  ├─ Hooks/        HookParser, HookSettingsEditor(settings.json 병합), ClaudeVersion, AgentDefinition, HookTestScenario(테스트 이벤트)
│  │  ├─ Model/        OfficeEvent, ToolCall/ToolCatalog, Agent/Team/AgentProfile/Appearance, AppearanceAllocator(겹치지 않는 외형),
│  │  │                OfficeState(리듀서) + 확장 파일: +ImplicitEnd(암묵적 종료 §5.3), +Cues(배지 판정), +Residents(데스크톱 세션 맞추기),
│  │  │                +Rooms(행·책상 배정), +Members(서브에이전트) (개선 11)
│  │  ├─ Engine/       Choreographer, Directive, OfficeEngine(진입점)
│  │  ├─ Dialogue/     DialogueBook, PrivacyLevel, Redactor(민감 정보 가리기)
│  │  ├─ Sound/        SoundCue/SoundGroup, SoundRecipe/SoundLibrary/SoundRenderer(합성), SoundPolicy
│  │  ├─ Settings/     SettingsStore, SettingsMigration(설정 키 이전), MotionSettings(동작 줄이기)
│  │  └─ Resources/    dialogue.ko.json
│  ├─ OfficeServer/    # 로컬 훅 서버(BSD 소켓, macOS·Linux), 훅 스크립트(리소스), HookInstaller, EndpointFile, HookHealth(훅 상태 판정)
│  ├─ OfficeStage/     # 배치·길찾기, 무대(연출 지시 실행·말풍선 규칙), OfficeFloor(보일 사람 고르기), MiniOffice(미니 사무실 영역·보여 줄 행), Overlay(말풍선·칩 배치), Art(그림 데이터), SVG 렌더러
│  └─ office-sim/      # run(연출 타임라인), sounds(WAV), serve(헤드리스 서버+엔진), replay(앱으로 시나리오 전송), snapshot(SVG), icon(앱 아이콘 SVG)
├─ Scenarios/          # office-sim용 시나리오 (JSON Lines)
├─ Tests/OfficeCoreTests/
│  └─ Fixtures/
│     ├─ synthetic/    # 2.1.318 훅 스키마 기준 합성 픽스처
│     └─ captured/     # M0에서 수집한 실제 훅 페이로드 (export 결과)
├─ App/                             # macOS 전용 (Xcode 필요)
│  ├─ project.yml                   # XcodeGen 설정 → ClaudeOffice.xcodeproj 생성
│  ├─ Sources/         # M2: ClaudeOfficeApp(MenuBarExtra), AppModel, MenuContentView, SettingsView,
│  │                   #     EventLogView, Support(Palette, TerminalFocuser)
│  │                   # M3: OfficeScene, StageStore(무대 저장소), CharacterNode, AgentCard, StaffPanel, CharacterPortrait
│  │                   # M4: ArtNodes(도형 → SpriteKit 노드, OverlayNode: 말풍선·칩·아이콘), SoundPlayer, 설정 효과음 탭
│  │                   # M5(3): Notifier(알림·DesktopAppFocuser·FocusDetector), 설정 알림 탭, 메뉴바 상태 점
│  │                   # M5~: MiniOfficePanel
│  │                   # M5(8): LoginItem(로그인 시 실행·SettingsWindow), 설정 일반·연동·표시·미니 탭
│  └─ Assets.xcassets/ AppIcon.appiconset (M6(3), make icon으로 만든 PNG)
├─ .github/workflows/test.yml     # `make test`만 도는 CI (macOS 러너, 개선 11). 앱은 로컬에서 `make app`
├─ scripts/
│  ├─ capture-hook.sh              # M0: 실제 페이로드를 이벤트마다 파일로 저장
│  ├─ capture.py                   # M0: 수집 훅 설치·제거, 구조 리포트, 픽스처 내보내기
│  ├─ perf*.sh                     # M6(1): 성능 측정
│  └─ make-app-icon.sh, render-icon.swift  # M6(3): 앱 아이콘 PNG 만들기 (make icon)
├─ docs/
│  ├─ DESIGN.md                    # 이 문서
│  ├─ M0-capture.md                # 훅 페이로드 수집 안내
│  └─ preview/index.html           # 스타일 미리보기
└─ Makefile                        # bootstrap / test / app / install / uninstall
```

**Makefile 대상**

| 대상 | 내용 |
|---|---|
| `make test` | `swift test` (OfficeCore, Linux에서도 실행 가능) |
| `make demo` | `office-sim`으로 `Scenarios/delegation.jsonl`의 연출 타임라인 출력 |
| `make sounds` | 효과음을 `build/sounds/*.wav`로 렌더링 |
| `make icon` | (M6(3), macOS) 앱 아이콘 PNG를 `App/Assets.xcassets/AppIcon.appiconset`에 다시 만들기 (§9.5) |
| `make bootstrap` | (M2) `brew install xcodegen` 후 프로젝트 생성 |
| `make app` / `make install` | (M2) `xcodebuild`로 Release 빌드 / `/Applications`에 복사 |

---

## 14. 개발 방법과 테스트

### 14.1 작업 위치

| 작업 | 위치 |
|---|---|
| OfficeCore (파서, 리듀서, 연출 엔진, 대화) | 클라우드 세션(리눅스)에서도 가능 |
| SwiftUI, SpriteKit, AppKit 코드 작성 | 어디서든 작성할 수 있지만, **빌드와 확인은 맥에서만** 가능 |
| UI 다듬기, 애니메이션 튜닝 | 개발 노트북의 로컬 Claude Code + Xcode |

### 14.2 테스트 전략

- **단위 테스트 (swift-testing):** 픽스처 JSON → `OfficeEvent` 파싱, 리듀서 상태 전이, 깜빡임 방지 규칙(가짜 시계), 대화 템플릿 치환, 민감 정보 가리기, 훅 설치기의 병합·제거 멱등성
- **시나리오 재생:** `office-replay scenario.jsonl --speed 2`로 녹화한 세션을 앱에 다시 보냅니다. Claude Code 없이도 화면을 확인할 수 있습니다.
- **데모 모드:** 앱 안에서 가짜 이벤트를 생성하는 디버그 메뉴
- **수동 점검표 (맥):** 전체화면 IDE 위 표시, Space 전환, 다크 모드 전환, 동작 줄이기, 앱 종료 상태에서 Claude Code 정상 동작
- **CI (개선 11):** `.github/workflows/test.yml`이 푸시·PR마다 macOS 러너에서 `make test`만 돌립니다. 앱 계층(`App/`)은 테스트가 없고 Swift 5 모드·동시성 검사 최소라 CI에서 빌드하지 않습니다(`make app`으로 로컬 확인).
- **정리할 때의 기준선 (개선 11):** 동작을 바꾸지 않는 정리는 `make snapshot`의 SVG와 `make demo` 출력이 바이트까지 같은지로 확인합니다(두 번 돌려도 같은 결과가 나옵니다).

---

## 15. 마일스톤

| 단계 | 내용 | 완료 기준 |
|---|---|---|
| **M0** 준비 ✅ | 수집 도구(`scripts/capture.py`), **실제 페이로드 수집** (사용자 맥, [안내](M0-capture.md)), 저장소 골격 | 2.1.318 실제 리포트·집계로 §4 필드와 서브에이전트 유형 확정 |
| **M1** 코어 ✅ | 이벤트 모델, 파서, 리듀서, 연출 엔진, 대화 템플릿, 효과음 레시피·합성·정책, 단위 테스트 74개, `office-sim` | `swift test` 통과 (Swift 6.2.3, Linux) |
| **M2** 앱 뼈대 ✅ | 메뉴바 앱, HookServer, 텍스트 목록 UI, 훅 설치기, 이벤트 로그 창, `office-sim serve`/`replay` | 실제 Claude Code 이벤트가 메뉴바 목록에 실시간 표시 ([빌드 안내](M2-build.md)) |
| **M3** 사무실 ✅ | 맵, 가구, 캐릭터 리그, 길찾기, 자리 활동, 사무실 창 | 출근, 업무, 퇴근 흐름이 화면에 보임 ([장면 예시](m3/)). 맥에서 관찰 시나리오 replay로 확인 |
| **M4** 표현 ✅ | 표정 10종, 제스처 12종, 말풍선 5종, 대화 스크립트, **효과음** | 위임, 승인 대기, 완료 보고 연출과 소리 동작 ([장면 예시](m4/)). 맥에서 시나리오 replay로 확인 |
| **M4.5a** 세션 판별과 직함 ✅ | 데스크톱 세션 정보로 방 판별(폴더 규칙 대체), 팀장·파트장 번호·승진, 빈 방 정리, 워크트리 합침, 이름 중복 수정 | 단위 테스트, 맥에서 실제 데스크톱 세션 직함 확인 (2026-11-08, 파트장1·2 표시 확인) |
| **M4.5b** 방 배치 ✅ | 팀장실·파트 칸, 왼쪽 휴게 열·안마 의자, 창가 리서치 데스크, 서버랙 제거(책상에서 긴 명령 대기)·탕비 코너, 말풍선·명패 단위, 공용 구역 넘침·칩 묶기, 맵 폭 1120 | 단위 테스트, 혼잡 시나리오 스냅숏 ([장면 예시](m4.5/)). 맥 화면 확인은 사용자 몫 |
| **M5(1)** 행 배치와 디렉토리 선택 | 메인·서브 직함, 메인마다 한 행(빈 책상 없음, 언제나 3행까지), 공용 공간 위쪽(3인용 소파 둘·안마 의자 둘, 정원 액자, 프린터), 팀장실·칸·리서치 데스크·책장 제거, 배율 1 고정·넘침 숨김(+N), 둘레 여백, 패널 위 디렉토리 드롭다운 + 아래 세션 | 단위 테스트, 혼잡 시나리오 스냅숏 ([장면 예시](m5/)). 맥 화면 확인은 사용자 몫. 다음: 사무실 아래 실시간 현황 줄 |
| **M5(2)** 실시간 현황 줄 | 사무실 아래 한 줄: 고른 사람의 도구 흐름, 아니면 고른 디렉토리의 최근 일 (§10.2) | 단위 테스트. 맥 화면 확인은 사용자 몫 |
| **M5(3)** 알림 | 승인 대기 알림(한 번만, 풀리면 지움, 표시 수준별 문구), 응답 완료 알림(기본 끔), 알림 클릭 → 데스크톱 앱·터미널·캐릭터 선택, 메뉴바 상태 점·숫자, 설정 알림 탭, 집중 모드 중 효과음 줄이기 (§10 알림, §11.3) | 단위 테스트(`NotificationPlannerTests`), `make notify-demo`. 맥 화면 확인은 사용자 몫 |
| **M5(4)** 미니 사무실 | 화면 구석 패널(390×200 고정): 메인 1명 + 쉬지 않는 서브 2명을 배율 1로(휴게 공간 없음, 쉬기는 책상에서), 보여 줄 메인은 답변 필요(승인·질문·계획 승인) → 완료(10분·확인 전) → 가장 마지막에 요청, 머리줄(상태·다른 메인 칩), 어디든 누르면 미니를 숨기고 사무실 창, 디스플레이마다 위치 기억·가장자리 붙이기, 메뉴바·설정 켜기/끄기·투명도 (§10.1). v2: 첫 구현(한 행 + 휴게 공간, 폭 조절)을 화면 확인 뒤 줄임 | 단위 테스트(`MiniOfficeTests`), `office-sim snapshot --mini`. 맥 화면 확인은 사용자 몫 |
| **M5(5)** 데스크톱 세션 미리 출근 | 앱을 켤 때·5초마다 데스크톱 앱에 열린 세션을 쉬는 중으로 조용히 앉힘, 훅이 오면 같은 캐릭터, 보관하면 퇴근 (§5.2) | 단위 테스트(`ResidentTests`, `DesktopResidentTests`, `ResidentStageTests`). 맥 화면 확인은 사용자 몫 |
| **M5(6)** 겹치지 않는 외형 | 사무실 안 사람끼리 머리 모양·머리색·상의색·소품 중 2군데 이상 다른 얼굴 (§9.4) | 단위 테스트(`AppearanceAllocatorTests`), 스냅숏. 맥 화면 확인은 사용자 몫 |
| **M5(7)** 인스펙터와 더블클릭 이동 | 신원 카드를 인스펙터로 넓힘(소속·서브 목록, 최근 일 타임라인, [앱으로]/[터미널로]), 사무실 창·미니·세션 패널에서 캐릭터 더블클릭 → 그 세션의 앱·터미널, 마우스 올리면 도움말 (§10.3) | 단위 테스트(`AgentTimelineTests`). 맥 화면 확인은 사용자 몫 |
| **M5(8)** 설정 정리 | 일반 탭(로그인 시 실행, 앱 정보), 연동 탭 훅 상태·테스트 이벤트(가짜 세션, 알림 없음)·제거 확인, 표시 탭(표시 수준·동작 줄이기·오른쪽 패널), 미니 사무실 탭, 동작 줄이기(순간이동·제스처 생략), 설정 키 이전, 설정 창 앞으로 (§10.4) | 단위 테스트(`SettingsTests`, `HookHealthTests`, 동작 줄이기 무대 테스트). 맥 화면 확인은 사용자 몫 |
| **M5** ✅ 편의 | M5(1)~M5(8) | 하루 동안 실사용 |
| **M6(4)** 답변 필요·확인 안 함 | 응답을 끝낸 세션의 "?"(자리에서 기다림)와 ✉(쉬면서 배지), 데스크톱 앱 응답 요약·`lastFocusedAt`·Stop 마지막 문장으로 판정, 현황·미니 순서 (§6.11). M6(4c): 답변 대기 알림(응답마다 한 번, 설정 토글) | 단위 테스트(`SessionCueTests`, `NotificationPlannerTests`), 스냅숏, `make notify-demo`. "?" 모양은 사용자 확인(2026-11-09), 나머지 맥 화면 확인은 사용자 몫 |
| **M6(6)** 밤 조명 | 저녁 조명: 가구만 밤 팔레트, 밤 창·스탠드, 사람 있는 책상만 불빛, 발밑 빛 웅덩이·칩 테두리, 미니 머리줄 밤 톤, 0.6초 크로스페이드, 설정 → 일반 "사무실 조명"(시스템 따라 기본) (§8.2) | 단위 테스트(`LightingTests`, `LightingModeTests`), `office-sim snapshot --night`, perf.sh. 맥 화면 확인은 사용자 몫 |
| **M6(7)** 손쉬운 사용 | 사무실 장면 캐릭터 VoiceOver 요소(행 → 책상 순서, "+N", 누르기 고르기·동작 이동), 사무실 창 키보드(←→ Tab ↑↓ Return Esc, 세션 목록 ↑↓), 패널·칩·현황 줄·인스펙터·미니·메뉴바 라벨, 승인 대기·답변 필요 안내, 대비 증가 테두리 (§10.5) | 단위 테스트(`AccessibilityTextTests`, `SceneNavigationTests`, `ContrastTests`), perf.sh. VoiceOver·키보드 화면 확인은 사용자 몫 |
| **M6(8)** 폴더 표지 시인성 | 메인 책상 밑 폴더 이름 표지를 행 색 칩으로: 9pt 보통 → 10.5pt 굵게, 높이 16 → 20, 행 색 바탕(밤에도 섞지 않음), 색 점 대신 폴더 아이콘, 모서리 6(상태 칩 알약과 구분), 굵은 글자 폭으로 말줄임 | 단위 테스트(`RowSignTests`, `ContrastTests`), 설치 앱 캡처, perf.sh |
| **M6(10)** 미니 끝까지 붙이기 | 미니 패널의 가장자리 여백 16pt → 0(기본 위치·40pt 안 붙이기·켤 때 저장 자리). 둥근 모서리 유지 | 설치 앱에서 창 bounds 측정 |
| **M6(11)** 미니 오른쪽 클릭 메뉴 | 사무실 창 열기·위치(네 구석)·투명도(6단계, 마우스를 올리면 진하게)·설정·끄기·종료. 직원 위에서는 이름·상태와 "사무실 창에서 이 직원 보기"·"앱으로/터미널로 가기"를 더함. Ctrl+클릭·VoiceOver 메뉴 보기 | 설치 앱에서 AX 덤프·캡처, 메뉴 열린 채 ⌘O·⌘,·⌘Q |
| **M6(15)** 고른 직원 표시 | 발밑 팀 색 고리(책상·소파·안마 의자에 가려짐) → 몸 둘레 외곽선(밝은 테 + 팀 색 테, 부위마다 실루엣을 z −0.01·−0.02에, 대비 증가면 잉크 테 −0.03) + 머리 위 팀 색 ▼(오버레이 층, 칩 위, 말풍선은 ▼ 위). 밤에는 밝은 테를 #FFF3D0으로. 미니에는 없음 | 단위 테스트(`SelectionMarkerTests`), `office-sim snapshot --select 이름 [--contrast]`, 설치 앱 캡처(낮·밤, 책상·소파·안마 의자) |
| **M6** 다듬기 | 야간 모드, 성능 목표 달성, 접근성, `make install` 배포 (직원 꾸미기는 뺌) | §8.3 목표 충족 |

---

## 16. 위험 요소와 대응

| 위험 | 대응 |
|---|---|
| Claude Code 업데이트로 훅 페이로드가 바뀜 | 관대한 파서, 알 수 없는 필드 무시, 버전별 픽스처 테스트 |
| 서브에이전트 내부 활동을 누가 했는지 알 수 없음 | 2.1.318부터는 `agent_id`로 해결. 구버전은 §4.4 대비책으로 처리 |
| 효과음이 거슬려서 꺼버림 | 기본 음량 35%, 장식성 소리는 일부만 기본 켬, 연속 재생 제한, 항목별 토글 |
| 툴 호출이 너무 잦아 화면이 정신없음 | §6.3 깜빡임 방지 규칙, 데모 시나리오로 튜닝 |
| 직접 그린 그래픽의 완성도 | 종이인형 리그로 에셋 수를 최소화. 미리보기로 스타일을 먼저 합의하고, 나중에 디자이너 에셋으로 교체할 수 있게 부위 규격을 고정 |
| 리눅스에서 UI를 빌드할 수 없음 | 코어/UI 분리, UI 작업은 맥 로컬 세션에서 |
| 화면 공유 중 정보 노출 | §7.4 표시 수준, 프롬프트 비표시, 민감 문자열 가리기 |

---

## 17. 결정 기록

| 날짜 | 항목 | 결정 |
|---|---|---|
| 2026-11-06 | 캐릭터 단위 | 세션 = 팀장, 서브에이전트 = 팀원, 직접 정의한 에이전트 = 고정 직원 |
| 2026-11-06 | 사무실 구성 | 한 사무실 + 프로젝트별 팀 구역 |
| 2026-11-06 | 상호작용 | 보기 + 알림 + 상세 이동 (승인·지시는 v2 검토) |
| 2026-11-06 | 에셋 | 그래픽·효과음 모두 직접 제작 |
| 2026-11-06 | 앱 이름 | Claude Office |
| 2026-11-06 | 캐릭터 말투 | 해요체 통일 |
| 2026-11-06 | 효과음 | 작고 아기자기한 합성음, 항목별 켜기·끄기 |
| 2026-11-06 | 미니 사무실 | 오른쪽 아래 기본, 크기 자유 조절 |
| 2026-11-08 | 사무실 단위 | 프로젝트 폴더별 팀 → **메인 세션 단위의 방**. 메인 세션 = 팀장, 같은 방의 다른 세션 = 파트장(1명이면 "파트장", 여럿이면 "파트장1·2"; 번호는 출근 때 고정, 빈 번호 재사용), 서브에이전트 = 파트원 |
| 2026-11-08 | 방 판별 | 데스크톱 앱 세션 정보 파일(`cliSessionId`, `spawnedFrom`)을 읽기만 함. 훅 헤더 `X-Office-Host-Session`. 정보가 없거나 형식이 바뀌면 "같은 폴더(워크트리 합침)에 먼저 온 세션 = 팀장" |
| 2026-11-08 | 같은 폴더의 다른 메인·CLI 세션 | 각자 방이 아니라 같은 폴더 방에 파트장으로 합류 |
| 2026-11-08 | 메인 세션이 먼저 끝나면 | 방은 남은 세션이 있는 동안 유지, 가장 먼저 온 파트장이 팀장으로 승진. 사람이 모두 떠난 방은 정리 |
| 2026-11-08 | 구현 순서 | M4.5a 세션 판별·직함 → M4.5b 방 배치(팀장실·파트 칸·휴게 열·안마 의자·창가 리서치 데스크) → M5(1) 행 배치와 메인 선택기 → 사무실 아래 실시간 현황 줄 |
| 2026-11-08 | 방 배치 | 왼쪽 위 팀장실(유리 칸막이·출입구) + 오른쪽 파트 칸(책상 4개, 한 줄 2칸). 0번 칸 = 팀장 직속 파트, 다음 칸부터 파트장1·2. 넘치면 빈 칸 책상을 빌리고, 칸이 다 차면 아래로 줄 추가, 맨 아래 줄이 통째로 비었을 때만 줄임. 맵 폭 960 → 1120 |
| 2026-11-08 | 휴게 공간 | 아래 띠(리서치 코너·휴게실)를 없애고 팀장실 아래 왼쪽 열로. 안마 의자 1개, 쉼 단계 60초 소파 → 3분 안마 의자 → 10분 잠듦. 리서치는 창가 스탠딩 데스크 |
| 2026-11-08 | 서버랙 제거, 탕비 코너 | "실무처럼 자기 자리에서 컴퓨터로 원격 확인": 오래 걸리는 셸 명령은 자기 책상에서 모니터를 보며 기다림(⏳, 진행 표시, 끝나면 성공·실패 표정). 서버랙 자리에 냉장고·정수기 탕비 코너: 쉬러 가는 길에 가끔 음료, 일을 끝낸 파트원은 가끔 물 한 잔 마시고 퇴근 |
| 2026-11-08 | 여러 방 표시 (M5 전) | 방마다 띠(팀장실 + 파트 칸)를 아래로 쌓아 모두 보여 줌. 무대는 `StageConfig.room`으로 방 하나만 그릴 수 있게 준비 (M5 방 선택기가 씀) |
| 2026-11-08 | 직함: 파트장 → 팀원 | 메인 세션 = 팀장, 나머지 모두(다른 세션, 기본 서브에이전트, 직접 만든 에이전트) = 팀원. 한 번호 줄로 1명이면 "팀원", 여럿이면 "팀원1·2…" (출근 때 고정, 빈 번호 재사용). 에이전트 종류는 화면 이름·명패에 쓰지 않고 신원 카드에만 ("code-reviewer · 직접 만든 에이전트"). ★ 배지는 팀장만. 칸 표지는 "팀장 칸", "팀원1 칸" |
| 2026-11-08 | 말풍선·명패 단위 | 방 단위 → 파트 칸 단위(팀장실 따로). 같은 공용 구역 칩 3개 이상은 "책장 · N명 읽는 중"으로 묶음 |
| 2026-11-08 | 메인·서브 (M5(1)) | 팀장 → **메인**, 팀원 → **서브**. 메인 = 사용자가 직접 연 세션(데스크톱 정보에 `spawnedFrom`이 없는 세션, 같은 폴더에서 직접 연 두 번째 세션, 터미널 CLI 세션 모두 각자 메인). 서브 = 그 메인이 띄운 세션(후손) + 메인과 그 서브 세션들이 부른 모든 서브에이전트. "같은 폴더 = 한 방" 규칙 폐지 |
| 2026-11-08 | 이름 | 사무실에 메인이 1명이면 "메인", 여럿이면 "메인1·2…"(출근 순서, 번호 고정·빈 번호 재사용). 서브는 메인마다 따로 "서브" / "서브1·2…". 에이전트 종류는 신원 카드에만, ★ 배지는 메인만 |
| 2026-11-08 | 행 배치 | 메인 하나 = 행 하나(가장 왼쪽 메인, 오른쪽 서브), 메인이 늘면 다음 행. 사람 수만큼만 책상(빈 책상 없음: 새 서브는 오른쪽 끝, 가운데가 빠지면 오른쪽 끝 사람이 옮겨 앉음). 팀장실·칸막이·칸 분류·리서치 데스크·빈 책상 빌리기 제거, 웹 검색은 자기 책상 |
| 2026-11-08 | 공용 공간 위치 | 탕비 코너·소파·안마 의자·커피·책장·화이트보드·출입문을 모두 위쪽 뒷벽 앞에 모으고, 아래에 행이 나란히 들어가게 함 |
| 2026-11-08 | 사무실 크기 | 축소하지 않음(배율 1, 사무실이 창 크기를 따라감). 행은 최대 3개. 화면에 들어가지 않는 서브·행(메인)은 우선 표시하지 않고 행 끝 "+N", 직원 현황에 "화면에 다 못 보여 준 N명". 창 크기가 바뀌면 다시 셈 |
| 2026-11-08 | 미니 사무실 (M5(4)) | 축소 전제였던 처음 설계(크기 자유 조절·카메라 맞춤·표시 단계)를 버리고 **메인 한 명의 행을 배율 1로 보여 주는 띠**(휴게 공간 포함, 기본 620×284, 오른쪽 아래, 폭만 조절). 다른 메인은 머리줄 칩, 승인 대기면 그 행으로 자동 전환 + 노랑 머리줄 + [앱으로]. 무대는 `StageConfig.room` 대신 `OfficeFloor`를 하나 더 둠 |
| 2026-11-08 | 미니 사무실 v2 | 소파·안마 의자 빼고(쉬기는 책상에서) **메인 1명 + 쉬지 않는 서브 2명**, 390×200 고정. 보여 줄 메인: **내 답변 필요(승인·질문·계획 승인) → 완료(10분, 확인 전) → 가장 마지막에 요청**. 화면 확인 뒤: 머리줄에서 메인·디렉토리 이름·[앱으로]·고정을 빼고 높이 20, 어디든 누르면 미니를 숨기고 사무실 창(닫으면 미니가 돌아옴) |
| 2026-11-08 | 쉬고 있는 메인 불러오기 | 서브 세션이 왔는데 데스크톱 앱에 열려 있는 최상위 세션(메인)이 사무실에 없으면 메인을 입력 대기로 먼저 앉힘 (서브가 메인으로 보이던 문제). 사무실 창은 닫았다 다시 열면 SwiftUI가 같은 창을 다시 보여 주는데 그 안의 SKView가 그리기를 다시 시작하지 않아 캐릭터가 멈췄음(진단 기록으로 확인: 프레임 수가 멈춤, 일시 정지 상태는 아님) → 0.25초마다 창이 보이는데 0.5초 넘게 그리지 않은 장면은 일시 정지를 껐다 켜서 다시 그리게 함(`OfficeScene.restartIfStalled`) |
| 2026-11-08 | 메인 선택기 | 직원 현황 위 체크 목록 + "모두"(처음엔 모두, 여럿 선택 가능). 고른 메인마다 사무실에 한 행, 직원 현황도 고른 메인과 그 서브만. 선택은 기억하고, "모두"이면 새 메인 자동 포함 |
| 2026-11-08 | 말풍선·명패 단위 (M5(1)) | 파트 칸 → 행(메인) 단위. 명패는 책상마다 그 자리 사람의 직함 |
| 2026-11-08 | 행 수 (M5(1) 둘째 수정) | 메인이 3명 이상이면 언제나 3행이 보이게 사무실 영역 최소 높이를 3행 높이(638)로. 화면이 더 작을 때만 줄여 보여 줌 |
| 2026-11-08 | 메인 선택기 → 디렉토리 목록 | Claude Office는 Claude 데스크톱 앱 전용. 패널 맨 위 "디렉토리"(데스크톱 앱에 열린 디렉토리 체크 목록 + "모두"), 그 아래 "직원 현황". 고른 디렉토리의 메인과 그 서브만 보여 줌. 선택은 폴더 경로로 기억 |
| 2026-11-08 | 휴게 공간 다시 배치 | 2인용 소파 둘(사이를 띄우고 큰 화분), 그 오른쪽 별도 구역에 안마 의자 둘. 커피 카운터를 없애고 큰 화분 둘 |
| 2026-11-08 | 명패 번호 | 서브 책상이 늘어날 때부터 "서브1·서브2"(직함 갱신을 걷기 뒤로 미루지 않음) |
| 2026-11-08 | 디렉토리 드롭다운 | 체크 목록 → 드롭다운, "모두" 또는 디렉토리 하나만 선택. 그 아래 제목 "직원 현황" → "세션" |
| 2026-11-08 | 뒷벽 | 책장·왼쪽 액자 제거(파일 읽기는 자기 책상), 시계를 맨 왼쪽으로, 시계와 화이트보드 사이에 가로로 긴 녹색 정원 그림 액자, 정수기 오른쪽은 프린터 |
| 2026-11-08 | 휴게 공간 (셋째) | 3인용 소파 둘 → 빈 공간 → 안마 의자 둘. 소파 사이·안마 의자 사이를 넉넉히 띄움 |
| 2026-11-08 | 뒷벽 (넷째) | 정원 액자 → 시계 → 화이트보드 순서, 액자·화이트보드를 위로 올려 안마 의자와 띄움, 화이트보드와 출입문 사이 넓힘, "입구"·"탕비 코너" 라벨 제거 |
| 2026-11-08 | 행 간격·여백 | 행 간격 최소 150, 창이 높으면 3행이 아래 빈 공간까지 고르게 벌어짐. 사무실 둘레에 20pt 여백 |
| 2026-11-08 | 시계·액자 | 시계를 화이트보드 쪽으로 붙이고(사이 30pt), 그만큼 정원 액자 가로를 넓힘 |
| 2026-11-08 | 문과 냉장고 사이 | 출입문과 탕비 코너(냉장고) 사이를 16pt 넓힘 (출입문 왼쪽 → 탕비 코너 왼쪽 124 → 140) |
| 2026-11-08 | 첫 행 위치 | 첫 행을 24pt 내려 소파와 띄움(책상 줄 y 366), 행 간격 최솟값 140으로 조금 줄임 |
| 2026-11-08 | 데스크톱 세션 미리 출근 (M5(5)) | 앱을 켤 때와 5초마다 데스크톱 앱에 열려 있는(보관하지 않은) 세션을 출입문·효과음·알림 없이 "쉬는 중"으로 앉힘(쉰 시간에 맞는 쉼 단계, 대부분 책상에서 잠듦). 처음 제안한 "24시간 안 활동" 기준은 실제 목록에서 열린 디렉토리 4개 중 3개를 빼 버려 쓰지 않음(드롭다운과 같은 기준). 훅이 오면 같은 캐릭터, CLI 세션 id가 바뀌면 데스크톱 세션 id로 이어 감, 보관·사라진 세션은 퇴근(일하는 중이면 10분 기다림) (§5.2) |
| 2026-11-08 | 화면에 보일 행 | 행이 3개를 넘으면 메인이 온 순서의 뒤쪽 행이 아니라 **가장 오래 조용한 행**을 숨김(최근에 활동한 행이 보임). 행의 위아래 순서·메인 번호는 그대로. 행 순서 자체를 최근 활동 순으로 바꾸는 방법은 대화할 때마다 행이 오르내려서 쓰지 않음 |
| 2026-11-08 | 겹치지 않는 외형 (M5(6)) | 해시 외형은 1순위 후보, 지금 사무실(모든 디렉토리·쉬는 사람 포함)의 모든 사람과 머리 모양·머리색·상의색·소품 중 2군데 이상 다르게(피부색은 안 셈). 겹치면 키로 섞은 순서에서 첫 조합, 바닥나면 1군데 다름 → 가장 덜 겹침. 이미 있는 사람은 그대로, 다시 오면 1순위. 같은 종류의 직접 만든 에이전트가 동시에 와도 얼굴이 다름. 목소리도 행 안에서 되도록 다르게 (§9.4) |
| 2026-11-08 | 현황 줄 디렉토리 이름 (M5(7a)) | 드롭다운이 "모두"일 때 사무실 줄은 디렉토리가 바뀌는 항목마다, 고른 사람 줄은 맨 앞에 폴더 이름(16자 넘으면 줄임). 디렉토리를 하나 골랐으면 중복이라 생략. 표시 수준과 상관없이 보임(패널·드롭다운과 같은 기준) (§10.2) |
| 2026-11-08 | 인스펙터·더블클릭 (M5(7)) | 따로 인스펙터 창을 두지 않고 사무실 창 오른쪽 위 신원 카드를 넓힘(기본은 간결, 타임라인은 최근 3줄 → "모두 보기"로 15줄, 넘치면 카드 스크롤). 타임라인은 현황 줄과 같은 묶기·표시 수준. 더블클릭은 사무실 창·세션 패널에서는 첫 클릭 고르기 + 두 번째 클릭 이동, **미니는 캐릭터 클릭을 더블클릭 간격(최대 0.4초)만큼 미뤄** 한 번이면 사무실 창 열기, 두 번이면 미니를 그대로 두고 앱·터미널로. 데스크톱 세션은 처음엔 앱 활성화까지만이었다가 화면 확인 뒤 `claude://code/continue?session=` 딥링크로 세션 화면까지 엶(M5(7b)). 화면 확인 뒤 카드 배경을 반투명 재질 → 창 배경색으로, 소제목 글자를 더 진하게 (§10.3) |
| 2026-11-08 | 설정 정리 (M5(8)) | 탭: 일반(로그인 시 실행 `SMAppService.mainApp`, ad-hoc 서명 한계는 설명으로) · 연동(훅 상태 판정 `HookHealth`, 테스트 이벤트는 실제 훅 스크립트로 가짜 세션 출근 → 퇴근, 알림은 거름, 제거는 확인 대화상자) · 표시 · **미니 사무실(표시 탭에서 분리: 한 탭이 길어지고 따로 뜬 창의 설정이라)** · 알림 · 효과음. 동작 줄이기는 시스템 따르기(기본) + 앱에서 항상 켜기, 켜면 순간이동·제스처 생략. 키 `privacy` → `display.privacy` 이전(`settings.version`). 포트는 고르지 않고 보여 주기만(엔드포인트 파일이 알려 줌). 직원 꾸미기는 M6 이후 (§10.4) |
| 2026-11-09 | 사무실 창 크기 고정 (M5(9)) | 사무실은 배율 1이라 창을 키워도 빈 바닥만 넓어져서 크기를 고정(`.windowResizability(.contentSize)` + 내용 frame, 초록 버튼·전체 화면 막음). 사무실 영역 1180×748(3행) + 현황 줄 66 + 패널 261. 패널을 숨기거나 보일 때만 너비가 바뀜. 예전에 늘려 둔 창도 이 크기로. 화면이 작으면 사무실 영역만 줄이고(축소해 그림) "+N" 규칙. 창 높이를 따라 행 간격이 벌어지던 로직은 높이가 고정이라 기본 높이에서 153으로 정해짐(`rowSpacing(height:)`는 작은 화면용으로 둠). 예전 창 넓히기·높이기 한 번 보정(`office.widenedTo1440`, `office.tallerForStatusLine`)은 없애고 설정 이전 2단계에서 키를 지움 |
| 2026-11-09 | 현황 줄 세 줄 (M5(9)) | 한 줄에 여러 일을 이어 붙이던 방식 → **행마다 한 줄**(사무실의 행과 같은 순서·색, 그 행의 가장 최근 일 하나 + 시간, 승인 대기 우선, 조용하면 쉬는 중·잠든 중), 캐릭터를 고르면 **그 사람의 최근 일 세 개**(최신이 아래). 숨긴 행의 승인 대기는 빈 줄(없으면 셋째 줄)에 "화면 밖" 알림. MCP 도구는 사람이 읽는 말(`MCPNames`), Bash 명령의 절대 경로는 마지막 이름으로. 인스펙터 타임라인·알림도 같은 말 함수 |
| 2026-11-09 | 성능 목표 측정과 그리기 빈도 단계 (M6(1)) | 측정 도구(`make perf`, `scripts/perf-*.sh`, 앱 안 계측 `PerfProbe` 기본 꺼짐)를 만들고 (a)~(e)를 전후로 잼(§8.3 구현 메모). 도형은 SKShapeNode 대신 CoreGraphics로 구운 스프라이트(`ShapeBaker`), 안 보이는 SKView는 멈춤, 그리기 빈도는 0/3/6/10/30fps 다섯 단계(`RenderPacer`)이고 30fps 아래는 SKView를 멈춰 두고 한 장씩 그림(`preferredFramesPerSecond`만 낮추면 디스플레이 링크가 120Hz로 돌아 효과 없음). 쉬는 캐릭터는 멈추지 않고 6fps, 20초 넘게 조용하면 3fps + 느린 깜빡임: 완전히 멈추면 죽어 보이고, 그 아래로는 숨쉬기가 끊겨 보임. SwiftUI 시계는 글자가 바뀌는 순간에만, 창이 안 보이면 멈춤. 결과: 메뉴바만 19.9→0.4%, 사무실 창 대기 43.9→1.6%, 최소화·가려짐 51→0.3~0.4%. 보이는 대기(1.1~1.6%)와 걷기가 많은 바쁜 상황(8.4%)은 목표를 조금 넘어 목표 조정 제안 |
| 2026-11-09 | 압축 상태 풀기·안마 의자 그림 (M6(2)) | 쉬던 세션이 압축(수동 `/compact`·데스크톱 앱)되면 Stop이 오지 않아 "정리 중"이 몇 시간 남던 문제: `SessionStart` source `compact`(또는 `PostCompact`)를 받으면 응답 중이 아니면 압축 전 쉬는 상태와 그 시각으로(쉼 단계가 이어짐), 응답 중이면 하던 일로 되돌림. 끝 신호가 없어도 5분(`OfficeState.compactionTimeout`) 뒤 쉬는 상태로 풂. 정리 연출은 걷지 않고 그 자리에서, 이전 Zz·♪를 내리고 끝나면 쉼 단계 모습을 되살림. 안마 의자는 팔걸이를 팔꿈치 높이로 낮춰 직원 뒤로, 앉는 판을 낮춰 몸통이 보이게. 훅 순서(PreCompact → SessionStart compact, 수동 압축 뒤 Stop 없음)는 문서에 순서가 적혀 있지 않아 추정 |
| 2026-11-09 | 앱 아이콘 (M6(3)) | 시안 셋(책상 앞 직원·헤드폰 얼굴·창문 얼굴 건물) 중 **헤드폰 얼굴**: 16px에서도 노란 바탕·보라 헤드폰·얼굴이 남고, 앱의 핵심인 캐릭터를 바로 보여 줌. 사무실 그림 도형(`CharacterArt`)을 그대로 키워 그림체를 맞춤. 16·32px는 따로 덜어 낸 그림. PNG는 macOS `NSImage`의 SVG 읽기로 그려 도구 설치 없이 다시 만들 수 있게 하고, 결과를 Git에 올림. 설치 뒤 아이콘 캐시 문제는 없었음(`cp -R`로 새로 놓인 번들을 Launch Services가 바로 읽음)이라 `make install`에 `touch`·`killall`을 넣지 않음 (§9.5) |
| 2026-11-09 | 답변 필요·확인 안 함 (M6(4)) | 대안 넷 중 **혼합**: 답변 필요는 쉬러 가지 않고 자기 책상에서 파란 "?"로 기다리고(사용자가 움직여야 진행되는 막힌 상태라 자리에서 눈에 띄게), 확인 안 함은 쉼 단계를 그대로 밟으며 ✉ 배지만(정보일 뿐이라 쉼 연출을 해치지 않게). 판정은 데스크톱 앱 응답 요약(`blocked` + `needs_action`) > Stop 마지막 문장, 본 때는 `lastFocusedAt`·데스크톱 앱이 앞일 때 보고 있는 세션·새 요청·캐릭터 클릭. 사이드바 안 읽음 목록(Local Storage)은 내부 형식이라 쓰지 않음. 배지는 움직이지 않게 그려 그리기 빈도를 올리지 않음. 미니의 완료 10분 제한은 없앰 (§6.11) |
| 2026-11-09 | MCP 도구 이름 한 곳으로 (M6(5)) | 현황 줄에만 쓰던 `MCPNames`를 칩·승인 말풍선·직원 패널·인스펙터·메뉴까지 넓힘. `ToolCatalog.subject`의 "server · tool"은 **없앰**(nil): 화면마다 subject를 붙이는 코드가 있어 남겨 두면 원래 이름이 다시 새어 나옴. 모르는 서버는 상세에서 서버 이름을 띄어 써 보여 주고(예전엔 도구 이름만), UUID 서버는 "커넥터"(어느 수준에서나 — 아무것도 드러내지 않는 말). 승인 말풍선은 한 동작인 말이면 "~ 해도 될까요?", 서버 이름이면 "~ 써도 될까요?"로 대사를 나눔. 요약 칩은 MCP만 "브라우저 사용 중"처럼 사전 말을 씀(`StatusPill.summary`, 설정을 바꿔도 칩을 다시 받지 않고 바로 적용) (§10.2) |
| 2026-11-09 | 답변 대기 알림 (M6(4c)) | 사용자가 답변 필요 알림을 넣기로 함. 응답마다 한 번(판정이 마지막 문장 → 데스크톱 요약으로 바뀌어도 다시 띄우지 않음), 기본 켬(승인 대기처럼 내가 움직여야 진행되는 일이라), 데스크톱 앱에서 그 세션을 보고 있으면 생략, 질문 도구 알림과 겹치지 않게, 이 응답에는 응답 완료 알림 생략. ✉(확인 안 함)는 알리지 않음 (§10 알림) |
| 2026-11-09 | 손쉬운 사용 (M6(7)) | SKView 안 캐릭터는 SKNode 접근성 대신 `NSAccessibilityElement` 하위 클래스로 노출: 위치·문구를 VoiceOver가 물을 때만 세면 되고(매 프레임 갱신 없음), 화면 좌표 변환·누르기·동작 메뉴를 직접 다룰 수 있어서. 키보드는 장면 안에서 Tab이 사람을 돌고 끝에서 밖으로 나감(화살표만 쓰면 Tab 한 번에 패널로 갈 수 있지만 "Tab으로 차례로 고르기" 요구를 따름, ⌃Tab은 바로 나감). 세션 목록은 줄마다 Tab 자리를 만들지 않고 목록 하나를 Tab 자리로(↑↓). 안내는 macOS 알림과 겹치면 알림 쪽만(VoiceOver가 알림을 읽음). 미니는 포커스를 빼앗지 않는 패널이라 키보드 초점은 그대로 받지 않음 |
| 2026-11-09 | 폴더 표지 시인성 (M6(8)) | 글자색 대비(11.5:1)는 충분했고 문제는 9pt 보통 굵기와, 낮에 칩이 바닥·러그와 밝기가 같아(1.2~1.3:1) 묻히는 것이었음. 네 안(크게·굵게 / 행 색 칩 / 책상 꼬리표 / 진한 칩) 중 사용자가 행 색 칩을 고름: 1배율에서 가장 먼저 읽히고 러그와 같은 색이라 행과 이어짐. 진한 바탕은 상태 칩과 생김새가 같아 뺐음. 표지는 조명을 스스로 맞추고 `lit`을 거치지 않음(행 색을 밤 톤과 섞지 않으려고). 아래 행 말풍선이 표지를 잠깐 덮는 것은 그대로 둠 |
| 2026-11-09 | 미니 끝까지 붙이기 (M6(10)) | 여백은 `margin = 16` 상수 하나에서 왔음(그림자·inset·constrainFrameRect 아님). 네 안(여백 0 / 0 + 닿은 모서리 각지게·화면 밖 당기기 / 두 단계 자석 / 설정 옵션) 중 사용자가 "모서리는 둥글게, 여백만 제거"를 고름. 위아래 기준은 `visibleFrame` 그대로(메뉴바에 가리지 않게). 오른쪽 아래 핫 코너(빠른 메모)와 패널 구석이 겹치는 것은 앱에서 막을 수 없어 그대로 둠 |
| 2026-11-09 | 미니 오른쪽 클릭 메뉴 (M6(11)) | 사용자의 Claude Coworker 미니 메뉴(메인 창 열기 ⇧⌘M · 위치 · 크기 · 투명도 · 종료)를 따라 세 안(그대로 / + 직원 메뉴·마우스 올리면 진하게·설정 / + 크기는 서브 칸 수) 중 가운데 안을 고름. 크기는 빠짐: 미니는 배율 1로 자른 띠라 배율을 바꾸면 1배 모니터에서 흐려지고(그림을 화면 최대 배율로 구움) 줄이면 글자가 작아짐. ⇧⌘M은 Office에서 반대 뜻이라 ⌘O로 |
| 2026-11-09 | 성능 목표 조정 (M6(1) 후속) | 사용자가 M6(1)의 제안대로 목표를 고침. CPU 대기는 "안 보이면 1% 미만, 미니·사무실 창이 보이면 2% 미만"(쉬는 캐릭터 숨쉬기 때문에 3fps 밑으로 못 내림, 실측 1.1~1.6%), CPU 활동은 "보통 작업 5% 미만, 걷기가 많은 바쁜 상황 10% 미만"(걷기는 30fps, 실측 8.4%). 메모리 150MB는 1배율 화면 기준으로 두고 2배율(레티나)은 재 본 뒤 따로 정함. 앱 동작은 바꾸지 않음 |
| 2026-11-09 | 글꼴 묶기 안 함 (M6(13)) | 설계서의 "말풍선 고운돋움 번들"을 검토한 결과 깨진 곳이 없었음: Apple SD Gothic Neo는 모든 맥의 기본 글꼴이고, 어림 폭 ≥ 실제 폭(넘침·눌림 없음), 앱과 스냅숏이 같은 글꼴. 네 안(안 함 / 말풍선 고운돋움 +6.9MB / 전부 Pretendard +3.1MB / 둥근 조합) 중 **안 함**: 1배율에서 차이가 작은데 앱 크기가 크게 늘고(12MB → 약 19MB), 고운돋움은 굵게가 없어 외침 풍선이 가늘어지고 한글이 6% 넓어 폭 어림도 고쳐야 함. 나중에 생김새를 바꾼다면 후보는 둥근 조합(말풍선 고운돋움 + 명패·"+N" 주아, +8.9MB) 또는 명패만 주아(+2MB). 주아는 한글 2,367자뿐이라 글자가 정해진 곳(명패)에만. 세 글꼴 모두 SIL OFL 1.1 |
| 2026-11-09 | 서브 번호 = 책상 번호 (M6(14)) | 사용자가 서브 4개 중 2개를 보관하자 "서브4 · 서브2"가 남은 것을 보고 "서브1 · 서브2"로 바꾸길 원함. 검토한 안: (가) 책상 번호를 따름, (가′) 출근 순서대로 다시 매김(여러 명 이름이 바뀌고 책상이 거꾸로 보임), (나) 행이 조용할 때만(바뀌는 때를 알 수 없음), (다) 빈 번호부터 채우기(이미 지금 동작). **(가)** 선택: 빈 책상으로 옮겨 앉는 오른쪽 끝 사람만 그 번호를 받음. 메인 번호는 행 색과 묶여 있어 그대로. 이어서 사용자가 "알림 이름과 명패가 다르면 더 혼란스럽다"고 해서, 띄워 둔 알림도 같은 식별자로 제목의 직함만 조용히 바꿈(알림 센터에 남아 있을 때만) |
| 2026-11-09 | 고른 직원 표시 (M6(15)) | 사용자가 "소파에 앉으면 선택 표시가 안 보이고, 보여도 한눈에 안 들어온다"고 함. 확인해 보니 발밑 고리는 걸을 때만 보이고 책상(+3)·소파 앞판(+1.5)·안마 의자 앞판(+1)에 가려졌음. 검토한 안: A 몸 뒤 후광 + 큰 고리, B 몸 외곽선, C 머리 위 ▼, D 나머지 흐리게(혼자 있으면 효과 없고 "없음"처럼 읽힘), E = C + B, F = C + A. **E** 선택: 멀리서는 ▼로 위치, 가까이서는 외곽선으로 누구인지. 그리기 빈도는 늘지 않음(▼ 정지, 외곽선은 부위 자식이라 자세를 그대로 따름) |
| 2026-11-09 | M6 범위 정리 | 사용자가 직원 꾸미기(설정 탭)를 하지 않기로 함: 지금 모습으로 충분함. 레티나(2배율) 메모리 측정은 지금 모니터가 모두 1배율이라 미루고, 필요해지면 재고 고침 |
