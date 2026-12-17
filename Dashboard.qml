import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Stats.js" as Stats

// The popup's content: header, CPU, memory, system, top processes, footer.
// Kept apart from the bar widget so it can be rendered and checked on its own.
Item {
  id: root

  required property Item sampler
  required property QtObject look
  required property QtObject strings
  property string title: ""
  property string iconFont: Style.font.family
  property string styleChoice: "auto"
  property bool alertsEnabled: true
  property bool showSystem: true
  property bool copied: false

  signal styleRequested(string choice)
  signal alertsRequested(bool enabled)
  signal monitorRequested()
  signal copyRequested()
  signal killRequested(int pid)
  signal processModeRequested(string mode)

  readonly property real pad: Style.space(12)
  readonly property real gap: Style.space(10)
  readonly property bool vice: look.vice
  property bool menuOpen: false
  property int armedPid: -1

  implicitWidth: Style.space(356)
  implicitHeight: column.implicitHeight + pad * 2

  // The Vice look has its own wording for some strings ("vice.<key>").
  function t(key) { return vice ? strings.t("vice." + key, strings.t(key)) : strings.t(key) }
  function pct(v) { return Commons.I18n.formatNumber(Math.round(v)) + "%" }
  function bytes(b) {
    var p = Stats.bytesParts(b)
    return Commons.I18n.formatNumber(p.value, p.decimals) + " " + p.unit
  }
  function rate(b) {
    var p = Stats.bytesParts(b)
    return Commons.I18n.formatNumber(p.value, p.unit === "B" || p.unit === "KB" ? 0 : 1) + " " + p.unit + "/s"
  }
  function uptimeText(seconds) {
    if (seconds < 0) return ""
    var u = Stats.uptimeParts(seconds)
    if (u.aUnit === "d") return strings.t("uptime.dh").arg(Commons.I18n.formatNumber(u.a)).arg(Commons.I18n.formatNumber(u.b))
    if (u.aUnit === "h") return strings.t("uptime.hm").arg(Commons.I18n.formatNumber(u.a)).arg(Commons.I18n.formatNumber(u.b))
    return strings.t("uptime.m").arg(Commons.I18n.formatNumber(u.a))
  }
  function procValue(row) {
    if (sampler.processMode === "memory") return bytes(row.rss)
    var v = Math.max(0, row.cpu)
    return Commons.I18n.formatNumber(v, v < 10 ? 1 : 0) + "%"
  }
  function tempColor(c) { return c >= 90 ? look.hot : c >= 75 ? look.warn : look.text }

  onVisibleChanged: if (!visible) { menuOpen = false; armedPid = -1 }

  // --- Small building blocks -------------------------------------------

  component Label: Text {
    textFormat: Text.PlainText
    color: root.look.text
    font.family: root.look.fontFamily
    font.pixelSize: root.look.fs(12)
    elide: Text.ElideRight
  }

  component SectionLabel: Label {
    color: root.look.sectionLabel
    font.pixelSize: root.look.fs(10)
    font.weight: Font.DemiBold
    font.letterSpacing: 1
  }

  component Swatch: Rectangle {
    width: Style.space(8)
    height: width
    radius: Style.space(2)
  }

  component LegendRow: Item {
    id: legend
    property color dot: "white"
    property string label: ""
    property string value: ""
    property bool strongValue: false
    width: parent ? parent.width : 0
    implicitHeight: legendLabel.implicitHeight

    Swatch {
      id: legendDot
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      color: legend.dot
    }
    Label {
      id: legendLabel
      anchors.left: legendDot.right
      anchors.leftMargin: Style.space(8)
      anchors.right: legendValue.left
      anchors.rightMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      text: legend.label
      color: root.look.textSecondary
    }
    Label {
      id: legendValue
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: legend.value
      font.weight: legend.strongValue ? Font.DemiBold : Font.Normal
      font.features: { "tnum": 1 }
    }
  }

  component Glyph: Text {
    textFormat: Text.PlainText
    font.family: root.iconFont
    font.pixelSize: root.look.fs(13)
    color: root.look.textSecondary
  }

  component MenuRow: Rectangle {
    id: menuRow
    property string label: ""
    property bool checked: false
    property bool checkable: true
    property string glyph: ""
    signal activated()
    width: parent ? parent.width : 0
    height: Style.space(26)
    radius: root.look.glass ? Style.space(8) : Style.space(5)
    color: rowMouse.containsMouse ? root.look.menuHighlight : "transparent"

    Glyph {
      id: menuCheck
      anchors.left: parent.left
      anchors.leftMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(16)
      text: menuRow.checkable ? (menuRow.checked ? "\u{F012C}" : "") : menuRow.glyph
      color: root.look.text
      font.pixelSize: root.look.fs(12)
    }
    Label {
      anchors.left: menuCheck.right
      anchors.leftMargin: Style.space(4)
      anchors.right: parent.right
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      text: menuRow.label
      font.pixelSize: root.look.fs(12)
    }
    MouseArea {
      id: rowMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: menuRow.activated()
    }
  }

  // --- Layout ----------------------------------------------------------

  // Clicking anywhere outside the menu closes it.
  MouseArea {
    anchors.fill: parent
    enabled: root.menuOpen
    z: 5
    onClicked: root.menuOpen = false
  }

  Column {
    id: column
    x: root.pad
    y: root.pad
    width: root.width - root.pad * 2
    spacing: root.gap

    // Header
    Item {
      width: parent.width
      height: Math.max(titleText.implicitHeight, badge.height)

      Rectangle {
        id: badge
        visible: root.vice
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        height: root.vice ? Style.space(18) : 0
        width: root.vice ? badgeText.implicitWidth + Style.space(10) : 0
        radius: Style.space(4)
        gradient: Gradient {
          GradientStop { position: 0.0; color: root.look.sunsetTop }
          GradientStop { position: 0.55; color: root.look.sunsetMid }
          GradientStop { position: 1.0; color: root.look.sunsetLow }
        }
        Text {
          id: badgeText
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "VI"
          color: root.look.viceNight
          font.family: root.look.fontFamily
          font.weight: Font.Black
          font.pixelSize: root.look.fs(13)
        }
      }

      Label {
        id: titleText
        anchors.left: badge.right
        anchors.leftMargin: root.vice ? Style.space(8) : 0
        anchors.right: uptimeLabel.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        text: root.title
        font.pixelSize: root.look.fs(13)
        font.weight: Font.Bold
      }

      Label {
        id: uptimeLabel
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.sampler.uptime >= 0 ? root.t("header.uptime").arg(root.uptimeText(root.sampler.uptime)) : ""
        color: root.look.textTertiary
        font.pixelSize: root.look.fs(11)
      }
    }

    // CPU
    Card {
      look: root.look
      width: parent.width

      Column {
        width: parent.width
        spacing: Style.space(12)

        Row {
          width: parent.width
          spacing: Style.space(16)

          Ring {
            id: cpuRing
            width: Style.space(70)
            height: width
            value: root.sampler.cpu
            stops: root.look.cpuRingStops(root.sampler.cpu)
            trackColor: root.look.track
            thickness: Style.space(6)
            valueText: root.pct(root.sampler.cpu)
            caption: root.strings.t("cpu.caption")
            textColor: root.look.text
            captionColor: root.look.textTertiary
            fontFamily: root.look.fontFamily
            valueSize: root.look.fs(18)
            captionSize: root.look.fs(8)
          }

          Column {
            width: parent.width - cpuRing.width - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(5)

            Item {
              width: parent.width
              height: moodText.implicitHeight + Style.space(2)

              Label {
                id: moodText
                anchors.left: parent.left
                anchors.right: stars.left
                text: root.t("mood." + Stats.cpuMood(root.sampler.cpu))
                font.pixelSize: root.look.fs(13)
                font.weight: Font.Bold
              }

              Row {
                id: stars
                visible: root.vice
                anchors.right: parent.right
                anchors.verticalCenter: moodText.verticalCenter
                spacing: Style.space(1)
                readonly property int level: Stats.wantedLevel(root.sampler.cpu)

                Repeater {
                  model: 5
                  Text {
                    required property int index
                    readonly property bool lit: index < stars.level
                    textFormat: Text.PlainText
                    text: "★"
                    font.pixelSize: root.look.fs(11)
                    color: lit ? (stars.level >= 4 ? (sirenTimer.phase ? root.look.sirenRed : root.look.sirenBlue) : root.look.sunsetLow) : root.look.text
                    opacity: lit ? 1 : 0.2
                  }
                }

                Timer {
                  id: sirenTimer
                  property bool phase: false
                  interval: 500
                  repeat: true
                  running: root.visible && root.vice && stars.level >= 4 && Style.duration(500) > 0
                  onTriggered: phase = !phase
                }
              }
            }

            LegendRow { dot: root.look.cpuApps; label: root.strings.t("legend.apps"); value: root.pct(root.sampler.cpuApps) }
            LegendRow { dot: root.look.cpuSystem; label: root.strings.t("legend.system"); value: root.pct(root.sampler.cpuSystem) }
            LegendRow { dot: root.look.cpuIdle; label: root.strings.t("legend.idle"); value: root.pct(root.sampler.cpuIdle) }
          }
        }

        Column {
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            height: loadLabel.implicitHeight
            SectionLabel { id: loadLabel; text: root.t("load.title") }
            Label {
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: root.strings.t("load.window")
              color: root.look.textTertiary
              font.pixelSize: root.look.fs(10)
            }
          }

          Sparkline {
            width: parent.width
            height: Style.space(42)
            values: root.sampler.history
            capacity: Math.max(10, Math.ceil(root.sampler.historySeconds * 1000 / Math.max(500, root.sampler.interval)))
            stops: root.look.graphStops
            gridColor: root.look.grid
            fill: root.look.graphFill
            lineWidth: Style.spaceReal(1.6)
          }
        }

        Column {
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            height: coresLabel.implicitHeight
            SectionLabel { id: coresLabel; text: root.t("cores.title") }
            Label {
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: Commons.I18n.formatNumber(root.sampler.cores.length)
              color: root.look.textTertiary
              font.pixelSize: root.look.fs(10)
            }
          }

          Grid {
            id: coreGrid
            width: parent.width
            readonly property int count: Math.max(1, root.sampler.cores.length)
            columns: Math.min(count, 16)
            spacing: Style.space(3)
            readonly property real cellWidth: (width - spacing * (columns - 1)) / columns

            Repeater {
              model: root.sampler.cores.length

              Rectangle {
                required property int index
                readonly property real load: root.sampler.cores[index] || 0
                width: coreGrid.cellWidth
                height: Style.space(22)
                radius: Style.space(4)
                color: root.look.well

                Rectangle {
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.bottom: parent.bottom
                  anchors.margins: Style.space(2)
                  height: Math.max(Style.space(3), (parent.height - Style.space(4)) * parent.load / 100)
                  radius: Style.space(2)
                  color: root.look.coreColor(parent.load)
                  Behavior on height { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }
                }
              }
            }
          }
        }
      }
    }

    // Memory
    Card {
      look: root.look
      width: parent.width
      readonly property var mem: root.sampler.memory

      Column {
        width: parent.width
        spacing: Style.space(12)

        Row {
          width: parent.width
          spacing: Style.space(16)

          Ring {
            id: memRing
            width: Style.space(70)
            height: width
            value: root.sampler.memPercent
            stops: root.look.memRingStops(root.sampler.memPercent, root.sampler.pressure)
            trackColor: root.look.track
            thickness: Style.space(6)
            valueText: root.pct(root.sampler.memPercent)
            caption: root.strings.t("mem.caption")
            textColor: root.look.text
            captionColor: root.look.textTertiary
            fontFamily: root.look.fontFamily
            valueSize: root.look.fs(18)
            captionSize: root.look.fs(8)
          }

          Column {
            width: parent.width - memRing.width - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            Row {
              spacing: Style.space(5)
              Label {
                id: usedText
                text: root.sampler.memory ? root.bytes(root.sampler.memory.used) : "–"
                font.pixelSize: root.look.fs(14)
                font.weight: Font.Bold
              }
              Label {
                anchors.baseline: usedText.baseline
                text: root.sampler.memory ? root.strings.t("mem.ofTotal").arg(root.bytes(root.sampler.memory.total)) : ""
                color: root.look.textSecondary
                font.pixelSize: root.look.fs(12)
              }
            }

            Rectangle {
              readonly property color tone: root.look.pressureColor(root.sampler.pressure)
              width: pressureRow.implicitWidth + Style.space(16)
              height: pressureRow.implicitHeight + Style.space(6)
              radius: height / 2
              color: Qt.rgba(tone.r, tone.g, tone.b, 0.16)

              Row {
                id: pressureRow
                anchors.centerIn: parent
                spacing: Style.space(6)
                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(6)
                  height: width
                  radius: width / 2
                  color: parent.parent.tone
                }
                Label {
                  text: root.t("pressure." + root.sampler.pressure)
                  color: parent.parent.tone
                  font.pixelSize: root.look.fs(11)
                  font.weight: Font.DemiBold
                }
              }
            }

            Label {
              width: parent.width
              text: {
                var m = root.sampler.memory
                if (!m || m.swapTotal <= 0) return root.strings.t("swap.off")
                if (m.swapUsed < 1024 * 1024) return root.strings.t("swap.none")
                return root.strings.t("swap.used").arg(root.bytes(m.swapUsed))
              }
              color: root.look.textTertiary
              font.pixelSize: root.look.fs(11)
            }
          }
        }

        // Where the memory goes, across the whole of RAM.
        Item {
          id: memBar
          width: parent.width
          height: Style.space(10)
          readonly property var m: root.sampler.memory
          readonly property var parts: m ? [
            { v: m.apps, c: root.look.memApps },
            { v: m.system, c: root.look.memSystem },
            { v: m.compressed, c: root.look.memCompressed },
            { v: m.cached, c: root.look.memCached }
          ] : []

          Rectangle {
            anchors.fill: parent
            radius: Style.space(3)
            color: root.look.well
          }

          Row {
            anchors.fill: parent
            spacing: Style.space(2)
            Repeater {
              model: memBar.parts
              Rectangle {
                required property var modelData
                readonly property real share: memBar.m && memBar.m.total > 0 ? modelData.v / memBar.m.total : 0
                visible: share > 0.002
                width: Math.max(Style.space(2), (memBar.width - Style.space(2) * 3) * share)
                height: memBar.height
                radius: Style.space(3)
                color: modelData.c
                Behavior on width { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }
              }
            }
          }
        }

        Grid {
          width: parent.width
          columns: 2
          columnSpacing: Style.space(18)
          rowSpacing: Style.space(5)
          readonly property real cell: (width - columnSpacing) / 2
          readonly property var m: root.sampler.memory

          LegendRow { width: parent.cell; dot: root.look.memApps; label: root.strings.t("legend.apps"); value: parent.m ? root.bytes(parent.m.apps) : "–"; strongValue: true }
          LegendRow { width: parent.cell; dot: root.look.memSystem; label: root.strings.t("legend.system"); value: parent.m ? root.bytes(parent.m.system) : "–"; strongValue: true }
          LegendRow { width: parent.cell; dot: root.look.memCompressed; label: root.strings.t("legend.compressed"); value: parent.m ? root.bytes(parent.m.compressed) : "–"; strongValue: true }
          LegendRow { width: parent.cell; dot: root.look.memCached; label: root.strings.t("legend.cached"); value: parent.m ? root.bytes(parent.m.cached) : "–"; strongValue: true }
        }

        Label {
          width: parent.width
          text: root.t("mem.note")
          color: root.look.textTertiary
          font.pixelSize: root.look.fs(10.5)
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          lineHeight: 1.1
        }
      }
    }

    // System: temperature, clock, disk and network. Not on the macOS card;
    // added because a Linux laptop runs hot and fills its disk too.
    Card {
      look: root.look
      width: parent.width
      visible: root.showSystem
      padding: Style.space(10)

      Row {
        id: tiles
        width: parent.width
        readonly property real tile: (width - spacing * 3) / 4
        spacing: Style.space(6)

        Repeater {
          model: [
            { key: "temp", glyph: "\u{F050F}",
              value: root.sampler.temperature > 0 ? Commons.I18n.formatNumber(Math.round(root.sampler.temperature)) + "°C" : "–",
              sub: root.strings.t("system.tempSub"),
              tone: root.sampler.temperature > 0 ? root.tempColor(root.sampler.temperature) : root.look.text },
            { key: "clock", glyph: "\u{F029A}",
              value: root.sampler.frequency > 0 ? Commons.I18n.formatNumber(root.sampler.frequency, 1) + " GHz" : "–",
              sub: root.sampler.load ? root.strings.t("system.loadSub").arg(Commons.I18n.formatNumber(root.sampler.load[0], 2)) : "",
              tone: root.look.text },
            { key: "disk", glyph: "\u{F02CA}",
              value: root.sampler.disk ? root.pct(root.sampler.disk.percent) : "–",
              sub: root.sampler.disk ? root.strings.t("system.diskSub").arg(root.bytes(root.sampler.disk.size - root.sampler.disk.used)) : "",
              tone: root.sampler.disk && root.sampler.disk.percent >= 90 ? root.look.hot : root.look.text },
            { key: "net", glyph: "\u{F0045}",
              value: root.sampler.netRx >= 0 ? root.rate(root.sampler.netRx) : "–",
              sub: root.sampler.netTx >= 0 ? "↑ " + root.rate(root.sampler.netTx) : "",
              tone: root.look.text }
          ]

          Column {
            required property var modelData
            width: tiles.tile
            spacing: Style.space(2)

            Row {
              spacing: Style.space(3)
              Glyph {
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.glyph
                color: root.look.sectionLabel
                font.pixelSize: root.look.fs(10)
              }
              SectionLabel {
                anchors.verticalCenter: parent.verticalCenter
                text: root.strings.t("system." + modelData.key)
                font.pixelSize: root.look.fs(9)
              }
            }
            Label {
              width: parent.width
              text: modelData.value
              color: modelData.tone
              font.pixelSize: root.look.fs(13)
              font.weight: Font.Bold
              font.features: { "tnum": 1 }
            }
            Label {
              width: parent.width
              text: modelData.sub
              color: root.look.textTertiary
              font.pixelSize: root.look.fs(9.5)
            }
          }
        }
      }
    }

    // Top processes
    Card {
      look: root.look
      width: parent.width

      Column {
        width: parent.width
        spacing: Style.space(8)

        Item {
          width: parent.width
          height: segment.height

          SectionLabel {
            anchors.verticalCenter: parent.verticalCenter
            text: root.t("procs.title")
          }

          Rectangle {
            id: segment
            anchors.right: parent.right
            width: Style.space(128)
            height: Style.space(22)
            radius: root.look.capsuleControls ? height / 2 : Style.space(6)
            color: root.look.segmentBackground

            Rectangle {
              x: Style.space(2) + (root.sampler.processMode === "memory" ? (parent.width - Style.space(4)) / 2 : 0)
              y: Style.space(2)
              width: (parent.width - Style.space(4)) / 2
              height: parent.height - Style.space(4)
              radius: root.look.capsuleControls ? height / 2 : Style.space(5)
              color: root.look.segmentSelected
              Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
            }

            Row {
              anchors.fill: parent
              anchors.margins: Style.space(2)
              Repeater {
                model: ["cpu", "memory"]
                Item {
                  required property string modelData
                  width: parent.width / 2
                  height: parent.height
                  Label {
                    anchors.centerIn: parent
                    text: root.strings.t("procs." + modelData)
                    font.pixelSize: root.look.fs(11)
                    font.weight: root.sampler.processMode === modelData ? Font.DemiBold : Font.Normal
                    color: root.sampler.processMode === modelData ? root.look.text : root.look.textSecondary
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.processModeRequested(modelData)
                  }
                }
              }
            }
          }
        }

        Column {
          width: parent.width
          spacing: 0

          Label {
            visible: !root.sampler.processesReady || root.sampler.processes.length === 0
            height: visible ? Style.space(24) * 5 : 0
            width: parent.width
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            text: root.strings.t("procs.measuring")
            color: root.look.textTertiary
          }

          Repeater {
            model: root.sampler.processesReady ? root.sampler.processes : []

            Rectangle {
              id: procRow
              required property var modelData
              readonly property bool armed: root.armedPid === modelData.pid
              width: parent.width
              height: Style.space(24)
              radius: root.look.glass ? Style.space(8) : Style.space(5)
              color: armed ? Qt.rgba(root.look.hot.r, root.look.hot.g, root.look.hot.b, 0.14)
                : rowHover.hovered ? root.look.hover : "transparent"

              HoverHandler { id: rowHover }

              Item {
                id: iconBox
                anchors.left: parent.left
                anchors.leftMargin: Style.space(2)
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(16)
                height: width

                Image {
                  id: appIcon
                  anchors.fill: parent
                  source: procRow.modelData.icon || ""
                  sourceSize.width: Style.space(32)
                  sourceSize.height: Style.space(32)
                  asynchronous: true
                  smooth: true
                  visible: status === Image.Ready
                }
                Rectangle {
                  anchors.fill: parent
                  anchors.margins: Style.space(1)
                  visible: appIcon.status !== Image.Ready && !procRow.modelData.helper
                  radius: Style.space(3)
                  color: root.vice ? Qt.rgba(0.60, 0.49, 0.94, 0.35) : "#e5e5ea"
                }
                Glyph {
                  anchors.centerIn: parent
                  visible: appIcon.status !== Image.Ready && procRow.modelData.helper
                  text: "\u{F0493}"
                  font.pixelSize: root.look.fs(14)
                  color: root.vice ? root.look.sunsetTop : "#aeaeb2"
                }
              }

              Label {
                anchors.left: iconBox.right
                anchors.leftMargin: Style.space(10)
                anchors.right: procValueText.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                text: procRow.armed ? root.strings.t("procs.confirm").arg(procRow.modelData.name) : procRow.modelData.name
                color: procRow.armed ? root.look.hot : root.look.text
                font.pixelSize: root.look.fs(12)
              }

              Label {
                id: procValueText
                anchors.right: killButton.visible ? killButton.left : parent.right
                anchors.rightMargin: Style.space(4)
                anchors.verticalCenter: parent.verticalCenter
                text: root.procValue(procRow.modelData)
                color: root.look.textSecondary
                font.pixelSize: root.look.fs(12)
                font.features: { "tnum": 1 }
              }

              Rectangle {
                id: killButton
                visible: rowHover.hovered || procRow.armed
                anchors.right: parent.right
                anchors.rightMargin: Style.space(2)
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(18)
                height: width
                radius: width / 2
                color: killMouse.containsMouse || procRow.armed ? root.look.hot : "transparent"

                Glyph {
                  anchors.centerIn: parent
                  text: "\u{F0156}"
                  font.pixelSize: root.look.fs(11)
                  color: killMouse.containsMouse || procRow.armed ? "white" : root.look.textTertiary
                }
                MouseArea {
                  id: killMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (procRow.armed) {
                      root.killRequested(procRow.modelData.pid)
                      root.armedPid = -1
                    } else {
                      root.armedPid = procRow.modelData.pid
                      disarm.restart()
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    // Footer
    Item {
      width: parent.width
      height: Style.space(24)

      Row {
        id: monitorLink
        anchors.left: parent.left
        anchors.leftMargin: Style.space(4)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)
        opacity: monitorMouse.containsMouse ? 1 : 0.85

        Glyph { text: "\u{F03CC}"; anchors.verticalCenter: parent.verticalCenter; color: monitorMouse.containsMouse ? root.look.text : root.look.textTertiary }
        Label {
          anchors.verticalCenter: parent.verticalCenter
          text: root.copied ? root.strings.t("menu.copied") : root.t("footer.monitor")
          color: monitorMouse.containsMouse ? root.look.text : root.look.textSecondary
        }
      }
      MouseArea {
        id: monitorMouse
        anchors.fill: monitorLink
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.monitorRequested()
      }

      Rectangle {
        id: moreButton
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(22)
        height: width
        radius: width / 2
        color: moreMouse.containsMouse || root.menuOpen ? root.look.hover : "transparent"
        border.width: 1
        border.color: root.look.textTertiary
        Glyph {
          anchors.centerIn: parent
          text: "\u{F01D8}"
          font.pixelSize: root.look.fs(12)
          color: root.look.textSecondary
        }
        MouseArea {
          id: moreMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.menuOpen = !root.menuOpen
        }
      }
    }
  }

  Timer {
    id: disarm
    interval: 3000
    onTriggered: root.armedPid = -1
  }

  // The "⋯" menu, opening upward from its button.
  Rectangle {
    id: menu
    z: 10
    visible: opacity > 0
    opacity: root.menuOpen ? 1 : 0
    scale: root.menuOpen ? 1 : 0.97
    transformOrigin: Item.BottomRight
    Behavior on opacity { NumberAnimation { duration: Style.duration(root.menuOpen ? 160 : 110); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

    width: Style.space(210)
    height: menuColumn.implicitHeight + Style.space(10)
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.bottom: parent.bottom
    anchors.bottomMargin: root.pad + Style.space(30)
    radius: root.look.glass ? Style.space(14) : Style.space(9)
    color: root.look.menuBackground
    border.width: 1
    border.color: root.look.menuBorder

    MouseArea { anchors.fill: parent } // keep clicks inside from closing it

    Column {
      id: menuColumn
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(5)
      spacing: Style.space(1)

      Label {
        leftPadding: Style.space(8)
        topPadding: Style.space(2)
        bottomPadding: Style.space(2)
        text: root.strings.t("menu.appearance")
        color: root.look.textTertiary
        font.pixelSize: root.look.fs(10.5)
        font.weight: Font.DemiBold
      }
      MenuRow { label: root.strings.t("menu.auto"); checked: root.styleChoice === "auto"; onActivated: root.styleRequested("auto") }
      MenuRow { label: root.strings.t("menu.classic"); checked: root.styleChoice === "classic"; onActivated: root.styleRequested("classic") }
      MenuRow { label: root.strings.t("menu.glass"); checked: root.styleChoice === "glass"; onActivated: root.styleRequested("glass") }
      MenuRow { label: root.strings.t("menu.vice"); checked: root.styleChoice === "vice"; onActivated: root.styleRequested("vice") }

      Rectangle { width: parent.width; height: 1; color: root.look.menuBorder; opacity: 0.6 }

      MenuRow { label: root.strings.t("menu.alerts"); checked: root.alertsEnabled; onActivated: root.alertsRequested(!root.alertsEnabled) }
      MenuRow {
        label: root.strings.t("menu.copy"); checkable: false; glyph: "\u{F018F}"
        onActivated: { root.copyRequested(); root.menuOpen = false }
      }
      MenuRow {
        label: root.strings.t("menu.btop"); checkable: false; glyph: "\u{F018D}"
        onActivated: { root.monitorRequested(); root.menuOpen = false }
      }
    }
  }
}
