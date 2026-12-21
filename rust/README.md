# Agent Mascot · Rust 및 Qt

## Windows x64

[Windows 포터블 ZIP](https://github.com/StaRadian/codex-mascot/releases/download/v0.2.5-rust.1/agent-mascot-windows-x86_64.zip)을 모두 풀고 `AgentMascot.exe`를 실행하세요. [Windows 빌드 및 실행 방법](windows/README.md)

![Windows 메인 창](docs/windows-dashboard.png)

Windows 실행 파일은 Wine 11.23에서 테스트했습니다. 실제 Windows PC의 다중 모니터, 오디오, 로그인 자동 시작은 추가 검증이 필요합니다.

## Linux

[Obsihill/codex-mascot 원본](https://github.com/Obsihill/codex-mascot/tree/dd8fd6cc2db0a24601f4444f5a62b2a83666bb08)의 Windows 0.2.5를 기준으로 만든 Linux 이식판입니다. 핵심 로직은 Rust, 화면은 Qt Quick QML, Qt 이벤트 루프와 KDE 레이어 셸 연결은 C++입니다.

![Linux 메인 창](docs/dashboard.png)

[다크 모드 화면](docs/dashboard-dark.png) · [테마 설정](docs/settings-dark.png)

**설정 → 일반 → 화면 테마**에서 시스템 설정 따르기(기본값), 라이트 모드, 다크 모드를 선택합니다. 선택 즉시 화면이 바뀌고 확인을 누르면 저장됩니다. 트레이 아이콘은 시스템 테마를 따릅니다.

## 바로 실행

이 폴더에서 다음 명령을 실행합니다. 실행 파일과 같은 경로에 ui, assets 폴더가 필요합니다.

```sh
./agent-mascot
```

- **테스트**를 누르면 대기, 작업 중, 확인 필요, 완료, 실패, 중단 순으로 표시됩니다. 상태별 설정을 열면 원하는 상태만 테스트할 수 있습니다.
- **감시 프로젝트 선택**에서 폴더와 대화를 선택합니다. 기본값은 도구별 최근 100개 기록과 새 대화 자동 감시입니다. 이미 끝난 작업은 시작 시 재생하지 않습니다.
- **설치됨** 카드의 ＋ 또는 더블 클릭으로 선택 목록에 추가합니다. 같은 캐릭터도 여러 개 추가할 수 있습니다. 각 복사본의 위치, 크기, 볼륨, 속도는 독립적입니다. 드래그하거나 숫자를 클릭해 값을 바꿀 수 있습니다.
- **마스코트 등록**에서 이미지, 동영상, 여러 소리 파일을 고르거나 기존 폴더형 codex-mascot v1의 mascot.json을 가져옵니다. 원본 미디어가 해당 폴더 안에 있어야 합니다. **라이브러리** 탭에 폴더나 manifest 파일을 끌어 놓아도 됩니다. 미리보기와 취소는 복사본을 만들지 않습니다. 등록 후 목록에서 삭제하면 미디어는 보존됩니다.
- 일반 설정에서 대기 캐릭터, 항상 위, 로그인 시 시작을 조정합니다. 설정에서 한국어와 영어를 전환할 수 있습니다.
- Ctrl+Z는 라이브러리 변경 사항을 최대 100단계 되돌립니다. Ctrl+Y 또는 Ctrl+Shift+Z로 다시 실행합니다. 앱 공통 설정은 제외됩니다. 트레이가 있으면 창을 닫아도 감시가 이어집니다. 트레이 메뉴의 종료 또는 Ctrl+Q로 끝냅니다. `./agent-mascot --tray`는 트레이에서 시작합니다.

마스코트의 중심을 화면 끝에 놓으면 절반이 화면 밖으로 나갑니다. 모니터가 맞닿은 구간에서는 양쪽에 걸쳐 표시되며 어느 쪽을 잡아도 이동합니다. X와 Y 입력은 전체 데스크톱 좌표를 사용하고, 모니터 목록으로 화면을 바꾸면 상대 위치를 유지합니다.

대기 또는 알림 마스코트를 마우스 왼쪽 버튼으로 끌어 놓으면 해당 복사본의 모든 상태 위치가 변경됩니다. 개별 상태 테스트에서 옮기면 해당 상태에만 적용됩니다. 위치 크기 변경 창에서는 드래그 후 확인을 눌러 저장합니다.

설치 카드를 선택 영역에 끌어 놓으면 추가되고 선택 카드를 영역 밖에 놓으면 제거됩니다. Esc로 취소할 수 있습니다. 직접 편집 화면의 상태별 칸에 이미지, 동영상, 여러 소리 파일을 끌어 놓을 수 있습니다.

설정 → 일반 → 미사용 미디어 분리에서 이동을 확인하면 사용하지 않는 앱 관리 파일을 데이터 폴더의 `unused-*` 아래로 옮깁니다. 현재 목록, 실행 취소 및 다시 실행 이력, 직전 백업과 마스코트 파일에서 참조하는 미디어는 유지합니다.

[기능별 검증 결과와 재검사 방법](docs/verification.md)

## 원본과 복사본

**선택됨 → 전체**에서 설정 초기화를 누르면 설치 원본의 재생 설정을 가져옵니다. 설정 적용을 누르면 현재 복사본의 설정을 원본에 저장합니다. 다른 복사본과 미디어는 유지됩니다. 상태별 이미지 시간은 0~600초이며 0은 무제한입니다. 테스트는 이미지당 최대 10초입니다.

[등록 창](docs/import.png) · [직접 편집](docs/editor.png) · [프로젝트 선택](docs/projects.png) · [설정](docs/settings.png)

## 데이터와 선택적 Hook

기본적으로 `$CODEX_HOME/sessions`와 `$CLAUDE_CONFIG_DIR/projects`의 로컬 JSONL을 읽습니다. 환경 변수가 없으면 ~/.codex 와 ~/.claude 를 사용합니다. 연결 탭에서 경로를 바꿀 수 있습니다. 설정과 라이브러리는 `$XDG_DATA_HOME/agent-mascot`에 저장하며 기본값은 ~/.local/share/agent-mascot 입니다.

자동 등록은 **설정 → 연결 → 감시 시작 시 승인 알림 Hook 자동 등록**을 켜고 확인하면 실행됩니다. 이후 감시를 시작할 때 기존 설정을 확인하고 필요한 경우에만 병합합니다. 자동 등록을 꺼도 설치된 Hook은 유지됩니다. 해제하려면 자동 등록을 끄고 저장한 후 도구별 해제 버튼을 누르세요. 수동 등록이 필요하면 **설정 → 연결**에서 저장된 경로를 확인한 뒤 원하는 도구의 Hook을 등록합니다. 등록과 해제는 즉시 적용됩니다. 변경 전에 기존 hooks.json 또는 settings.json을 백업합니다. Codex에서는 /hooks 에서 신뢰 여부를 직접 확인해야 할 수 있습니다. 앱을 이동하기 전에는 기존 경로에서 Hook을 해제하고 자동 시작을 꺼 주세요.

Hook은 실행 중인 앱에 로컬 유닉스 소켓으로 도구, 세션 ID, 작업 폴더와 상태만 전달합니다. 알림 클릭으로 실제 승인을 처리하지 않습니다. 원문 대화는 저장하지 않습니다.

## 환경과 빌드

Linux x86-64 KDE Plasma Wayland와 Qt 6.12에서 확인했습니다. Qt 6 Core, Network, Widgets, Quick, Quick Controls Basic, Quick Dialogs, Multimedia, Wayland, LayerShellQt 및 GIF·WebP 이미지 플러그인이 필요합니다. KDE 창 전환은 org.kde.taskmanager 모듈에 의존합니다. 오디오에는 Rust rodio와 ALSA를 사용합니다. 짧은 효과음을 미리 디코딩합니다. 다른 배포판에서 바이너리 호환 문제가 발생하면 로컬로 빌드하세요.

빌드에는 Rust 2024 에디션을 지원하는 최신 stable, C++20 컴파일러, pkg-config, qmake6, moc 및 Qt 6.8 이상과 Qt Multimedia, ALSA 및 LayerShellQt 개발 헤더가 필요합니다.

```sh
cargo build --release --locked
cargo test --locked -- --include-ignored
cargo clippy --all-targets -- -D warnings
./target/release/agent-mascot
```

개인 작업 기록과 소리를 사용하지 않는 UI 테스트는 임시 폴더에서 실행합니다. 해당 폴더에 테스트 설정과 PNG가 생성됩니다.

```sh
app="$PWD/agent-mascot"
(cd "$(mktemp -d)" && QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software "$app" --smoke)
```

## 감시와 호환성

- Linux inotify로 변경된 기록을 감시합니다. 누락에 대비해 60초마다 다시 탐색합니다. 도구가 전달한 제목이나 로컬 기록의 첫 입력을 채팅 목록에 표시하며 제목이 없으면 세션 ID를 사용합니다.
- 동시에 알림이 들어오면 승인 대기, 실패, 완료, 중단, 작업 중 순서로 처리합니다. 확인 대기 팝업 뒤의 다른 작업은 대기열에 남습니다. 진행 기록이 5분간 갱신되지 않으면 상태 확인이 필요하다고 표시합니다.
- 앱 데이터 폴더의 구형 library.json을 이전하기 전에 백업합니다. 기본 파일이 없을 때는 config/library.json도 검사합니다. 이전 형식의 media, selectedIds 및 복사해 온 library/ 하위 파일 경로를 변환합니다. 다른 PC에만 있는 파일이나 Windows 전용 설정은 가져오지 않습니다.
- 원본의 WPF 화면을 Qt Quick으로 재구성했습니다. 위치는 선택한 모니터 기준으로 저장되고 입력란에는 가상 데스크톱 좌표가 표시됩니다. KDE 외 환경에서는 창 전환, 오버레이 배치 및 트레이 동작이 다를 수 있습니다. 영상 증폭에는 Qt Multimedia의 같은 플레이어에서 전달되는 오디오 버퍼를 사용합니다. 출력 장치에 따라 지연이 발생할 수 있습니다.
- MIT 원본 고지는 LICENSE에 있습니다. 글꼴 라이선스는 ui/Fonts/OFL.txt에 있습니다. THIRD-PARTY-NOTICES.txt는 원본의 고지이며 Windows 전용 .NET 패키지는 Linux 실행 파일에 포함되지 않습니다.
