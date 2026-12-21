import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs

Sheet {
    id: dlg
    title: editing ? tr2("마스코트 수정", "Edit mascot") : tr2("마스코트 등록", "Add mascot")
    property bool libraryTab: true
    property var imported: null
    confirmText: editing ? tr2("저장", "Save") : tr2("등록", "Add")
    function assignFiles(slot, urls) {
        const paths = Array.from(urls, u => native.path(u));
        if (!paths.length || paths.some(p => !p))
            return false;
        if (slot !== "cover" && paths.every(p => /\.(wav|mp3|ogg|m4a|flac)$/i.test(p))) {
            draft.states[slot].sounds = [...new Set(paths)];
            draft.states[slot].sound = null;
            draft.states[slot].soundEnabled = true;
        } else if (paths.length === 1 && (/\.(png|jpe?g|webp|gif)$/i.test(paths[0]) || (slot !== "cover" && /\.(mp4|mov|mkv|webm)$/i.test(paths[0])))) {
            if (slot === "cover")
                draft.coverImage = paths[0];
            else
                draft.states[slot].image = paths[0];
        } else {
            errorText = tr2("이미지·영상 한 개 또는 소리 파일을 놓으세요", "Drop one visual or audio files");
            return false;
        }
        errorText = "";
        draft = clone(draft);
        return true;
    }
    function loadFolder(url) {
        let m = call("import", native.path(url));
        imported = m;
        if (!m) {
            errorText = studio.note;
            return;
        }
        errorText = "";
    }
    property bool editing: false
    property var draft: ({
            states: {}
        })
    property string field: ""
    function edit(m) {
        editing = !!m;
        libraryTab = !editing;
        imported = null;
        errorText = "";
        if (m)
            draft = clone(m);
        else {
            let n = {
                id: call("id"),
                name: "",
                states: {},
                events: keys.slice(1),
                volume: 1,
                speed: 1,
                scale: 1,
                loop: false
            };
            for (let k of keys)
                n.states[k] = {
                    image: "",
                    sounds: [],
                    playback: {
                        holdUntilClick: k === "needsAttention"
                    }
                };
            draft = n;
        }
        open();
    }
    function copied(url) {
        return native.path(url);
    }
    FolderDialog {
        id: folder
        onAccepted: dlg.loadFolder(selectedFolder)
    }
    onCommit: {
        if (libraryTab && !imported) {
            errorText = tr2("라이브러리 폴더를 선택하세요", "Choose a library");
            return;
        }
        if (!libraryTab)
            draft.name = nameField.text.trim();
        const candidate = clone(libraryTab ? imported : draft);

        if (!candidate.name) {
            errorText = tr2("이름을 입력하세요", "Enter a name");
            return;
        }
        if (!editing)
            candidate.installedAt = new Date().toISOString();
        const saved = call("install", candidate);
        if (!saved) {
            errorText = studio.note;
            return;
        }
        if (editing)
            Object.assign(current, saved);
        else
            db.installed.push(saved);
        currentId = saved.id;
        if (!save(saved.name + " · " + tr2("저장", "Saved"))) {
            errorText = studio.note;
            return;
        }
        close();
        stop();
        idle();
    }
    Column {
        anchors.fill: parent
        spacing: 14
        Row {
            visible: !editing
            spacing: 6
            Push {
                text: tr2("라이브러리", "Library")
                primary: libraryTab
                onClicked: {
                    libraryTab = true;
                    dlg.errorText = "";
                }
            }
            Push {
                text: tr2("직접 만들기", "Create")
                primary: !libraryTab
                onClicked: {
                    libraryTab = false;
                    dlg.errorText = "";
                }
            }
        }
        Paper {
            width: parent.width
            height: parent.height - 62
            visible: libraryTab
            stroke: drop.containsDrag ? studio.colors.accent : studio.colors.line
            Column {
                anchors.centerIn: parent
                spacing: 16
                width: parent.width - 40
                Artwork {
                    width: 230
                    height: 196
                    anchors.horizontalCenter: parent.horizontalCenter
                    file: imported?.coverImage || imported?.states.idle?.image || ""
                    visible: !!imported
                }
                Ink {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: 26
                    text: imported?.name || tr2("폴더 또는 mascot.json을 여기에 끌어 놓으세요", "Drop a folder or mascot.json here")
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12
                    Push {
                        text: tr2("라이브러리 폴더 선택", "Choose folder")
                        primary: true
                        onClicked: folder.open()
                    }
                    Push {
                        text: tr2("파일 선택", "Choose file")
                        onClicked: bundle.open()
                    }
                }
            }
            DropArea {
                id: drop
                anchors.fill: parent
                objectName: "libraryDrop"
                onEntered: e => e.accepted = e.hasUrls && e.urls.length === 1
                onDropped: e => {
                    if (e.urls.length === 1) {
                        dlg.loadFolder(e.urls[0]);
                        if (imported)
                            e.acceptProposedAction();
                    }
                }
            }
        }
        Row {
            visible: !libraryTab
            spacing: 12
            Field {
                id: nameField
                width: 370
                text: draft.name || ""
                placeholderText: tr2("마스코트 이름", "Mascot name")
                onTextEdited: draft.name = text
            }
        }
        Paper {
            visible: !libraryTab
            width: parent.width
            height: parent.height - (editing ? 60 : 114)
            ScrollView {
                id: sc
                anchors.fill: parent
                anchors.margins: 12
                clip: true
                contentWidth: availableWidth
                contentHeight: list.height
                Column {
                    id: list
                    width: sc.availableWidth
                    Repeater {
                        model: ["cover"].concat(studio.keys)
                        Item {
                            width: list.width
                            height: 70
                            Rectangle {
                                anchors.fill: parent
                                color: studio.colors.selected
                                visible: slotDrop.containsDrag
                            }
                            Row {
                                property var item: draft.states[modelData] || {}
                                height: 70
                                spacing: 10
                                Ink {
                                    width: 124
                                    height: 62
                                    text: index ? names[index - 1] : tr2("대표 이미지", "Cover")
                                }
                                Artwork {
                                    height: 61
                                    width: 72
                                    file: (index ? parent.item.image : draft.coverImage) || ""
                                }
                                Push {
                                    y: 10
                                    width: 110
                                    text: index ? tr2("이미지 / 영상", "Media") : tr2("이미지", "Image")
                                    onClicked: {
                                        dlg.field = modelData;
                                        imagePicker.open();
                                    }
                                }
                                Push {
                                    y: 10
                                    width: 55
                                    danger: true
                                    text: "×"
                                    enabled: !!(index ? parent.item.image : draft.coverImage)
                                    onClicked: {
                                        if (index)
                                            parent.item.image = "";
                                        else
                                            draft.coverImage = "";
                                        draft = clone(draft);
                                    }
                                }
                                Push {
                                    y: 10
                                    visible: index > 0
                                    width: 104
                                    text: tr2("소리", "Sound") + "  (" + (parent.item.sounds?.length || (parent.item.sound ? 1 : 0)) + ")"
                                    onClicked: {
                                        dlg.field = modelData;
                                        soundPicker.open();
                                    }
                                }
                                Push {
                                    y: 10
                                    visible: index > 0
                                    text: tr2("소리 제거", "Clear sound")
                                    onClicked: {
                                        parent.item.sounds = [];
                                        parent.item.sound = null;
                                        draft = clone(draft);
                                    }
                                }
                                Push {
                                    y: 10
                                    visible: index > 0
                                    text: tr2("테스트", "Test")
                                    onClicked: play(modelData, true, draft)
                                }
                            }
                            DropArea {
                                id: slotDrop
                                objectName: "drop-" + modelData
                                anchors.fill: parent
                                onEntered: e => e.accepted = e.hasUrls
                                onDropped: e => {
                                    if (dlg.assignFiles(modelData, e.urls))
                                        e.acceptProposedAction();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    onClosed: {
        stop();
        idle();
    }
    FileDialog {
        id: imagePicker
        nameFilters: dlg.field === "cover" ? ["Image (*.png *.jpg *.jpeg *.webp *.gif)"] : ["Media (*.png *.jpg *.jpeg *.webp *.gif *.mov *.mkv *.mp4 *.webm)"]
        onAccepted: {
            let path = dlg.copied(selectedFile);
            if (!path)
                return;
            if (dlg.field === "cover")
                draft.coverImage = path;
            else
                draft.states[dlg.field].image = path;
            draft = clone(draft);
        }
    }
    FileDialog {
        id: soundPicker
        fileMode: FileDialog.OpenFiles
        nameFilters: ["Audio (*.wav *.mp3 *.ogg *.m4a *.flac)"]
        onAccepted: {
            let s = draft.states[dlg.field];
            s.sounds = selectedFiles.map(f => dlg.copied(f)).filter(Boolean);
            s.sound = null;
            s.soundEnabled = true;
            draft = clone(draft);
        }
    }
    FileDialog {
        id: bundle
        nameFilters: ["Agent Mascot (mascot.json)"]
        onAccepted: dlg.loadFolder(selectedFile)
    }
}
