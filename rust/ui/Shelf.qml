import QtQuick
import QtQuick.Controls.Basic

Paper {
    id: panel
    function testAdd() {
        cards.itemAt(1).clickAdd();
    }
    property bool installed: false
    property var items: []
    property var sorted: {
        let a = items.slice();
        if (installed && studio.db.sort === 1)
            a.sort((a, b) => a.name.localeCompare(b.name));
        if (installed && studio.db.sort === 0)
            a.sort((a, b) => (Date.parse(b.installedAt) || 0) - (Date.parse(a.installedAt) || 0));

        if (installed && studio.db.sort >= 2)
            a.sort((a, b) => (b.usage || 0) - (a.usage || 0) || a.name.localeCompare(b.name));
        return a;
    }
    Ink {
        x: 19
        y: 16
        height: 31
        font.pixelSize: 24
        text: installed ? tr2("설치됨", "Installed") : tr2("선택됨", "Selected")
    }
    Pick {
        visible: installed
        anchors.right: parent.right
        anchors.rightMargin: 20
        y: 16
        width: 122
        height: 32
        model: en ? ["Installed", "Name", "Usage"] : ["설치 날짜", "이름", "선호순"]
        currentIndex: studio.db.sort >= 2 ? 2 : studio.db.sort
        onActivated: i => {
            studio.db.sort = i === 2 ? 3 : i;
            save();
        }
    }
    ScrollView {
        id: scroll
        anchors.fill: parent
        anchors.margins: 18
        anchors.topMargin: 61
        anchors.bottomMargin: installed ? 69 : 17
        clip: true
        contentWidth: availableWidth
        contentHeight: grid.height
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical: ScrollBar {
            policy: grid.height > scroll.height ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded
            visible: grid.height > scroll.height
            width: 13
            contentItem: Paper {
                color: studio.colors.valueFill
                implicitWidth: 10
            }
            background: Paper {}
        }
        Flow {
            id: grid
            width: scroll.availableWidth - 14
            padding: 6
            spacing: 13
            Repeater {
                id: cards
                model: panel.sorted
                delegate: Paper {
                    id: card
                    function clickAdd() {
                        pickCard.clicked();
                    }
                    required property var modelData
                    required property int index
                    width: 145
                    height: 145
                    stroke: area.containsMouse ? studio.colors.emphasis : studio.currentId === modelData.id ? studio.colors.accent : studio.colors.line
                    Paper {
                        anchors.fill: parent
                        anchors.margins: 11
                        clip: true
                        color: studio.colors.inset
                        Artwork {
                            anchors.fill: parent
                            anchors.margins: 3
                            property real viewportY: card.y - scroll.contentItem.contentY
                            renderActive: studio.visible && viewportY < scroll.height && viewportY + card.height > 0
                            file: card.modelData.coverImage || card.modelData.states.idle?.image || ""
                            scale: area.containsMouse ? 1.15 : 1
                            Behavior on scale {
                                NumberAnimation {
                                    duration: 120
                                }
                            }
                        }
                        Rectangle {
                            color: studio.colors.badge
                            x: 4
                            y: parent.height - 36
                            height: 30
                            width: parent.width - 8
                            Ink {
                                anchors.fill: parent
                                horizontalAlignment: Text.AlignHCenter
                                font.pixelSize: 19
                                text: {
                                    let n = panel.sorted.slice(0, card.index).filter(v => v.sourceId === card.modelData.sourceId).length;
                                    return card.modelData.name + (!installed && n ? " · " + (n + 1) : "");
                                }
                            }
                        }
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        property point start
                        property bool moving: false
                        onPressed: e => {
                            start = Qt.point(e.x, e.y);
                            moving = false;
                            studio.dragSource = area;
                            studio.currentId = card.modelData.id;
                        }
                        onPositionChanged: e => {
                            if (!pressed || studio.dragSource !== area)
                                return;
                            if (Math.abs(e.y - start.y) > 10 || Math.abs(e.x - start.x) > 10)
                                moving = true;
                            if (moving) {
                                let p = mapToItem(studio.contentItem, e.x, e.y);
                                studio.dragging = true;
                                studio.overShelf = studio.inShelf(area, e.x, e.y);
                                ghost.x = p.x - 55;
                                ghost.y = p.y - 55;
                                ghost.file = card.modelData.coverImage || card.modelData.states.idle?.image || "";
                            }
                        }
                        onCanceled: studio.clearDrag()
                        onReleased: e => {
                            const apply = studio.dragSource === area && moving && studio.inShelf(area, e.x, e.y) === panel.installed;
                            studio.clearDrag();
                            if (apply)
                                studio.toggle(card.modelData, panel.installed);
                        }
                        onDoubleClicked: studio.toggle(card.modelData, panel.installed)
                    }
                    Push {
                        id: pickCard
                        x: 111
                        y: 14
                        width: 21
                        height: 21
                        padding: 0
                        symbol: panel.installed ? "Add" : "Remove"
                        danger: !installed
                        onClicked: studio.toggle(card.modelData, panel.installed)
                    }
                }
            }
        }
    }
    Push {
        visible: installed
        enabled: !!studio.current && !studio.current.sourceId
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 18
        width: 86
        symbol: "Delete"
        text: tr2("삭제", "Delete")
        danger: true
        onClicked: confirmDelete.open()
    }
}
