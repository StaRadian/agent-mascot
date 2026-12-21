import QtQuick

Rectangle {
    id: panel
    property color stroke: studio.colors.line
    property bool lines: false
    color: studio.colors.surface
    Canvas {
        id: canvas
        anchors.fill: parent
        property color grain: studio.colors.grain
        onGrainChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: panel
            function onStrokeChanged() {
                canvas.requestPaint();
            }
        }
        onPaint: {
            const p = getContext("2d"), w = width - 1, h = height - 1;
            p.reset();
            p.translate(.5, .5);
            if (panel.lines) {
                p.strokeStyle = canvas.grain;
                for (let i = 4; i < h; i += 5) {
                    p.beginPath();
                    p.moveTo(0, i);
                    p.lineTo(w, i - 2);
                    p.stroke();
                }
            }
            p.strokeStyle = panel.stroke;
            p.beginPath();
            p.moveTo(0, 0);
            p.bezierCurveTo(w * .32, 1.5, w * .65, -1, w, 0);
            p.quadraticCurveTo(w - 1.3, h * .53, w, h);
            p.bezierCurveTo(w * .56, h + 1, w * .25, h - 1, 0, h);
            p.quadraticCurveTo(1.2, h * .4, 0, 0);
            p.stroke();
        }
    }
}
