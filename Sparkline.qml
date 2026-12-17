import QtQuick
import qs.Commons

// CPU load over the last couple of minutes: newest on the right, dotted grid
// behind, scaled so a quiet machine still draws a readable line.
Item {
  id: root

  property var values: []
  property int capacity: 60
  property var stops: ["#30d158"]
  property color gridColor: Qt.rgba(1, 1, 1, 0.15)
  property bool fill: false
  property real lineWidth: 1.5

  onValuesChanged: canvas.requestPaint()
  onStopsChanged: canvas.requestPaint()
  onGridColorChanged: canvas.requestPaint()
  onFillChanged: canvas.requestPaint()
  onWidthChanged: canvas.requestPaint()

  Canvas {
    id: canvas
    anchors.fill: parent
    antialiasing: true
    renderStrategy: Canvas.Cooperative
    // A paint asked for while the popup is hidden is dropped; ask again
    // once the canvas can draw.
    onAvailableChanged: if (available) requestPaint()
    onVisibleChanged: if (visible) requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      var w = width, h = height
      if (w <= 0 || h <= 0) return
      var pad = root.lineWidth

      // Dotted guides at quarters, like the macOS card.
      ctx.fillStyle = root.gridColor
      var dot = Math.max(1, Math.round(Style.spaceReal(1)))
      var step = dot * 4
      for (var g = 1; g <= 3; g++) {
        var gy = Math.round(h * g / 4)
        for (var gx = 0; gx < w; gx += step) ctx.fillRect(gx, gy, dot, dot)
      }

      var list = root.values || []
      if (list.length < 2) return
      var peak = 0
      for (var i = 0; i < list.length; i++) peak = Math.max(peak, list[i])
      var top = Math.min(100, Math.max(20, peak * 1.35))
      var span = Math.max(1, root.capacity - 1)
      var first = Math.max(0, list.length - root.capacity)
      function px(k) { return w - (list.length - 1 - k) * (w / span) }
      function py(v) { return pad + (h - pad * 2) * (1 - Math.min(1, v / top)) }

      var stroke
      var stopList = root.stops || []
      if (stopList.length > 1) {
        stroke = ctx.createLinearGradient(0, 0, w, 0)
        for (var s = 0; s < stopList.length; s++) stroke.addColorStop(s / (stopList.length - 1), stopList[s])
      } else {
        stroke = stopList.length ? stopList[0] : "white"
      }

      ctx.beginPath()
      ctx.moveTo(px(first), py(list[first]))
      for (var k = first + 1; k < list.length; k++) {
        // Midpoint smoothing: a quadratic through each sample's midpoint.
        var xm = (px(k - 1) + px(k)) / 2
        var ym = (py(list[k - 1]) + py(list[k])) / 2
        ctx.quadraticCurveTo(px(k - 1), py(list[k - 1]), xm, ym)
      }
      ctx.lineTo(px(list.length - 1), py(list[list.length - 1]))

      if (root.fill) {
        ctx.save()
        ctx.lineTo(px(list.length - 1), h)
        ctx.lineTo(px(first), h)
        ctx.closePath()
        var area = ctx.createLinearGradient(0, 0, 0, h)
        var c = Qt.color(stopList.length > 1 ? stopList[Math.floor(stopList.length / 2)] : stroke)
        area.addColorStop(0, Qt.rgba(c.r, c.g, c.b, 0.35))
        area.addColorStop(1, Qt.rgba(c.r, c.g, c.b, 0))
        ctx.fillStyle = area
        ctx.fill()
        ctx.restore()

        // Re-trace the line on top of the fill.
        ctx.beginPath()
        ctx.moveTo(px(first), py(list[first]))
        for (var j = first + 1; j < list.length; j++) {
          var xj = (px(j - 1) + px(j)) / 2
          var yj = (py(list[j - 1]) + py(list[j])) / 2
          ctx.quadraticCurveTo(px(j - 1), py(list[j - 1]), xj, yj)
        }
        ctx.lineTo(px(list.length - 1), py(list[list.length - 1]))
      }

      ctx.strokeStyle = stroke
      ctx.lineWidth = root.lineWidth
      ctx.lineJoin = "round"
      ctx.lineCap = "round"
      ctx.stroke()
    }
  }
}
