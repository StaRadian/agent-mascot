import "DesktopGeometry.js" as Desktop
import QtQuick
import QtQuick.Controls.Basic

Sheet {
    id: dlg
    closePolicy:scaleControl.dragging?0:Popup.CloseOnEscape
    width: 478
    height: 390
    title: tr2("위치 크기 변경", "Position and size")
    property var draft: ({})
    property int monitor: Math.max(0, Qt.application.screens.findIndex(s => s.name === draft.monitorDevice))
    property var display: Qt.application.screens[monitor]
    property var outputs: Qt.application.screens
    function coordinate(axis, v) {
        const x = axis ? display.virtualX + draft.customLeft : v;
        const y = axis ? v : display.virtualY + draft.customTop;
        return Desktop.locate(outputs, x, y);
    }
    function selectOutput(i) {
        const s = outputs[i];
        draft.customLeft = Math.round(draft.customLeft * s.width / display.width);
        draft.customTop = Math.round(draft.customTop * s.height / display.height);
        draft.monitorDevice = s.name;
        previewNow();
    }
    function edit() {
        draft = {
            scale: prefs.scale || 1,
            monitorDevice: prefs.monitorDevice || Qt.application.screens[0].name,
            position: "custom-center",
            customLeft: prefs.customLeft,
            customTop: prefs.customTop
        };
        draft.customLeft = draft.customLeft ?? Math.round(display.width - 88 * draft.scale - 26);
        draft.customTop = draft.customTop ?? Math.round(display.height - 88 * draft.scale - 46);
        draft.customLeft = Math.max(0, Math.min(display.width, draft.customLeft));
        draft.customTop = Math.max(0, Math.min(display.height, draft.customTop));
        draft.monitorDevice = display.name;
        open();
        previewNow();
    }
    function live(changes) {
        let w = studio.pops[0];
        if (!w?.placing)
            return;
        const v = Object.assign({}, draft, changes);
        w.opts = Object.assign({}, w.opts, v);
        w.cx = v.customLeft;
        w.cy = v.customTop;
        w.positionNow();
    }
    function previewNow() {
        draft = clone(draft);
        if (studio.pops[0]?.placing) {
            live({});
            return;
        }
        let m = clone(current), k = studio.key || "idle";
        if (!m.states[k]?.image)
            m.states[k] = Object.assign({}, m.states[k], {
                image: m.coverImage || keys.map(x => m.states[x].image).find(Boolean)
            });

        m.states[k].playback = Object.assign({}, m.states[k].playback || {}, draft);
        play(k, true, m, true);
    }
    function moved(x, y, device) {
        draft.monitorDevice = device;
        draft.customLeft = x;
        draft.customTop = y;
        draft = clone(draft);
    }
    onCommit: {
        if (!studio.adjust(draft)) {
            errorText = studio.note;
            return;
        }
        close();
    }
    onClosed: {
        stop();
        idle();
    }
    Column {
        anchors.fill: parent
        spacing: 13
        Pick {
            width: parent.width
            model: Qt.application.screens.map(s => s.name + "   " + s.width + " × " + s.height)
            currentIndex: dlg.monitor
            onActivated: i => dlg.selectOutput(i)
        }
        Row {
            width: parent.width
            spacing: 10
            Repeater {
                model: ["X", "Y"]
                Meter {
                    width: (parent.width - 10) / 2
                    objectName: "pos"+modelData
                    label: modelData
                    onPreviewChangedByDrag: v => dlg.live(dlg.coordinate(index, v))
                    onDragCancelled: dlg.live({})
                    property real origin: index ? dlg.display.virtualY : dlg.display.virtualX
                    low: Math.min(...dlg.outputs.map(s => index ? s.virtualY : s.virtualX))
                    high: Math.max(...dlg.outputs.map(s => index ? s.virtualY + s.height : s.virtualX + s.width))
                    value: origin + ((index ? draft.customTop : draft.customLeft) || 0)
                    onEdited: v => {
                        Object.assign(draft, dlg.coordinate(index, v));
                        dlg.previewNow();
                    }
                }
            }
        }
        Meter {
            width: parent.width
            id:scaleControl
            objectName: "scaleMeter"
            label: tr2("크기", "Scale")
            onPreviewChangedByDrag: v => dlg.live({
                    scale: v / 100
                })
            onDragCancelled: dlg.live({})
            low: 40
            high: 300
            value: (draft.scale || 1) * 100
            suffix: "%"
            onEdited: v => {
                draft.scale = v / 100;
                dlg.previewNow();
            }
        }
        Row {
            spacing: 10
            Repeater {
                model: en ? ["Bottom left", "Center", "Bottom right"] : ["왼쪽 아래", "가운데", "오른쪽 아래"]
                Push {
                    width: 139
                    text: modelData
                    onClicked: {
                        let r = 88 * draft.scale;
                        draft.customLeft = index === 0 ? r + 25 : index === 1 ? dlg.display.width / 2 : dlg.display.width - r - 25;
                        draft.customTop = index === 1 ? dlg.display.height / 2 : dlg.display.height - r - 46;
                        dlg.previewNow();
                    }
                }
            }
        }
    }
}
