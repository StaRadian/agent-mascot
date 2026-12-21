import QtQuick
import QtQuick.Controls.Basic

Button {
    id: b
    property string symbol: ""
    property bool marked: false
    property bool primary: false
    property bool danger: false
    property bool flatLook: false
    implicitHeight: 42
    implicitWidth: Math.max(56, caption.implicitWidth + (symbol ? 45 : 28))
    hoverEnabled: true
    opacity: enabled ? 1 : .45
    padding: 4
    background: Paper {
        lines: !b.flatLook
        color: b.primary ? (b.down || b.hovered ? studio.colors.accentButton : studio.colors.button) : b.down ? studio.colors.selected : b.flatLook ? "transparent" : studio.colors.surface
        stroke: b.marked || b.hovered || b.activeFocus ? studio.colors.emphasis : b.flatLook ? "transparent" : b.primary ? studio.colors.button : studio.colors.line
    }
    contentItem: Item {
        Row {
            anchors.centerIn: parent
            spacing: 5
            PencilIcon {
                visible: !!b.symbol
                kind: b.symbol
                ink: caption.color
                anchors.verticalCenter: parent.verticalCenter
            }
            Ink {
                id: caption
                visible: !!b.text
                text: b.text
                font.pixelSize: 20
                color: b.primary ? studio.colors.buttonInk : b.danger ? studio.colors.danger : studio.colors.ink
            }
        }
    }
}
