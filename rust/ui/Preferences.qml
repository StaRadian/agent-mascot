import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs

Sheet {
    id: dlg
    title: tr2("설정", "Settings")
    property var draft: ({})
    property int tab: 0
    function edit() {
        draft = clone(db.settings);
        tab = 0;
        errorText = "";
        open();
    }
    function set(k, v) {
        draft[k] = v;
        draft = clone(draft);
    }
    onCommit: {
        db.settings = draft;
        if (!save()) {
            errorText = studio.note;
            return;
        }
        close();
        stop();
        idle();
    }
    component Option: Item {
        required property string caption
        required property string field
        height: 50
        width: parent.width
        Ink {
            x: 14
            height: parent.height
            text: parent.caption
            color: studio.colors.muted
        }
        Pick {
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 14
            width: parent.width * .43
            model: en ? ["Off", "On"] : ["끄기", "켜기"]
            currentIndex: dlg.draft[parent.field] ? 1 : 0
            onActivated: i => dlg.set(parent.field, i === 1)
        }
    }
    component Section: Paper {
        property string heading
        width: parent.width
        Paper {
            x: 12
            y: -15
            height: 30
            width: cap.implicitWidth + 20
            color: studio.colors.paper
            Ink {
                id: cap
                anchors.centerIn: parent
                text: parent.parent.heading
                font.pixelSize: 20
            }
        }
    }
    Column {
        anchors.fill: parent
        spacing: 33
        Row {
            spacing: 4
            Repeater {
                model: en ? ["General", "Alerts", "Connection", "About", "언어 / Language"] : ["일반", "알림", "연결", "정보", "언어 / Language"]
                Push {
                    text: modelData
                    marked: index === dlg.tab
                    onClicked: dlg.tab = index
                }
            }
        }
        Section {
            visible: tab === 0
            heading: tr2("화면 테마", "Appearance")
            height: 82
            Pick {
                objectName: "themePicker"
                x: 14
                y: 25
                width: 280
                readonly property var modes: ["system", "light", "dark"]
                model: en ? ["Follow system", "Light", "Dark"] : ["시스템 설정 따르기", "라이트 모드", "다크 모드"]
                currentIndex: Math.max(0, modes.indexOf(dlg.draft.theme))
                onActivated: i => dlg.set("theme", modes[i])
            }
        }
        Section {
            visible: tab === 0
            heading: tr2("▷  시작", "▷  Startup")
            height: 86
            Option {
                y: 20
                caption: tr2("로그인 시 시작", "Start on login")
                field: "autoStart"
            }
        }
        Section {
            visible: tab === 0
            heading: tr2("✥  마스코트 표시", "✥  Mascot")
            height: 136
            Option {
                y: 20
                caption: tr2("항상 위", "Always on top")
                field: "alwaysTop"
            }
            Option {
                y: 70
                caption: tr2("대기 캐릭터 표시", "Show idle character")
                field: "idle"
            }
        }
        Row {
            visible: tab === 0
            spacing: 10
            Push {
                id: archiveButton
                property bool confirmMove: false
                onVisibleChanged: confirmMove = false
                text: confirmMove ? tr2("이동 확인", "Confirm move") : tr2("미사용 미디어 분리", "Archive unused media")
                onClicked: {
                    if (!confirmMove) {
                        confirmMove = true
                        return
                    }
                    confirmMove = false
                    const n = call("archive")
                    dlg.errorText = n === null ? studio.note : tr2(n + "개 이동", n + " moved")
                }
            }
            Ink {
                height: archiveButton.height
                font.pixelSize: 16
                text: tr2("데이터 폴더의 unused-* 로 이동합니다.", "Move to unused-* in app data.")
            }
        }
        Section {
            visible: tab === 1
            heading: tr2("알림", "Alerts")
            height: 90
            Option {
                y: 20
                caption: tr2("팝업 클릭 시 도구 창 열기", "Activate tool on click")
                field: "activate"
            }
        }
        Section {
            visible: tab === 2
            heading: tr2("데이터 폴더", "Data folders")
            height: 216
            Column {
                x: 14
                y: 25
                width: parent.width - 28
                spacing: 12
                Repeater {
                    model: ["codex", "claude"]
                    Row {
                        spacing: 10
                        Ink {
                            width: 108
                            height: 38
                            text: index ? "Claude Code" : "Codex"
                        }
                        Field {
                            width: dlg.width - 333
                            text: draft[modelData] || ""
                            onTextEdited: draft[modelData] = text
                        }
                        Push {
                            text: tr2("찾기", "Browse")
                            onClicked: {
                                folder.field = modelData;
                                folder.open();
                            }
                        }
                    }
                }
                Ink {
                    text: tr2("최근 대화  " + projects.length + "개 감지", "Detected " + projects.length + " recent sessions")
                }
                Tick {
                    text: tr2("감시 시작 시 승인 알림 Hook 자동 등록 (기존 설정 백업)", "Register hooks at startup with backups")
                    checked: !!draft.autoHooks
                    onClicked: dlg.set("autoHooks", checked)
                }
            }
        }
        Section {
            visible: tab === 2
            heading: tr2("승인 알림 Hook", "Approval hooks")
            height: 146
            Column {
                x: 14
                y: 20
                spacing: 8
                Ink {
                    font.pixelSize: 18
                    text: studio.hookReceived ? tr2("Hook 수신 확인", "Hook received") : tr2("저장된 폴더의 설정을 백업한 뒤 바로 적용합니다. Codex에서는 /hooks 신뢰 확인이 필요합니다.", "Uses saved folders. Backs up and applies immediately. Review Codex /hooks.")
                }
                Row {
                    spacing: 12
                    Repeater {
                        model: ["codex", "claude"]
                        Row {
                            spacing: 5
                            property string agentId: modelData
                            Ink {
                                text: index ? "Claude" : "Codex"
                                height: 42
                                width: 76
                            }
                            Repeater {
                                model: [true, false]
                                Push {

                                    enabled: !checking && !draft.autoHooks && JSON.stringify(draft) === JSON.stringify(db.settings)
                                    text: modelData ? tr2("등록", "Install") : tr2("해제", "Remove")
                                    danger: !modelData
                                    onClicked: {
                                        const result = call("hooks", {
                                            agent: parent.agentId,
                                            enable: modelData
                                        });
                                        dlg.errorText = result ? tr2("적용했습니다", "Applied") : studio.note;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        Section {
            visible: tab === 3
            heading: "Agent Mascot"
            height: 172
            Ink {
                x: 18
                y: 30
                text: "Agent Mascot  0.2.5  ·  " + (Qt.platform.os === "windows" ? "Windows" : "Linux") + "\nRust  /  Qt Quick 6\nNanum Pen Script  ·  SIL OFL 1.1\n© 2026 Codex Mascot contributors  ·  MIT"
                lineHeight: 1.2
            }
        }
        Section {
            visible: tab === 4
            heading: "언어 / Language"
            height: 90
            Pick {
                x: 16
                y: 26
                width: 300
                model: ["한국어", "English"]
                currentIndex: draft.english ? 1 : 0
                onActivated: i => dlg.set("english", i === 1)
            }
        }
    }
    FolderDialog {
        id: folder
        property string field
        onAccepted: dlg.set(field, native.path(selectedFolder))
    }
}
