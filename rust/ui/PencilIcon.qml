// Original PencilVisuals paths, MIT, Codex Mascot contributors.
import QtQuick
import QtQuick.Shapes

Item {
    id: icon
    property string kind
    property color ink: studio.colors.ink
    width: 20
    height: 20
    // Keep the two strokes pixel-aligned even on the software renderer.
    readonly property bool sign: kind === "Add" || kind === "Remove"
    Rectangle {
        visible: icon.sign
        anchors.centerIn: parent
        width: 14
        height: 2
        radius: 1
        color: icon.ink
    }
    Rectangle {
        visible: icon.kind === "Add"
        anchors.centerIn: parent
        width: 2
        height: 14
        radius: 1
        color: icon.ink
    }
    Shape {
        visible: !icon.sign
        preferredRendererType: Shape.CurveRenderer
        width: 32
        height: 32
        scale: icon.width / 32
        transformOrigin: Item.TopLeft
        ShapePath {
            strokeColor: icon.ink
            strokeWidth: 1.55
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: ({
                        "Volume": "M4,12 L10,12 17,6 17,26 10,20 4,20 Z M21,11 C25,13 25,19 21,21 M25,7 C32,12 32,20 25,25",
                        "Speed": "M4,26 A12,14 0 0 1 28,26 M16,5 L16,9 M7,12 L10,14 M25,12 L22,14 M16,23 L24,13 M18,24 A2,2 0 1 1 14,24 A2,2 0 1 1 18,24",
                        "Play": "M29,16 A13,13 0 1 1 3,16 A13,13 0 1 1 29,16 M12,9 L23,16 12,23 Z M14,12 L19,16 14,20 M16,14 L16,18",
                        "Stop": "M29,16 A13,13 0 1 1 3,16 A13,13 0 1 1 29,16 M11,11 L21,11 21,21 11,21 Z M12,14 L20,12 M12,17 L20,15 M12,20 L20,18",
                        "Settings": "M12,3 L20,3 20,7 24,9 28,8 31,15 27,17 26,21 28,24 22,29 19,26 14,26 11,29 5,24 7,20 5,16 2,15 5,8 9,9 12,7 Z M22,16 A6,6 0 1 1 10,16 A6,6 0 1 1 22,16",
                        "Duration": "M29,16 A13,13 0 1 1 3,16 A13,13 0 1 1 29,16 M16,7 L16,16 23,21",
                        "Position": "M16,3 L16,29 M3,16 L29,16 M11,8 L16,3 21,8 M11,24 L16,29 21,24 M8,11 L3,16 8,21 M24,11 L29,16 24,21",
                        "Loop": "M5,14 C5,4 20,1 27,10 M21,5 L27,10 21,12 M27,18 C27,28 12,31 5,22 M11,20 L5,22 11,27",
                        "MonitorAll": "M4,5 L28,5 28,27 4,27 Z M8,16 L14,22 24,10",
                        "ExcludeAll": "M4,5 L28,5 28,27 4,27 Z M9,16 L23,16",
                        "Delete": "M8,10 L9,28 24,28 25,10 M5,9 L28,9 M12,8 L12,4 21,4 21,8 M14,14 L14,24 M20,14 L20,24",
                        "Reset": "M7,8 C15,-1 30,7 28,20 C27,32 8,33 4,21 M7,3 L7,10 14,10",
                        "Edit": "M5,23 L4,28 9,27 26,10 22,6 Z M19,9 L23,13 M4,28 L28,28",
                        "Apply": "M4,16 L12,24 28,7",
                        "Back": "M27,16 L5,16 M13,8 L5,16 13,24",
                        "Folder": "M3,9 L3,26 29,26 29,10 17,10 14,6 3,6 Z",
                        "ChevronDown": "M8,12 L16,20 24,12",
                        "Minimize": "M6,23 L26,23",
                        "Maximize": "M6,6 L26,6 26,26 6,26 Z",
                        "Restore": "M11,10 L11,5 27,5 27,21 23,21 M5,11 L21,11 21,27 5,27 Z",
                        "Close": "M7,7 L25,25 M25,7 L7,25"
                    })[icon.kind] || ""
            }
        }
    }
}
