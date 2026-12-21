import QtQuick
import QtQuick.Controls.Basic

Paper {
    id: box
    property string symbol: ""
    property string label
    property string suffix: ""
    property real low: 0
    property real high: 200
    property real value: 0
    property int decimals: 0
    property bool mixed: false
    signal edited(real v)
    signal previewChangedByDrag(real v)
    signal dragCancelled
    property bool dragging:mouse.pressed
    implicitHeight: 42
    implicitWidth: 240
    property real shown: mouse.pressed ? mouse.preview : value
    stroke: mouse.containsMouse ? studio.colors.emphasis : studio.colors.line
    Rectangle {
        x: 2
        y: 2
        height: parent.height - 4
        color: studio.colors.valueFill
        visible: !box.mixed || mouse.pressed
        width: (parent.width - 4) * Math.max(0, Math.min(1, (box.shown - box.low) / (box.high - box.low)))
    }
    PencilIcon {
        visible: !!box.symbol
        kind: box.symbol
        x: 9
        anchors.verticalCenter: parent.verticalCenter
    }
    Ink {
        anchors.fill: parent
        anchors.leftMargin: box.symbol ? 35 : 11
        text: box.label
        font.pixelSize: 20
    }
    Text {
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        visible: !entry.visible
        font.pixelSize: 13
        color: studio.colors.ink
        text: box.mixed && !mouse.pressed ? "??" : box.shown.toFixed(box.decimals) + box.suffix
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.SizeHorCursor
        property real origin
        property real preview
        property bool cancelled: false
        preventStealing: true
        function cancelEdit() {
            cancelled = true;
            preview = box.value;
            box.dragCancelled();
        }
        onCanceled:{native.trackDrag(null);cancelEdit()}
        property bool moved
        onPressed: e => {
            native.trackDrag(mouse);cancelled = false;
            origin = e.x;
            preview = box.value;
            moved = false;
            forceActiveFocus();
        }
        onPositionChanged: e => {
            if (!pressed || cancelled)
                return;
            if (Math.abs(e.x - origin) > 2)
                moved = true;
            if (moved)
                preview = Math.max(box.low, Math.min(box.high, box.value + (e.x - origin) * (box.high - box.low) / width * (e.modifiers & Qt.ShiftModifier ? .1 : 1)));
            if (moved)
                box.previewChangedByDrag(Number(preview.toFixed(box.decimals)));
        }
        onReleased: {
            native.trackDrag(null)
            if (cancelled)
                return;
            if (moved)
                box.edited(Number(preview.toFixed(box.decimals)));
            else {
                entry.visible = true;
                entry.text = box.value.toFixed(box.decimals);
                entry.forceActiveFocus();
                entry.selectAll();
            }
        }
        Keys.onEscapePressed:e=> {
            e.accepted=true;cancelEdit();
        }
    }
    TextField {
        id: entry
        color: studio.colors.ink
        background: Paper { stroke: studio.colors.accent }
        visible: false
        anchors.right: parent.right
        width: 92
        height: parent.height
        horizontalAlignment: Text.AlignHCenter
        onEditingFinished: {
            if (!visible)
                return;
            visible = false;
            let v = Number(text);
            if (isFinite(v))
                box.edited(Math.max(box.low, Math.min(box.high, v)));
        }
        Keys.onEscapePressed: {
            visible = false;
            mouse.forceActiveFocus();
        }
    }
}
