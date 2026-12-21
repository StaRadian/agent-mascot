.pragma library

// A saved point is a center relative to its output. Drag and numeric edits
// operate in virtual desktop coordinates, including negative origins.
function locate(screens, x, y) {
    let nearest, distance = Infinity
    x = Math.round(x)
    y = Math.round(y)
    for (const s of screens) {
        const dx = x - s.virtualX, dy = y - s.virtualY
        const left = Math.max(0, Math.min(dx, s.width))
        const top = Math.max(0, Math.min(dy, s.height))
        const d = (left - dx) ** 2 + (top - dy) ** 2
        const point = {position: "custom-center", monitorDevice: s.name,
                       customLeft: left, customTop: top}
        if (dx >= 0 && dx < s.width && dy >= 0 && dy < s.height)
            return point
        if (d < distance) {
            distance = d
            nearest = point
        }
    }
    return nearest
}

// A Wayland layer surface belongs to one output. Draw only the intersection
// on each output and keep all pieces in the same artwork coordinate system.
function pieces(screens, device, cx, cy, size) {
    const home = screens.find(s => s.name === device) || screens[0]
    const x = home.virtualX + Math.min(home.width, Math.max(0, cx)) - Math.floor(size / 2)
    const y = home.virtualY + Math.min(home.height, Math.max(0, cy)) - Math.floor(size / 2)
    const result = []
    for (const s of screens) {
        const left = Math.max(x, s.virtualX), top = Math.max(y, s.virtualY)
        const width = Math.min(x + size, s.virtualX + s.width) - left
        const height = Math.min(y + size, s.virtualY + s.height) - top
        if (width <= 0 || height <= 0)
            continue
        const part = {device:s.name, x:left-s.virtualX, y:top-s.virtualY,
                      width:width, height:height, offsetX:x-left, offsetY:y-top}
        if (s.name === home.name)
            result.unshift(part)
        else
            result.push(part)
    }
    return result
}
