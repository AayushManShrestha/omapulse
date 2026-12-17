import QtQuick
import qs.Commons

// A percentage ring with the value in the middle, as on the macOS card. The
// arc is drawn in short pieces so a multi-stop gradient runs clockwise along
// it from the top.
Item {
  id: root

  property real value: 0
  property var stops: ["#30d158"]
  property color trackColor: Qt.rgba(1, 1, 1, 0.1)
  property real thickness: Style.space(6)
  property string valueText: ""
  property string caption: ""
  property color textColor: "white"
  property color captionColor: "gray"
  property string fontFamily: Style.font.family
  property int valueSize: 18
  property int captionSize: 8

  property real shown: Math.max(0, Math.min(100, value))
  Behavior on shown { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
  onShownChanged: canvas.requestPaint()
  onStopsChanged: canvas.requestPaint()
  onTrackColorChanged: canvas.requestPaint()

  function mix(a, b, t) {
    return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
  }

  function colorAt(t) {
    var list = root.stops || []
    if (list.length === 0) return "white"
    if (list.length === 1) return Qt.color(list[0])
    var x = Math.max(0, Math.min(1, t)) * (list.length - 1)
    var i = Math.min(list.length - 2, Math.floor(x))
    return mix(Qt.color(list[i]), Qt.color(list[i + 1]), x - i)
  }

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
      var r = Math.min(w, h) / 2 - root.thickness / 2
      var cx = w / 2, cy = h / 2
      ctx.lineWidth = root.thickness

      ctx.strokeStyle = root.trackColor
      ctx.beginPath()
      ctx.arc(cx, cy, r, 0, Math.PI * 2)
      ctx.stroke()

      var fraction = root.shown / 100
      if (fraction <= 0.002) return
      var start = -Math.PI / 2
      var sweep = Math.PI * 2 * fraction
      var single = (root.stops || []).length <= 1
      var pieces = single ? 1 : Math.max(2, Math.ceil(fraction * 72))

      ctx.lineCap = single ? "round" : "butt"
      for (var i = 0; i < pieces; i++) {
        var a0 = start + sweep * i / pieces
        var a1 = start + sweep * (i + 1) / pieces + (i < pieces - 1 ? 0.012 : 0)
        // The gradient spans the filled arc, so even a low value shows it all.
        ctx.strokeStyle = root.colorAt((i + 0.5) / pieces)
        ctx.beginPath()
        ctx.arc(cx, cy, r, a0, a1)
        ctx.stroke()
      }

      if (!single) {
        // Round caps in the colors at either end.
        var caps = [[start, root.colorAt(0)], [start + sweep, root.colorAt(1)]]
        for (var c = 0; c < 2; c++) {
          ctx.fillStyle = caps[c][1]
          ctx.beginPath()
          ctx.arc(cx + r * Math.cos(caps[c][0]), cy + r * Math.sin(caps[c][0]), root.thickness / 2, 0, Math.PI * 2)
          ctx.fill()
        }
      }
    }
  }

  Column {
    anchors.centerIn: parent
    spacing: -Style.space(1)

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      textFormat: Text.PlainText
      text: root.valueText
      color: root.textColor
      font.family: root.fontFamily
      font.pixelSize: root.valueSize
      font.weight: Font.Bold
    }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      textFormat: Text.PlainText
      text: root.caption
      color: root.captionColor
      font.family: root.fontFamily
      font.pixelSize: root.captionSize
      font.weight: Font.DemiBold
      font.letterSpacing: 0.8
      visible: text !== ""
    }
  }
}
