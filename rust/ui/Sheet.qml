import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: sheet
    property string confirmText: tr2("확인", "OK")
    property string title
    signal commit
    property string errorText: ""
    anchors.centerIn: parent
    modal: true
    focus: true
    width: Math.min(850, studio.width - 42)
    height: Math.min(720, studio.height - 34)
    padding: 20
    topPadding: 59
    bottomPadding: 82
    closePolicy: Popup.CloseOnEscape
    background: Paper {
        color: studio.colors.paper
        Ink {
            x: 15
            y: 8
            text: sheet.title
            color: studio.colors.muted
        }
        Push {
            symbol: "Close"
            width: 37
            height: 26
            anchors.right: parent.right
            anchors.rightMargin: 10
            y: 8
            danger: true
            onClicked: sheet.close()
        }
        Ink {
            x: 22
            y: parent.height - 56
            width: parent.width - 290
            text: sheet.errorText
            color: studio.colors.danger
            font.pixelSize: 18
        }
        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 20
            spacing: 12
            Push {
                width: 98
                text: tr2("취소", "Cancel")
                onClicked: sheet.close()
            }
            Push {
                width: 98
                primary: true
                text: sheet.confirmText
                onClicked: sheet.commit()
            }
        }
    }
}
