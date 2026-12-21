import QtQuick
import QtQuick.Controls.Basic

TextField {
    implicitHeight: 38
    leftPadding: 10
    rightPadding: 10
    color: studio.colors.ink
    font.pixelSize: 14
    background: Paper {
        stroke: parent.activeFocus ? studio.colors.accent : studio.colors.line
    }
}
