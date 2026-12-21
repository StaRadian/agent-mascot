import QtQuick
import QtQuick.Controls.Basic

CheckBox {
    id: b
    padding: 3
    implicitHeight: 34
    indicator: Paper {
        width: 15
        height: 15
        x: 4
        anchors.verticalCenter: parent.verticalCenter
        stroke: b.hovered ? studio.colors.emphasis : studio.colors.line
        PencilIcon {
            anchors.centerIn: parent
            visible: b.checked
            kind: "Apply"
            ink: studio.colors.accent
        }
    }
    contentItem: Ink {
        text: b.text
        leftPadding: 23
        font.pixelSize: 20
    }
}
