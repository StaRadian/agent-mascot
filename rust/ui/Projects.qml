import QtQuick
import QtQuick.Controls.Basic

Sheet {
    id: dlg
    property var draft: ({
            excluded: {},
            included: {}
        })
    property var preview:null
    property var listing:preview??studio.projects
    Timer{id:reload;interval:140;onTriggered:{call("recent",draft.recent);readBack.start()}}
    Timer{id:readBack;interval:90;repeat:true;onTriggered:{let rows=call("recentResult");if(rows){preview=rows;stop()}}}
    onClosed:{reload.stop();readBack.stop();preview=null}
    property var folded: ({})
    property var folders: [...new Set(dlg.listing.map(p => p.cwd))]
    title: tr2("감시 프로젝트 선택", "Watch projects")
    function edit() {
        draft = clone(db.settings);
        open();
    }
    function refresh() {
        draft = clone(draft);
    }
    onCommit: {
        db.settings = draft;
        if (!save()) {
            errorText = studio.note;
            return;
        }
        studio.waiting = [];
        studio.stop();
        studio.idle();
        close();
    }
    Column {
        anchors.fill: parent
        spacing: 14
        Row {
            spacing: 18
            Tick {
                text: tr2("새 채팅 자동 감시", "Watch new chats")
                checked: draft.autoWatch !== false
                onClicked: {
                    draft.autoWatch = checked;
                    for (let p of dlg.listing)
                        draft.included[p.id] = true;
                    dlg.refresh();
                }
            }
            Meter {
                label: tr2("최근 기록 수", "Recent chats")
                value: draft.recent || 100
                low: 1
                high: 1000
                onEdited: v => {
                    draft.recent = v;reload.restart();
                    dlg.refresh();
                }
            }
            Push {
                text: tr2("모두 선택", "Select all")
                onClicked: {
                    draft.excluded = {};
                    for (let p of dlg.listing)
                        draft.included[p.id] = true;
                    dlg.refresh();
                }
            }
            Push {
                text: tr2("모두 해제", "Clear all")
                onClicked: {
                    for (let k of folders)
                        draft.excluded[k] = true;
                    dlg.refresh();
                }
            }
        }
        Paper {
            width: parent.width
            height: parent.height - 62
            Ink {
                anchors.centerIn: parent
                visible: folders.length === 0
                text: tr2("기록이 없습니다. 설정에서 연결 폴더를 확인하세요.", "No sessions. Check connection folders in Settings.")
            }
            ScrollView {
                id: sc
                anchors.fill: parent
                anchors.margins: 14
                contentWidth: availableWidth
                contentHeight: rows.height
                clip: true
                Column {
                    id: rows
                    width: sc.availableWidth
                    Repeater {
                        model: folders
                        Column {
                            property string cwd: modelData
                            width: rows.width
                            Row {
                                width: parent.width
                                Push {
                                    flatLook: true
                                    width: 33
                                    height: 34
                                    text: folded[cwd] ? "▷" : "▽"
                                    onClicked: {
                                        folded[cwd] = !folded[cwd];
                                        folded = clone(folded);
                                    }
                                }
                                Tick {
                                    width: parent.width - 38
                                    text: cwd
                                    checked: !draft.excluded[cwd]
                                    onClicked: {
                                        draft.excluded[cwd] = !checked;
                                        dlg.refresh();
                                    }
                                }
                            }
                            Repeater {
                                model: folded[cwd] ? [] : dlg.listing.filter(p => p.cwd === cwd)
                                Tick {
                                    x: 30
                                    width: parent.width - 45
                                    text: (modelData.title || tr2("제목 없는 채팅", "Untitled")) + "  ·  " + modelData.agent + "  ·  " + modelData.id.split(":")[1] + (modelData.status ? "  ·  " + (modelData.status === "stale" ? tr2("확인 필요", "Stale") : names[keys.indexOf(modelData.status)]) : "")
                                    ToolTip.visible: hovered
                                    ToolTip.text: text
                                    enabled: !draft.excluded[modelData.cwd]
                                    checked: enabled && !draft.excluded[modelData.id] && (draft.autoWatch || !!draft.included[modelData.id])
                                    onClicked: {
                                        draft.excluded[modelData.id] = !checked;
                                        draft.included[modelData.id] = checked;
                                        dlg.refresh();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
