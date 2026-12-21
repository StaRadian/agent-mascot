import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Dialogs

ApplicationWindow {
    id: studio
    property var dragSource: null
    property bool overShelf: false
    property bool dragging: false
    function clearDrag() {
        ghost.file = "";
        dragSource = null;
        overShelf = false;
        dragging = false;
    }
    Shortcut {
        sequence: "Escape"
        enabled: !!studio.dragSource
        onActivated: studio.clearDrag()
    }
    onActiveChanged: if (!active)
        clearDrag()
    function inShelf(area, x, y) {
        return chosenShelf.contains(area.mapToItem(chosenShelf, x, y));
    }
    property bool checkPassed: false
    visible: !startHidden
    title: "Agent Mascot"
    width: checking ? 1205 : Math.min(1205, Screen.desktopAvailableWidth - 24)
    height: checking ? 904 : Math.min(904, Screen.desktopAvailableHeight - 38)
    minimumWidth: 880
    minimumHeight: 685
    flags: Qt.Window | Qt.FramelessWindowHint
    SystemPalette { id: systemColors }
    readonly property string themeMode: (settings.visible ? settings.draft.theme : db.settings.theme) || "system"
    readonly property bool systemDark: Qt.styleHints.colorScheme === Qt.ColorScheme.Dark ||
        (Qt.styleHints.colorScheme !== Qt.ColorScheme.Light && systemColors.window.hslLightness < 0.5)
    readonly property MascotColors colors: MascotColors {
        dark: studio.themeMode === "dark" || (studio.themeMode !== "light" && studio.systemDark)
    }
    Connections {
        target: studio.colors
        function onDarkChanged() { native.updateIcons(studio.colors.dark, studio.systemDark); }
    }
    onSystemDarkChanged: if (colors) native.updateIcons(colors.dark, systemDark)
    palette.window: colors.paper
    palette.windowText: colors.ink
    palette.text: colors.ink
    palette.base: colors.surface
    palette.button: colors.surface
    palette.buttonText: colors.ink
    palette.placeholderText: colors.muted
    palette.highlight: colors.accentButton
    palette.highlightedText: colors.buttonInk
    color: studio.colors.paper
    property var db: JSON.parse(native.call("load"))
    property bool en: settings.opened ? settings.draft.english : db.settings.english
    property var keys: ["idle", "running", "needsAttention", "completed", "failed", "interrupted"]
    property var names: en ? ["Idle", "Running", "Attention", "Completed", "Failed", "Interrupted"] : ["대기 중", "작업 중", "확인 / 승인 필요", "응답 완료", "실패", "중단"]
    property string currentId: db.installed[db.installed.length - 1]?.id || ""
    property var current: db.installed.concat(db.selected).find(m => m.id === currentId) || null
    property string key: ""
    property var prefs: preferences(current, key)
    property var projects: []
    property var pops: []
    property string agent: ""
    property bool hookReceived: false
    property bool testing: false
    property var sequenceLeft: []
    property string note: ""
    property real usageSince: Date.now()
    property real ratio: db.ratio ?? 0.57
    property var waiting: []
    property string owner: ""
    property var pool: []
    property bool applying: false
    property bool canHistory: !transfer.visible && !confirmDelete.visible && !settings.visible && !editor.visible && !project.visible && !placement.visible
    function transferSettings(apply) {
        let source = db.installed.find(m => m.id === current?.sourceId);
        if (!source)
            return;
        let from = apply ? current : source, to = apply ? source : current;
        for (let k of ["volume", "speed", "loop", "scale", "position", "customLeft", "customTop", "monitorDevice", "hideBehindTaskbar", "events", "idleExplicit"])
            if (from[k] === undefined)
                delete to[k];
            else
                to[k] = clone(from[k]);
        for (let k of keys) {
            to.states[k].playback = clone(from.states[k].playback ?? null);
            to.states[k].soundEnabled = from.states[k].soundEnabled !== false;
        }
        stop();
        save(apply ? tr2("원본에 설정 적용", "Settings applied") : tr2("원본 설정 복원", "Settings restored"));
        idle();
    }
    function historyStep(back) {
        stop();
        let result = call(back ? "undo" : "redo");
        if (result) {
            db = result;
            ratio = db.ratio ?? 0.57;
            if (!current)
                currentId = db.installed[0]?.id || "";
            note = (back ? tr2("실행 취소", "Undo") : tr2("다시 실행", "Redo"))+" · "+(current?.name||"");
        }
        idle();
    }
    function releasePopup(w) {
        w.retire();
        if (pool.length < 8)
            pool = pool.concat([w]);
        else
            w.destroy();
    }
    function tr2(ko, english) {
        return en ? english : ko;
    }
    function clone(v) {
        return JSON.parse(JSON.stringify(v));
    }
    function call(op, v = null) {
        const r = JSON.parse(native.call(op, JSON.stringify(v)));
        if (r?.error) {
            note = r.error;
            return null;
        }
        return r;
    }
    function save(message = "",onlyCurrent=false, item=current) {
        let r = JSON.parse(native.call(onlyCurrent?"patch":"save", JSON.stringify(onlyCurrent?item:db)));
        if (r?.error) {
            note = r.error;
            db = call("load");
            return false;
        }
        db = Object.assign({}, db, {
            installed: db.installed.map(m => m.id === item?.id ? clone(m) : m),
            selected: db.selected.map(m => m.id === item?.id ? clone(m) : m)
        });
        note = message || tr2("변경 사항 저장됨", "Changes saved");
        return true;
    }
    function preferences(m, k) {
        if (!m)
            return {};
        const opts = m.states[k]?.playback || {};
        let p = Object.assign({}, m, opts);
        for (let name in opts)
            if (opts[name] === null)
                p[name] = m[name];
        return p;
    }
    function moveMascot(id, state, changes) {
        const item = db.selected.concat(db.installed).find(m => m.id === id);
        if (!item)
            return false;
        if (!state)
            Object.assign(item, changes);
        for (const k of state ? [state] : keys) {
            const media = item.states[k];
            if (media)
                media.playback = Object.assign({}, media.playback || {}, changes);
        }
        return save(tr2("위치 저장됨", "Position saved"), true, item);
    }
    function adjust(changes) {
        if (!current)
            return;
        if (!key)
            Object.assign(current, changes);
        for (let k of key ? [key] : keys) {
            let media = current.states[k];
            if (media)
                media.playback = Object.assign({}, media.playback || {}, changes);
        }
        return save(current.name + " · " + (key ? names[keys.indexOf(key)] : tr2("전체", "All")) + " · " + tr2("재생 설정 변경", "Playback changed"),true);
    }
    function mixed(name) {
        return !!current && !key && new Set(keys.map(k => preferences(current, k)[name])).size > 1;
    }
    function toggle(m, add) {
        if (add) {
            let c = clone(m);
            c.id = call("id");
            c.sourceId = m.id;
            db.selected.push(c);
            currentId = c.id;
        } else {
            db.selected = db.selected.filter(v => v.id !== m.id);
            currentId = m.sourceId;
            for (let w of pops.filter(w => w.mascot.id === m.id))
                expire(w);
        }
        save(m.name + " · " + (add ? tr2("선택 추가", "Added") : tr2("선택 해제", "Removed")));
        idle();
    }
    function stop() {
        for (let w of pops) {
            releasePopup(w);
        }
        pops = [];
        testing = false;
        sequenceLeft = [];
    }
    function expire(w) {
        if (!pops.includes(w))
            return;
        pops = pops.filter(p => p !== w);
        const previous = w.mascot;
        releasePopup(w);
        if (!pops.length) {
            testing = false;
            if (sequenceLeft.length)
                runSequence(previous, sequenceLeft);
            else
                idle();
        }
    }
    function runSequence(m, remaining) {
        const queue = remaining.filter(k => m.states[k]?.image);
        if (!queue.length) {
            stop();
            idle();
            return;
        }
        const k = queue[0];
        play(k, true, m, false, true);
        sequenceLeft = queue.slice(1);
        note = tr2("테스트", "Test") + "  ·  " + names[keys.indexOf(k)];
    }
    function enabledFor(item, k) {
        if (!item)
            return false;
        return item.events.includes(k) || (k === "idle" && db.settings.idle && !item.idleExplicit);
    }
    function idle() {
        if (placement.visible || editor.visible)
            return;
        if (waiting.length && !pops.length) {
            nextAlert();
            return;
        }
        if (!pops.length && db.settings.idle)
            play("idle", false);
    }
    function nextAlert() {
        if (!waiting.length || testing || placement.visible || editor.visible)
            return;
        const event = waiting.shift();
        agent = event.agent;
        owner = event.id;
        note = agent + "  ·  " + names[keys.indexOf(event.state)];
        play(event.state, false);
        if (!pops.length)
            Qt.callLater(idle);
    }
    function receive(event) {
        waiting = waiting.filter(e => e.id !== event.id || ["completed","failed","interrupted"].includes(e.state));
        if (event.state === "idle" || event.state === "stale") {
            if (event.state === "stale")
                note = tr2("5분 이상 갱신 없음 · 상태 확인 필요", "No updates for 5 minutes");
            if (owner === event.id && !testing && ["needsAttention","running"].includes(pops[0]?.key)) {
                stop();
                idle();
            }
            return;
        }
        waiting.push(event);
        const heads=new Set()
        let best=-1
        for(let i=0;i<waiting.length;i++){
            const e=waiting[i]
            if(heads.has(e.id))continue
            heads.add(e.id)
            if(best<0||e.priority>waiting[best].priority)best=i
        }
        if(best>0)waiting.unshift(waiting.splice(best,1)[0])
        if (!testing && (!pops.length || (owner===event.id&&["needsAttention","running"].includes(pops[0]?.key)) || pops[0].key === "idle" || (pops[0].key === "running" && event.priority > 1)))
            nextAlert();
    }
    function acknowledge() {
        if (!testing && agent && db.settings.activate && (tasks.item || Qt.platform.os === "windows") && pops.some(w => w.key !== "idle"))
            (tasks.item || native).activateAgent(agent);
        stop();
        idle();
    }
    function play(k, test, m = null, placing = false, sequence = false) {
        stop();
        testing = test;
        let windows = [];
        for (let item of m ? [m] : db.selected) {
            if (!item.states[k]?.image || (!test && !enabledFor(item, k)))
                continue;
            const w = pool.length ? pool.pop() : popupFactory.createObject(studio, {
                mascot: item,
                key: k
            });
            if (w) {
                w.begin(item, k, test, placing, sequence);
                windows.push(w);
            }
        }
        pops = windows;
        if (!pops.length)
            testing = false;
    }
    function exercise() {
        if (tasks.item)
            tasks.item.activateAgent("agent-mascot-nonexistent-check");
        play("completed", true, current);
        settings.edit();
    }
    function exerciseMore(step) {
        if (step === 1) {
            settings.tab = 2;
            settings.close();
            stop();
            const original = db.selected.length;
            topShelf.testAdd();
            if (db.selected.length !== original + 1)
                throw Error("add button");
            currentId = db.selected[db.selected.length - 1].id;
            key = "failed";
            adjust({
                speed: 1.5
            });
            if (prefs.speed !== 1.5 || db.selected[0].states.failed.playback.speed === 1.5)
                throw Error("independent state");
            transferSettings(true);
            if (db.installed[1].states.failed.playback.speed !== 1.5)
                throw Error("apply");
            historyStep(true);
            historyStep(false);
            editor.edit(current);
        } else if (step === 2) {
            editor.close();
            projects = [
                {
                    cwd: "/tmp/demo",
                    agent: "codex",
                    id: "codex:example"
                }
            ];
            project.edit();
        } else if (step === 3) {
            project.close();
            placement.edit();
        } else if (step === 4) {
            placement.close();
            key = "";
            editor.edit(null);
        } else if (step === 5) {
            editor.close();
            settings.edit();
            settings.tab = 2;
        } else {
            settings.close();
            placement.close();
            stop();
            studio.hide();
            play("running", false);
            if (pops.length !== 2 || !pops.every(w => w.visible))
                throw Error("multiple mascots");
            stop();
            runSequence(current, keys);
            for (let k of keys) {
                if (!pops.length || pops[0].key !== k)
                    throw Error("sequence " + k);
                expire(pops[0]);
            }
            if (testing || pops.length)
                throw Error("test did not stop");
            receive({
                id: "a",
                state: "needsAttention",
                agent: "codex",
                priority: 5
            });
            receive({
                id: "b",
                state: "completed",
                agent: "claude",
                priority: 3
            });
            if (owner !== "a" || waiting.length !== 1)
                throw Error("alert queue");
            stop();
            idle();
            if (owner !== "b")
                throw Error("alert delivery");
            stop();
            db.settings.idle = true;
            db.selected[0].idleExplicit = true;
            idle();
            if (pops.length !== 1)
                throw Error("idle exclusion");
            stop();
            db.settings.idle=false
            receive({id:"same",agent:"codex",state:"completed",priority:3})
            receive({id:"same",agent:"codex",state:"failed",priority:4})
            if(pops[0]?.key!=="completed"||waiting.length!==1)throw Error("same session queue")
            stop();idle();if(pops[0]?.key!=="failed")throw Error("same session delivery")
            stop()
            checkPassed = true;
            console.info("Agent Mascot UI checks passed");
        }
    }
    Component {
        id: popupFactory
        PopupMascot {}
    }
    Loader {
        id: tasks
        active: Qt.platform.os === "linux" && Qt.platform.pluginName === "wayland"
        source: "Tasks.qml"
    }
    Connections {
        target: Qt.application
        function onAboutToQuit() {
            if (!checking)
                studio.recordUsage();
        }
    }
    Connections {
        target: native
        function onRestore() {
            studio.showNormal();
            studio.raise();
            studio.requestActivate();
        }
    }
    onClosing: e => {
        if (inTray) {
            e.accepted = false;
            hide();
        } else
            Qt.quit();
    }
    Component.onCompleted: {
        native.updateIcons(colors.dark, systemDark);
        currentId = db.installed[db.installed.length - 1]?.id || "";
        idle();
    }
    Timer {
        running: !checking
        repeat: true
        interval: studio.visible?450:850
        onTriggered: {
            let result = call("poll");
            if (!result)
                return;
            if(result.projects)projects=result.projects;
            if (result.received)
                hookReceived = true;
            if (result.hookError)
                note = result.hookError;
            if (result.event)
                receive(result.event);
        }
    }
    Timer {
        running: !checking
        repeat: true
        interval: 30000
        onTriggered: studio.recordUsage()
    }
    function recordUsage() {
        let minutes = (Date.now() - usageSince) / 60000;
        usageSince = Date.now();
        const ids = new Set(db.selected.map(m => m.sourceId));
        for (let m of db.installed)
            if (ids.has(m.id))
                m.usage = (m.usage || 0) + minutes;
        if (ids.size)
            call("usage", db.installed);
    }
    Shortcut {
        sequence: "Ctrl+Z"
        enabled: studio.canHistory
        onActivated: historyStep(true)
    }
    Shortcut {
        sequences: ["Ctrl+Y", "Ctrl+Shift+Z"]
        enabled: studio.canHistory
        onActivated: historyStep(false)
    }
    Shortcut {
        sequence: "Ctrl+Q"
        onActivated: Qt.quit()
    }
    function zoom() {
        if (visibility === Window.Maximized)
            showNormal();
        else
            showMaximized();
    }
    Item {
        width: parent.width
        height: 41
        MouseArea {
            anchors.fill: parent
            onPressed: studio.startSystemMove()
            onDoubleClicked: studio.zoom()
        }
        Ink {
            text: "Agent Mascot"
            x: 19
            height: parent.height
            color: studio.colors.muted
            font.pixelSize: 21
        }
        Row {
            anchors.right: parent.right
            anchors.margins: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Repeater {
                model: ["Minimize", studio.visibility === Window.Maximized ? "Restore" : "Maximize", "Close"]
                Push {
                    width: 37
                    height: 25
                    symbol: modelData
                    danger: index === 2
                    onClicked: {
                        if (index === 0)
                            studio.showMinimized();
                        else if (index === 1)
                            studio.zoom();
                        else
                            studio.close();
                    }
                }
            }
        }
    }
    Item {
        id: left
        x: 29
        y: 65
        width: parent.width - 383
        height: parent.height - y - 90
        Shelf {
            id: topShelf
            installed: true
            width: parent.width
            height: Math.round((parent.height - 21) * ratio)
            items: studio.db.installed
        }
        MouseArea {
            y: topShelf.height
            height: 21
            width: parent.width
            cursorShape: Qt.SplitVCursor
            Rectangle {
                width: 38
                height: 2
                anchors.centerIn: parent
                color: studio.colors.line
            }
            onReleased: {
                db.ratio = ratio;
                save(tr2("목록 높이 변경", "Panel resized"));
            }
            onPositionChanged: e => {
                if (pressed)
                    ratio = Math.min(1 - 215 / (left.height - 21), Math.max(247 / (left.height - 21), (y + e.y - 10) / (left.height - 21)));
            }
        }
        Shelf {
            id: chosenShelf
            stroke: studio.dragging ? (studio.overShelf ? studio.colors.accent : studio.colors.orangeLine) : studio.colors.line
            color: studio.dragging && studio.overShelf ? studio.colors.selected : studio.colors.surface
            y: topShelf.height + 21
            width: parent.width
            height: parent.height - y
            items: studio.db.selected
        }
    }
    Paper {
        anchors.left: left.right
        anchors.leftMargin: 27
        y: left.y
        height: left.height
        width: 297
        ScrollView {
            id: details
            anchors.fill: parent
            anchors.margins: 19
            clip: true
            contentWidth: availableWidth
            contentHeight: controls.height
            visible: !!current
            Column {
                id: controls
                width: details.availableWidth
                spacing: 12
                Rectangle {
                    width: parent.width
                    height: Math.max(106, Math.min(194, studio.height - 625))
                    color: studio.colors.inset
                    Artwork {
                        anchors.fill: parent
                        anchors.margins: 10
                        media: current?.states[key] || {}
                        file: key ? (media.image || "") : (current?.coverImage || current?.states.idle?.image || "")
                        rate: prefs.speed || 1
                    }
                }
                Ink {
                    width: parent.width
                    height: 35
                    font.pixelSize: 26
                    text: current?.name || ""
                }
                RowLayout {
                    width: parent.width
                    Ink {
                        visible: !key
                        text: tr2("전체", "All")
                        Layout.fillWidth: true
                    }
                    Pick {
                        visible: !!key
                        Layout.fillWidth: true
                        model: names
                        currentIndex: keys.indexOf(key)
                        onActivated: i => key = keys[i]
                    }
                    Push {
                        symbol: key ? "Back" : "Settings"
                        text: key ? tr2("전체로", "All") : tr2("상태별 설정", "Per state")
                        height: 37
                        onClicked: key = key ? "" : "completed"
                    }
                }
                Tick {
                    visible: !!key
                    text: tr2("재생", "Play")
                    checked: studio.enabledFor(current, key)
                    onClicked: {
                        if (key === "idle")
                            current.idleExplicit = true;
                        current.events = current.events.filter(e => e !== key);
                        if (checked)
                            current.events.push(key);
                        for (let w of pops.filter(w => w.mascot.id === currentId && w.key === key))
                            expire(w);
                        save();
                        idle();
                    }
                }
                Column {
                    width: parent.width
                    spacing: 13
                    visible: !key || studio.enabledFor(current, key)
                    Meter {
                        width: parent.width
                        symbol: "Volume"
                        label: tr2("볼륨", "♫  Volume")
                        value: (prefs.volume ?? 1) * 100
                        suffix: "%"
                        mixed: studio.mixed("volume")
                        onEdited: v => studio.adjust({
                                volume: v / 100
                            })
                    }
                    Meter {
                        width: parent.width
                        symbol: "Speed"
                        label: tr2("재생 속도", "◴  Speed")
                        low: .25
                        high: 3
                        decimals: 2
                        value: prefs.speed || 1
                        suffix: "×"
                        mixed: studio.mixed("speed")
                        onEdited: v => studio.adjust({
                                speed: v
                            })
                    }
                    Meter {
                        visible: !!key && !/\.(mov|mp4|webm|mkv)$/i.test(current?.states[key]?.image || "")
                        width: parent.width
                        symbol: "Duration"
                        label: tr2("재생 시간", "Duration")
                        low: 0
                        high: 600
                        decimals: 1
                        value: (prefs.imageDurationMs ?? 2000) / 1000
                        suffix: value === 0 ? tr2(" 무제한", " unlimited") : " s"
                        onEdited: v => studio.adjust({
                                imageDurationMs: Math.round(v * 1000)
                            })
                    }
                    Row {
                        visible: !!key
                        Tick {
                            text: tr2("반복", "Loop")
                            checked: !!prefs.loop
                            onClicked: studio.adjust({
                                loop: checked
                            })
                        }
                        Tick {
                            text: tr2("확인하면 닫힘", "Hold until click")
                            checked: !!prefs.holdUntilClick
                            onClicked: studio.adjust({
                                holdUntilClick: checked
                            })
                        }
                    }
                    Tick {
                        text: tr2("작업표시줄 뒤로", "Avoid taskbar")
                        checked: prefs.hideBehindTaskbar !== false
                        onClicked: studio.adjust({
                            hideBehindTaskbar: checked
                        })
                    }
                    Push {
                        width: parent.width
                        symbol: "Position"
                        text: tr2("위치 크기 변경", "Position and size") + (["scale", "customLeft", "customTop", "monitorDevice"].some(k => studio.mixed(k)) ? " ??" : "")
                        onClicked: placement.edit()
                    }
                    Push {
                        width: parent.width
                        primary: true
                        symbol: testing ? "Stop" : "Play"
                        text: testing ? tr2("테스트 중지", "Stop test") : tr2("테스트", "Test")
                        onClicked: {
                            if (testing) {
                                stop();
                                idle();
                            } else if (key)
                                play(key, true, current);
                            else
                                runSequence(current, keys);
                        }
                    }
                }
                Push {
                    visible: !key && !current?.sourceId
                    width: parent.width
                    symbol: "Edit"
                    text: tr2("마스코트 수정", "Edit mascot")
                    onClicked: editor.edit(current)
                }
                Row {
                    width: parent.width
                    visible: !key && !!current?.sourceId
                    spacing: 8
                    Push {
                        width: (parent.width - 8) / 2
                        danger: true
                        symbol: "Reset"
                        text: tr2("설정 초기화", "Reset")
                        onClicked: {
                            applying = false;
                            transfer.open();
                        }
                    }
                    Push {
                        width: (parent.width - 8) / 2
                        symbol: "Apply"
                        text: tr2("설정 적용", "Apply")
                        onClicked: {
                            applying = true;
                            transfer.open();
                        }
                    }
                }
            }
        }
    }
    Image {
        source: studio.colors.dark ? "Branding/mas-cat.png" : "Branding/mas-cat-black.png"
        opacity: .29
        width: 180
        height: 180
        fillMode: Image.PreserveAspectFit
        x: -36
        y: parent.height - 150
    }
    Row {
        id: footer
        anchors.right: parent.right
        anchors.rightMargin: 29
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 25
        spacing: 12
        Push {
            flatLook: true
            text: tr2("전체 테스트 중지", "Stop tests")
            onClicked: {
                stop();
                idle();
            }
        }
        Push {
            primary: true
            symbol: "Add"
            objectName: "registerMascot"
            text: tr2("마스코트 등록", "Add mascot")
            onClicked: editor.edit(null)
        }
        Push {
            symbol: "Folder"
            text: tr2("감시 프로젝트 선택", "Watch projects")
            onClicked: project.edit()
        }
        Push {
            symbol: "Settings"
            text: tr2("설정", "Settings")
            onClicked: settings.edit()
        }
    }
    Ink {
        x: 135
        width: Math.max(0, footer.x - 150)
        y: footer.y
        height: 42
        text: note
        HoverHandler {
            id: feedbackHover
        }
        ToolTip.visible: feedbackHover.hovered && note !== ""
        ToolTip.text: note
        font.pixelSize: 18
        horizontalAlignment: Text.AlignRight
    }
    Artwork {
        id: ghost
        enabled: false
        z: 10
        opacity: .65
        width: 110
        height: 110
    }
    Preferences {
        id: settings
    }
    Projects {
        id: project
    }
    Editor {
        id: editor
    }
    Placement {
        id: placement
    }
    Sheet {
        id: transfer
        width: 540
        height: 204
        title: applying ? tr2("설정 적용 확인", "Apply settings") : tr2("설정 초기화 확인", "Reset settings")
        Ink {
            anchors.fill: parent
            wrapMode: Text.Wrap
            text: applying ? tr2("현재 설정을 설치됨 원본에 적용할까요? 다른 복사본은 유지됩니다.", "Apply to installed mascot? Other copies are unchanged.") : tr2("설치됨 원본의 설정으로 되돌릴까요?", "Restore settings from installed mascot?")
        }
        onCommit: {
            studio.transferSettings(applying);
            close();
        }
    }
    Popup {
        id: confirmDelete
        anchors.centerIn: parent
        modal: true
        padding: 24
        background: Paper {}
        contentItem: Column {
            spacing: 18
            Ink {
                text: tr2("목록에서 삭제할까요? 파일은 보존됩니다.", "Remove from library? Files will be kept.")
            }
            Row {
                spacing: 10
                Push {
                    text: tr2("취소", "Cancel")
                    onClicked: confirmDelete.close()
                }
                Push {
                    text: tr2("삭제", "Remove")
                    danger: true
                    onClicked: {
                        const id = currentId;
                        stop();
                        db.installed = db.installed.filter(m => m.id !== id);
                        db.selected = db.selected.filter(m => m.sourceId !== id);
                        currentId = db.installed[0]?.id || "";
                        save();
                        confirmDelete.close();
                        idle();
                    }
                }
            }
        }
    }
    Repeater {
        model: [Qt.LeftEdge, Qt.RightEdge, Qt.TopEdge, Qt.BottomEdge, Qt.BottomEdge | Qt.RightEdge]
        MouseArea {
            width: index < 2 ? 6 : index === 4 ? 14 : studio.width
            height: index < 2 ? studio.height : index === 4 ? 14 : 6
            x: index === 1 || index === 4 ? studio.width - width : 0
            y: index >= 3 ? studio.height - height : 0
            cursorShape: index < 2 ? Qt.SizeHorCursor : index === 4 ? Qt.SizeFDiagCursor : Qt.SizeVerCursor
            onPressed: studio.startSystemResize(modelData)
        }
    }
}
