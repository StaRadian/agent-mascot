import QtQuick
import QtQuick.Controls.Basic

ComboBox {
    id: b
    implicitHeight: 38
    implicitWidth: 145
    leftPadding: 10
    rightPadding: 24
    font.family: pen
    font.pixelSize: 20
    indicator: PencilIcon {
        kind: "ChevronDown"
        width: 15
        height: 15
        x: b.width - 21
        anchors.verticalCenter: parent.verticalCenter
    }
    contentItem: Ink {
        text: b.displayText
        font.pixelSize: 20
    }
    background: Paper {
        stroke: b.hovered ? studio.colors.emphasis : studio.colors.line
    }
    delegate: ItemDelegate {
        width: b.width
        height: 36
        contentItem: Ink {
            text: modelData
            font.pixelSize: 20
        }
        background: Rectangle {
            color: parent.highlighted || parent.hovered ? studio.colors.selected : studio.colors.surface
        }
        highlighted: b.highlightedIndex === index
    }
    popup: Popup {
        y: b.height
        width: b.width
        padding: 1
        implicitHeight: Math.min(300, contentItem.implicitHeight + 2)
        contentItem: ListView {
            implicitHeight: contentHeight
            clip: true
            model: b.popup.visible ? b.delegateModel : null
            currentIndex: b.highlightedIndex
            ScrollBar.vertical: ScrollBar {}
        }
        background: Paper {}
    }
}
