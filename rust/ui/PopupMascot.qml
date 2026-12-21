import "DesktopGeometry.js" as Desktop
import QtQuick
import QtMultimedia

Window {
    id: pop
    transientParent: null
    required property var mascot
    required property string key
    property bool sequence: false
    property bool preview: false
    property bool placing: false
    property var opts: preferences(mascot, key)
    property var media: started ? (mascot.states[key] || {}) : {}
    property var sounds: media.sounds?.length ? media.sounds : (media.sound ? [media.sound] : [])
    property string sound: !started || media.soundEnabled === false || !sounds.length || placing ? "" : sounds[Math.floor(Math.random() * sounds.length)]
    property int monitor: Math.max(0, Qt.application.screens.findIndex(s => s.name === opts.monitorDevice))
    property var display: Qt.application.screens[monitor]
    property int sizePx: Math.round(176 * (opts.scale || 1))
    property int cx: opts.customLeft ?? (display.width - sizePx / 2 - 26)
    property int cy: opts.customTop ?? (display.height - sizePx / 2 - 46)
    property int offsetX: 0
    property int offsetY: 0
    property var extras: []
    property var previews: []
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus | (studio.db.settings.alwaysTop ? Qt.WindowStaysOnTopHint : 0)
    function trim(windows, keep) {
        while (windows.length > keep) {
            const w = windows.pop();
            w.hide();
            w.destroy();
        }
    }
    function layoutAt(device, x, y, previewOnly) {
        const parts = Desktop.pieces(Qt.application.screens, device, x, y, sizePx);
        const windows = previewOnly ? previews : extras;
        const first = previewOnly ? 0 : 1;
        for (let i = 0; i < parts.length; i++) {
            const part = parts[i];
            let w = pop;
            if (i >= first) {
                if (!windows[i-first])
                    windows.push(fragment.createObject(pop, {ghost:previewOnly}));
                w = windows[i-first];
            }
            w.offsetX = part.offsetX;
            w.offsetY = part.offsetY;
            w.width = part.width;
            w.height = part.height;
            native.place(w, part.device, part.x, part.y, previewOnly || studio.db.settings.alwaysTop,
                         opts.hideBehindTaskbar !== false);
            if (w !== pop && !w.visible)
                w.show();
        }
        trim(windows, Math.max(0, parts.length-first));
    }
    function positionNow() {
        layoutAt(display.name, cx, cy, false);
    }
    property string boostId: ""
    property bool started: false
    function retire() {
        handle.cancelEdit();
        trim(extras, 0);
        hide();
        started = false;
        if (boostId)
            studio.call("silence", boostId);
        boostId = "";
    }
    function begin(item, k, test, positioning, all) {
        mascot = item;
        opts = Qt.binding(() => preferences(mascot, key));
        key = k;
        preview = test;
        placing = positioning;
        sequence = all;
        cx = Qt.binding(() => opts.customLeft ?? (display.width - sizePx / 2 - 26));
        cy = Qt.binding(() => opts.customTop ?? (display.height - sizePx / 2 - 46));
        started = true;
        if(!artwork.video)playSound()
        positionNow();
        show();
    }
    function playSound(){
        if (!checking && started && !boostId && sound && (opts.volume ?? 1) > 0)
            boostId = studio.call("boost", {
                path: sound,
                gain: opts.volume ?? 1,
                speed: opts.speed || 1
            }) || "";
    }
    Component.onDestruction: if (boostId)
        studio.call("silence", boostId)
    Artwork {
        id: artwork
        opacity: handle.ghost ? 0 : 1
        onStartedVideo:pop.playSound()
        onFinished: if (!handle.destination && !pop.placing && (pop.preview || !pop.opts.holdUntilClick))
            studio.expire(pop)
        onFailed: msg => {
            studio.note = msg;
            studio.expire(pop);
        }
        x: pop.offsetX
        y: pop.offsetY
        width: pop.sizePx
        height: pop.sizePx
        media: pop.media
        rate: pop.opts.speed || 1
        gain: pop.sound || placing || checking ? 0 : (pop.opts.volume ?? 1)
        repeatMedia: !pop.sequence && (pop.opts.loop || (!pop.preview && pop.key === "idle"))
    }
    Timer {
        running: started && !handle.destination && !placing && !artwork.video && (preview || (key !== "idle" && opts.imageDurationMs !== 0 && !opts.holdUntilClick))
        interval: preview && opts.imageDurationMs === 0 ? (sequence ? 2000 : 10000) : Math.min(preview ? 10000 : 3600000, Math.max(200, opts.imageDurationMs ?? 2000) || 2000)
        onTriggered: studio.expire(pop)
    }
    // Keep the input surface fixed until release. Wayland pointer coordinates
    // are local to that surface, even while another output is under the cursor.
    Component {
        id: fragment
        Window {
            id: piece
            required property bool ghost
            property int offsetX: 0
            property int offsetY: 0
            transientParent: null
            color: "transparent"
            flags: pop.flags | (ghost ? Qt.WindowTransparentForInput : 0)
            Artwork {
                x: piece.offsetX
                y: piece.offsetY
                width: pop.sizePx
                height: pop.sizePx
                opacity: !piece.ghost && handle.ghost ? 0 : 1
                media: pop.media
                mirror: artwork
                frame: artwork.frame
                gain: 0
                rate: pop.opts.speed || 1
            }
            MouseArea {
                anchors.fill: parent
                objectName: "fragmentHandle"
                enabled: !piece.ghost
                cursorShape: handle.cursorShape
                preventStealing: true
                onPressed: e => handle.beginPress(e)
                onPositionChanged: e => { if (pressed) handle.movePress(e); }
                onCanceled: handle.cancelEdit()
                onReleased: e => handle.endPress(e)
            }
        }
    }
    MouseArea {
        id: handle
        objectName: "mascotHandle"
        anchors.fill: parent
        preventStealing: true
        cursorShape: pressed ? Qt.ClosedHandCursor : (placing ? Qt.OpenHandCursor : Qt.PointingHandCursor)
        property point pressPoint
        property point origin
        property var destination: null
        property bool ghost: false
        property bool cancelled: false
        function clearPreview() {
            native.trackDrag(null);
            if (ghost) {
                pop.trim(pop.previews, 0);
                ghost = false;
            }
        }
        function cancelEdit() {
            if (cancelled || !destination)
                return;
            cancelled = true;
            if (ghost && pop.placing)
                placement.moved(pop.cx, pop.cy, pop.display.name);
            clearPreview();
            destination = null;
        }
        onPressed: e => beginPress(e)
        onPositionChanged: e => { if (pressed) movePress(e); }
        onReleased: e => endPress(e)
        function beginPress(e) {
            cancelled = false;
            pressPoint = Qt.point(e.x, e.y);
            origin = Qt.point(display.virtualX + Math.max(0, Math.min(display.width, pop.cx)),
                              display.virtualY + Math.max(0, Math.min(display.height, pop.cy)));
            destination = {};
            native.trackDrag(handle);
        }
        onCanceled: cancelEdit()
        function movePress(e) {
            if (cancelled || !destination)
                return;
            const dx = e.x - pressPoint.x, dy = e.y - pressPoint.y;
            if (!ghost && Math.abs(dx) + Math.abs(dy) < 8)
                return;
            const pos = Desktop.locate(Qt.application.screens, origin.x + dx, origin.y + dy);
            destination = pos;
            ghost = true;
            pop.layoutAt(pos.monitorDevice, pos.customLeft, pos.customTop, true);
            if (pop.placing)
                placement.moved(pos.customLeft, pos.customTop, pos.monitorDevice);
        }
        function endPress(e) {
            if (cancelled || !destination)
                return;
            // Motion events can be coalesced before release. Use the final pointer position.
            movePress(e);
            const moved = !!ghost;
            const pos = destination;
            destination = null;
            clearPreview();
            if (!moved) {
                if (!pop.placing)
                    studio.acknowledge();
                return;
            }
            if (pop.placing) {
                placement.previewNow();
            } else if (studio.moveMascot(pop.mascot.id, pop.preview && !pop.sequence ? pop.key : "", pos)) {
                pop.opts = Object.assign({}, pop.opts, pos);
                pop.cx = pos.customLeft;
                pop.cy = pos.customTop;
                pop.positionNow();
            }
        }
    }
}
