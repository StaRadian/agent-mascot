<p align="center">
  <img src="rust/assets/MasCat/main.png" width="116" alt="마스캣">
</p>
<h1 align="center">Agent Mascot</h1>
<p align="center">
  Codex와 Claude Code가 작업을 마치거나 승인을 기다리면<br>
  바탕화면의 마스코트가 표정과 소리로 알려줍니다.
</p>
<p align="center">
  <strong><a href="https://github.com/StaRadian/agent-mascot/releases/download/v0.2.5-rust.1/AgentMascot-Setup.exe">Windows 설치</a></strong> · <strong><a href="https://github.com/StaRadian/agent-mascot/releases/download/v0.2.5-rust.1/agent-mascot-windows-x86_64.zip">Windows ZIP</a></strong>
  · <strong><a href="https://github.com/StaRadian/agent-mascot/releases/download/v0.2.5-rust.1/agent-mascot-linux-x86_64.tar.gz">Linux x86-64</a></strong>
  · <a href="https://github.com/StaRadian/agent-mascot/releases/tag/v0.2.5-rust.1">릴리스 노트</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="rust/docs/dashboard-dark.png">
    <img src="rust/docs/dashboard.png" width="820" alt="마스코트 선택과 재생 설정 화면">
  </picture>
</p>

## 시작하기

1. **Windows**에서는 설치 파일을 실행하거나 ZIP을 모두 풀고 `AgentMascot.exe`를 실행하세요. **Linux**에서는 [필수 라이브러리](rust/README.md#환경과-빌드)를 확인하고 압축을 푼 폴더에서 `./agent-mascot`을 실행하세요.
2. 마음에 드는 마스코트를 **선택됨** 영역에 끌어 놓으세요.
3. **테스트**를 눌러 표정과 소리를 확인하고, 캐릭터를 원하는 위치로 옮기세요.

> Windows 버전은 Wine에서 검증한 미서명 테스트 빌드입니다. 실제 Windows PC에서의 검증은 남아 있습니다.

## 내 마스코트 꾸미기

- [마스코트 등록](rust/docs/editor.png)에서 상태별로 이미지, 영상, 효과음을 지정할 수 있습니다.
- [감시 프로젝트 선택](rust/docs/projects.png)에서 알림을 받을 대화를 고를 수 있습니다.
- [화면 테마](rust/docs/settings-dark.png)는 시스템 설정을 따르며 라이트 또는 다크 모드로 고정할 수 있습니다.

---

[사용 가이드](rust/README.md) · [기존 C# 버전](CSHARP.md) · [원본 프로젝트](https://github.com/Obsihill/codex-mascot) · [MIT 라이선스](LICENSE)
