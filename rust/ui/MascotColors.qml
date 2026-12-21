// Original PencilPalette colors, MIT, Codex Mascot contributors.
import QtQuick

QtObject {
    required property bool dark
    readonly property color paper: dark ? "#1C1C1C" : "#F4F0E5"
    readonly property color grain: dark ? "#18D5D5D5" : "#12706448"
    readonly property color ink: dark ? "#EEEEEE" : "#373A35"
    readonly property color muted: dark ? "#B8B8B8" : "#696A60"
    readonly property color line: dark ? "#898989" : "#88887A"
    readonly property color emphasis: dark ? "#FFFFFF" : "#252A22"
    readonly property color surface: dark ? "#292929" : "#FCFAF4"
    readonly property color inset: dark ? "#202020" : "#F0EEE5"
    readonly property color valueFill: dark ? "#484848" : "#D8D5CC"
    readonly property color accent: dark ? "#8DA596" : "#587461"
    readonly property color accentButton: dark ? "#3C5947" : "#587461"
    readonly property color selected: dark ? "#3B3B3B" : "#E7ECDF"
    readonly property color danger: dark ? "#F1A29A" : "#97605A"
    readonly property color button: dark ? "#3B5042" : "#626A58"
    readonly property color buttonInk: dark ? "#F1F1F1" : "#FFFEF8"
    readonly property color orangeLine: dark ? "#D49964" : "#B76A31"
    readonly property color badge: dark ? "#DC292929" : "#BFFFFFFF"
}
