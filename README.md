# UsageBar

Claude와 Codex 사용량을 **메뉴바에서 한 번에** 보는 macOS 앱입니다.
사용량을 확인하려고 각 앱을 켜 볼 필요 없이, 메뉴바를 흘끗 보거나 클릭하면 됩니다.

<img src="Resources/AppIcon-preview.png" width="120" alt="UsageBar icon">

## 기능

- **메뉴바 표시** — Claude·Codex의 사용량(각각 가장 빡빡한 윈도우 기준)을 세로 2줄 또는 가로 한 줄로 표시
- **팝오버** — 클릭하면 윈도우별(5시간 세션 / 주간 / 모델별 주간) 사용량, 초기화까지 남은 시간, 미니 추이 차트
- **대시보드 창** — 두 서비스를 나란히 보여 주는 큰 창, 24시간 / 7일 사용량 추이 그래프
- **제공사 선택** — 팝오버와 대시보드 상단에서 Anthropic(Claude)·OpenAI(Codex)를 각각 켜거나 끄기. 선택은 앱을 다시 실행해도 유지되며, 선택한 제공사만 표시·조회·기록·알림 처리
- **글래스 디자인** — 둥근 패널과 카드, macOS 네이티브 반투명 배경과 은은한 테두리
- **임계치 알림** — 사용량이 설정한 값(기본 85%)을 넘으면 한 번만 알림. 리셋되어 내려가면 다시 켜짐
- **로그인 시 자동 실행**
- 라이트 / 다크 모드 지원, Dock 아이콘 없음(메뉴바 전용)

설정은 팝오버나 대시보드 하단의 ⚙ 메뉴에서 바꿉니다: 로그인 시 자동 실행, 알림 임계치(끔/70/80/85/90/95%), 메뉴바 배치(세로/가로).

## 요구 사항

- macOS 14 이상
- Swift 툴체인 — Xcode **없이** Command Line Tools만 있으면 됩니다 (`xcode-select --install`)
- 추적할 서비스의 [Claude Code](https://claude.com/claude-code) 또는 [Codex CLI](https://github.com/openai/codex)에 로그인되어 있을 것. 사용하지 않는 제공사는 상단에서 끌 수 있습니다.

## 설치 (그냥 쓰기)

```sh
git clone https://github.com/Gayang2902/UsageBar.git
cd UsageBar
./build-app.sh
cp -R build/UsageBar.app /Applications/
open /Applications/UsageBar.app
```

- 첫 실행 시 알림 권한 요청이 뜹니다. 임계치 알림을 쓰려면 허용하세요.
- Keychain 접근 확인 창이 뜨면 허용하세요. (Claude Code의 로그인 토큰을 읽기 위해서입니다.)
- 로그인 시 자동 실행은 **앱을 `/Applications`로 옮긴 뒤에** ⚙ 메뉴에서 켜세요. 등록은 앱 경로 기준입니다.
- 이 저장소는 미리 빌드된 바이너리를 배포하지 않습니다. 직접 빌드하므로 ad-hoc 서명만 되어 있고 Gatekeeper 경고는 나오지 않습니다.

제거: `/Applications/UsageBar.app`을 삭제하고, 필요하면 아래 데이터도 지웁니다.

```sh
rm -rf ~/Library/Application\ Support/UsageBar   # 사용량 기록
defaults delete dev.millet.UsageBar               # 설정
```

## 빌드

```sh
./build-app.sh        # build/UsageBar.app 생성
```

`build-app.sh`는 `swift build -c release` 후 `.app` 번들(Info.plist, 아이콘 포함)을 만들고 ad-hoc 서명합니다.
Xcode 프로젝트는 없고 SwiftPM만 사용합니다.

앱 아이콘을 다시 만들려면:

```sh
./make-icon.sh        # make-icon.swift로 그려서 Resources/AppIcon.icns 갱신
```

### 개발 메모

- Command Line Tools에는 SwiftUI의 `@State` 매크로 플러그인이 없어서 `@State`를 쓸 수 없습니다. AppKit 앱 delegate가 store와 메뉴바 controller를 유지합니다.
- 메뉴바 라벨은 `ImageRenderer`로 한 장의 template 이미지로 렌더링합니다. `NSStatusItem`과 `NSPopover`를 사용하며, 팝오버의 배경·모서리는 macOS가 관리합니다. 내용 크기는 `NSHostingController.preferredContentSize`에 맞추고 크기 전환 애니메이션은 끕니다.
- `ImageRenderer`는 버튼·`ScrollView` 같은 AppKit 기반 컨트롤을 그리지 못해서, UI 스냅샷 검증 시 해당 부분은 빈 화면이나 🚫 아이콘으로 나옵니다.

## 동작 방식

| | Claude | Codex |
|---|---|---|
| 토큰 | macOS Keychain의 `Claude Code-credentials` (`security` CLI로 읽음) | `~/.codex/auth.json` |
| 조회 | `api.anthropic.com/api/oauth/usage` | `chatgpt.com/backend-api/wham/usage` |

- 2분마다 조회하고, 팝오버를 열 때 데이터가 30초 이상 지났으면 갱신합니다.
- 제공사 선택을 바꾸면 즉시 갱신합니다. 모두 끄면 조회를 멈추며, 기존 사용량 기록은 유지됩니다. 이미 진행 중인 요청은 끝날 수 있지만 선택 변경 전의 응답은 반영하지 않습니다.
- Codex의 윈도우 이름(5시간/주간)은 `primary/secondary`가 아니라 응답의 윈도우 길이(초)로 판단합니다.
- 사용량 기록은 `~/Library/Application Support/UsageBar/history.json`에 저장됩니다(값이 바뀌거나 10분마다 기록, 14일 보관). 앱이 켜져 있는 동안에만 쌓입니다.

### 주의

- 위 두 API는 **공식 문서가 없는 엔드포인트**입니다(공식 앱들이 쓰는 것과 같은 것). 예고 없이 바뀌면 카드에 오류가 표시될 수 있습니다.
- 토큰은 **읽기만** 하고 갱신하지 않습니다. refresh token을 대신 갱신하면 Claude Code / Codex의 로그인이 꼬일 수 있기 때문입니다. 토큰이 만료되면 "터미널에서 `claude` / `codex`를 한 번 실행하세요" 안내가 표시됩니다.
- 읽은 토큰은 위 두 서비스로만 전송되며, 그 외 어디에도 보내거나 저장하지 않습니다.

## 구조

```
Sources/UsageBar/
  UsageBarApp.swift   AppKit 앱 진입점
  StatusItemController.swift  메뉴바 항목, 네이티브 팝오버, 대시보드 창
  GlassBackground.swift      대시보드 반투명 배경
  Providers.swift     Claude / Codex 사용량 조회
  UsageStore.swift    상태, 주기 갱신, 기록·알림 연동
  History.swift       사용량 기록 저장/조회
  Notifier.swift      임계치 알림
  LoginItem.swift     로그인 시 자동 실행 (SMAppService)
  Views.swift         메뉴바 라벨, 팝오버, 대시보드, 차트
  Models.swift        데이터 모델
```
