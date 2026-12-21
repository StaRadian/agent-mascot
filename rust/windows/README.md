# Agent Mascot Windows x64

압축을 모두 풀고 AgentMascot.exe를 실행하세요. DLL, ui, assets, plugins, qml 폴더를 실행 파일과 함께 두세요. 관리자 권한은 필요하지 않습니다.

- 설정과 라이브러리는 `%LOCALAPPDATA%\AgentMascot-Rust`에 저장합니다.
- 기본 감시 경로는 사용자 프로필의 .codex 및 .claude입니다. 설정 → 연결에서 변경할 수 있습니다.
- 트레이로 시작하려면 `AgentMascot.exe --tray`를 사용합니다. 앱을 이동하기 전 자동 시작과 등록한 Hook을 해제하세요.
- 영상은 Windows Media Foundation 코덱에 의존하며 영상 자체 음량은 100%까지 적용됩니다. 별도 효과음 증폭은 유지됩니다.
- 테스트용 미서명 빌드입니다. Windows 10/11 x64 대상이며 실제 Windows PC 검증은 남아 있습니다.
- 무음 검사 시 빈 폴더에서 실행 파일의 전체 경로에 `--smoke`를 붙여 실행하세요. 테스트 설정과 화면 캡처 및 smoke.log가 그 폴더에 생성됩니다.

## 빌드

Linux에서 Rust x86_64-pc-windows-gnu 표준 라이브러리, x86_64-w64-mingw32-g++, windres, Qt 6.12.1 qmake6 및 moc, MSYS2 UCRT64의 동일한 버전 Qt base, declarative, multimedia, multimedia-wmf, imageformats 및 svg가 필요합니다. QT_WIN은 압축을 푼 ucrt64 폴더입니다.

```sh
cargo build --release --locked --target x86_64-pc-windows-gnu
python3 windows/package.py target/x86_64-pc-windows-gnu/release/agent-mascot.exe Agent-Mascot-Windows-x64
```

Qt와 런타임은 동적 링크됩니다. 관련 고지는 licenses 폴더와 원본 프로젝트의 LICENSE를 참고하세요. Qt 소스 및 패키지 빌드 정보는 https://download.qt.io/archive/qt/ 및 https://github.com/msys2/MINGW-packages 에 있습니다.
