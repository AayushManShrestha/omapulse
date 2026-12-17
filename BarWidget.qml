import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Stats.js" as Stats

// Vitals: a CPU / memory meter for the bar in the manner of the macOS menu
// bar monitor, with a popup card of rings, load graph, cores, memory
// breakdown, system tiles and top processes. Three looks: "classic" (the
// macOS card), "glass" (macOS Liquid Glass) and "vice" (GTA VI sunset);
// "auto" picks Vice under a gta6 / vice theme and Classic otherwise.
BarWidget {
  id: root
  moduleName: "aayush.vice-vitals"

  // Settings (shell.json), overridden by choices made in the popup's menu.
  readonly property string showSetting: String(setting("show", "both"))
  readonly property bool showCpu: showSetting !== "memory"
  readonly property bool showMem: showSetting !== "cpu"
  readonly property int intervalSetting: Math.max(1, Math.min(10, Number(setting("interval", 2)) || 2))
  readonly property int cpuAlertAt: Math.max(50, Math.min(100, Number(setting("cpuAlertAt", 90)) || 90))
  readonly property bool showSystem: setting("showSystem", true) !== false

  property var prefs: ({})
  readonly property string styleChoice: {
    var s = String(prefs.style || setting("style", "auto"))
    return s === "classic" || s === "vice" || s === "glass" ? s : "auto"
  }
  readonly property bool alertsEnabled: prefs.alerts !== undefined ? !!prefs.alerts : setting("alerts", true) !== false
  property string themeName: ""
  readonly property bool themeIsVice: /gta|vice/i.test(themeName)
  readonly property string effectiveStyle: styleChoice === "auto" ? (themeIsVice ? "vice" : "classic") : styleChoice

  property string machineName: ""
  readonly property string userName: Stats.sanitize(Quickshell.env("USER") || "", 32)
  readonly property string title: userName && machineName
    ? strings.t("header.title").arg(userName).arg(machineName) : (machineName || userName)

  property bool popupOpen: false
  function close() { popupOpen = false }

  // Vice's sunset border, built from the look's own colors rather than the
  // theme's, so it is the same under every theme.
  function viceBorderSpec() {
    var spec = Border.flat(look.sunsetMid, Math.max(1, Style.space(2)))
    spec.gradient = Border.resolvedGradient(look.viceBorder, look.sunsetMid, 1)
    return spec
  }

  // From IPC: open on the focused monitor only. One instance owns the IPC
  // target and relays to the others (see BarWidget.broadcast).
  function onFocusedScreen() {
    var win = root.QsWindow.window
    var focused = Hyprland.focusedMonitor
    return !win || !win.screen || !focused || win.screen.name === focused.name
  }
  function ipcToggle() { popupOpen = onFocusedScreen() ? !popupOpen : false }
  function ipcOpen() { popupOpen = onFocusedScreen() }
  function ipcClose() { popupOpen = false }

  IpcHandler {
    target: "aayush.vice-vitals"
    function toggle(): void { root.broadcast("ipcToggle") }
    function open(): void { root.broadcast("ipcOpen") }
    function close(): void { root.broadcast("ipcClose") }
    function style(name: string): void {
      if (["auto", "classic", "glass", "vice"].indexOf(name) >= 0) root.savePrefs({ style: name })
    }
  }

  readonly property color barText: root.bar ? root.bar.barForeground : Commons.Color.foreground
  readonly property string barFont: root.bar ? root.bar.fontFamily : Style.font.family

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  VitalsLook { id: look; style: root.effectiveStyle }

  Sampler {
    id: sampler
    interval: root.intervalSetting * 1000
    detailed: root.popupOpen
    processMode: String(root.prefs.processMode || "cpu") === "memory" ? "memory" : "cpu"
  }

  // ---------------------------------------------------------------- state

  readonly property string prefsPath: Quickshell.env("HOME") + "/.local/state/omarchy/aayush.vice-vitals.json"

  function savePrefs(change) {
    var next = {}
    for (var k in prefs) next[k] = prefs[k]
    for (var c in change) next[c] = change[c]
    prefs = next
    prefsFile.setText(JSON.stringify(next, null, 2) + "\n")
  }

  function parsePrefs(text) {
    try {
      var v = JSON.parse(String(text || "{}"))
      if (!v || typeof v !== "object" || Array.isArray(v)) v = {}
      prefs = {
        style: ["auto", "classic", "glass", "vice"].indexOf(v.style) >= 0 ? v.style : undefined,
        alerts: typeof v.alerts === "boolean" ? v.alerts : undefined,
        processMode: v.processMode === "memory" ? "memory" : "cpu"
      }
    } catch (e) {
      prefs = {}
    }
  }

  FileView {
    id: prefsFile
    path: root.prefsPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.parsePrefs(text())
    onLoadFailed: root.parsePrefs("{}")
  }

  FileView {
    id: themeFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme.name"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.themeName = Stats.sanitize(text(), 80)
  }

  // A theme switch rewrites the palette; re-read the name with it, in case
  // the file was replaced in a way the watch missed.
  Connections {
    target: Commons.Color
    function onAccentChanged() { themeFile.reload() }
  }

  Process {
    id: machineProc
    running: true
    command: ["sh", "-c", "for f in /sys/class/dmi/id/product_version /sys/class/dmi/id/product_name /etc/hostname; do l=; read -r l < \"$f\" 2>/dev/null; echo \"$l\"; done"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.machineName = root.pickMachineName(text)
    }
  }

  function friendlyModel(value) {
    var s = Stats.sanitize(value, 48)
    if (!/[A-Za-z]/.test(s)) return ""
    if (/^(none|default string|to be filled.*|system product name|system version|not applicable|not specified|o\.e\.m\.?|type1productconfigid|x\.x|n\/a)$/i.test(s)) return ""
    // Part numbers like 21E300CFHH say nothing to a person.
    if (/^[A-Z0-9-]+$/.test(s) && /\d/.test(s)) return ""
    return s
  }

  function pickMachineName(text) {
    var lines = String(text || "").split("\n")
    return friendlyModel(lines[0]) || friendlyModel(lines[1]) || Stats.sanitize(lines[2], 48)
  }

  // --------------------------------------------------------------- actions

  // Middle click: Classic -> Liquid Glass -> Vice -> Classic.
  function cycleStyle() {
    var order = ["classic", "glass", "vice"]
    savePrefs({ style: order[(order.indexOf(effectiveStyle) + 1) % order.length] })
  }

  function openMonitor() {
    popupOpen = false
    if (root.bar) root.bar.run("omarchy-launch-or-focus-tui btop")
  }

  function endProcess(pid) {
    var n = Number(pid)
    if (!(n > 1) || Math.floor(n) !== n) return
    var shown = sampler.processes.some(function(p) { return p.pid === n })
    if (!shown) return
    Util.execArgv(["kill", "-TERM", String(n)])
  }

  function fmtBytes(b) {
    var p = Stats.bytesParts(b)
    return Commons.I18n.formatNumber(p.value, p.decimals) + " " + p.unit
  }

  function summary() {
    var m = sampler.memory
    var lines = [
      title,
      strings.t("summary.cpu").arg(Math.round(sampler.cpu)).arg(Math.round(sampler.cpuApps)).arg(Math.round(sampler.cpuSystem)),
      m ? strings.t("summary.mem").arg(fmtBytes(m.used)).arg(fmtBytes(m.total)).arg(Math.round(m.percent)).arg(strings.t("pressure." + sampler.pressure)) : "",
      m && m.swapTotal > 0 ? strings.t("swap.used").arg(fmtBytes(m.swapUsed)) : "",
      sampler.temperature > 0 ? strings.t("summary.temp").arg(Math.round(sampler.temperature)) : "",
      sampler.load ? strings.t("summary.load").arg(sampler.load.join(" ")) : "",
      sampler.disk ? strings.t("summary.disk").arg(Math.round(sampler.disk.percent)).arg(fmtBytes(sampler.disk.size)) : ""
    ]
    if (sampler.processes.length) {
      lines.push(strings.t("summary.top"))
      for (var i = 0; i < sampler.processes.length; i++) {
        var p = sampler.processes[i]
        lines.push("  " + p.name + " — " + (sampler.processMode === "memory" ? fmtBytes(p.rss) : (Math.round(p.cpu * 10) / 10) + "%"))
      }
    }
    return lines.filter(function(l) { return l !== "" }).join("\n")
  }

  function copySummary() {
    Util.execArgv(["wl-copy", "--", summary()])
    dash.copied = true
    copiedReset.restart()
  }

  Timer { id: copiedReset; interval: 2000; onTriggered: dash.copied = false }

  // ---------------------------------------------------------------- alerts

  property real hotSince: 0
  property bool cpuAlerted: false
  property bool memAlerted: false

  // One bar per monitor holds this widget; only the first one speaks.
  function isPrimary() {
    if (!root.bar || typeof root.bar.moduleWidgets !== "function") return true
    var items = root.bar.moduleWidgets(root.moduleName)
    return !items || items.length === 0 || items[0] === root
  }

  function notify(headline, body) {
    Util.execArgv(["omarchy-notification-send", "--app-name", "Vitals", "-g", look.vice ? "★" : "\u{F0EE0}", "-u", "normal", headline, body])
  }

  function t(key) { return look.vice ? strings.t("vice." + key, strings.t(key)) : strings.t(key) }

  Connections {
    target: sampler
    function onCpuChanged() {
      if (!root.alertsEnabled || !sampler.cpuReady) return
      var now = Date.now()
      if (sampler.cpu >= root.cpuAlertAt) {
        if (root.hotSince === 0) root.hotSince = now
        if (!root.cpuAlerted && now - root.hotSince >= 30000 && root.isPrimary()) {
          root.cpuAlerted = true
          root.notify(root.t("alert.cpu.title"), root.t("alert.cpu.body").arg(Math.round(sampler.cpu)).arg(Math.round((now - root.hotSince) / 1000)))
        }
      } else if (sampler.cpu < root.cpuAlertAt - 15) {
        root.hotSince = 0
        root.cpuAlerted = false
      }
    }
    function onPressureChanged() {
      if (sampler.pressure === "normal") root.memAlerted = false
      if (!root.alertsEnabled || sampler.pressure !== "critical" || root.memAlerted || !root.isPrimary()) return
      root.memAlerted = true
      var m = sampler.memory
      root.notify(root.t("alert.mem.title"), m ? root.t("alert.mem.body").arg(root.fmtBytes(m.used)).arg(root.fmtBytes(m.total)) : "")
    }
  }

  // ------------------------------------------------------------ bar pill

  readonly property color cpuTone: look.cpuColor(sampler.cpu)
  readonly property color memTone: look.memColor(sampler.memPercent, sampler.pressure)
  readonly property string tooltipText: {
    var m = sampler.memory
    var lines = [strings.t("tooltip.cpu").arg(Commons.I18n.formatNumber(Math.round(sampler.cpu)))]
    if (m) lines.push(strings.t("tooltip.mem").arg(fmtBytes(m.used)).arg(fmtBytes(m.total)).arg(Commons.I18n.formatNumber(Math.round(m.percent))))
    if (sampler.temperature > 0) lines.push(strings.t("tooltip.temp").arg(Commons.I18n.formatNumber(Math.round(sampler.temperature))))
    if (sampler.load) lines.push(strings.t("tooltip.load").arg(sampler.load.map(function(v) { return Commons.I18n.formatNumber(v, 2) }).join(" · ")))
    return lines.join("\n")
  }

  visible: showCpu || showMem
  implicitWidth: vertical ? barSize : pill.width + Style.space(4)
  implicitHeight: vertical ? pill.height + Style.space(6) : barSize

  component Meter: Item {
    id: meter
    property string label: ""
    property real value: 0
    property color tone: "white"
    property var fillStops: []
    readonly property real capsuleHeight: Math.round(root.barSize * 0.56)

    implicitWidth: root.vertical ? texts.implicitWidth : capsule.width + Style.space(4) + texts.implicitWidth
    implicitHeight: root.vertical ? texts.implicitHeight : Math.max(capsule.height, texts.implicitHeight)

    // The level gauge beside the numbers.
    Rectangle {
      id: capsule
      visible: !root.vertical
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: Math.max(3, Style.space(4))
      height: meter.capsuleHeight
      radius: width / 2
      color: Qt.rgba(root.barText.r, root.barText.g, root.barText.b, 0.22)

      Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.max(parent.width, parent.height * Math.min(100, meter.value) / 100)
        radius: parent.radius
        color: meter.tone
        gradient: meter.fillStops.length > 1 ? fillGradient : null
        Behavior on height { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }

        Gradient {
          id: fillGradient
          GradientStop { position: 0; color: meter.fillStops.length > 1 ? meter.fillStops[meter.fillStops.length - 1] : meter.tone }
          GradientStop { position: 1; color: meter.fillStops.length > 1 ? meter.fillStops[0] : meter.tone }
        }
      }
    }

    Column {
      id: texts
      anchors.left: root.vertical ? undefined : capsule.right
      anchors.leftMargin: Style.space(4)
      anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
      anchors.verticalCenter: parent.verticalCenter
      spacing: -Math.round(root.barSize * 0.08)

      Text {
        anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
        textFormat: Text.PlainText
        text: meter.label
        color: Qt.rgba(root.barText.r, root.barText.g, root.barText.b, 0.62)
        font.family: look.fontFamily
        font.pixelSize: Math.max(7, Math.round(root.barSize * 0.29))
        font.weight: Font.Bold
        font.letterSpacing: 0.4
      }
      Text {
        anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
        textFormat: Text.PlainText
        text: Commons.I18n.formatNumber(Math.round(meter.value)) + "%"
        color: meter.tone
        font.family: look.fontFamily
        font.pixelSize: Math.max(9, Math.round(root.barSize * (root.vertical ? 0.38 : 0.46)))
        font.weight: Font.Bold
        font.features: { "tnum": 1 }
        style: look.vice ? Text.Raised : Text.Normal
        styleColor: Qt.rgba(0, 0, 0, 0.45)
      }
    }
  }

  Item {
    id: pill
    anchors.centerIn: parent
    width: meters.implicitWidth + (root.vertical ? Style.space(4) : Style.space(14))
    height: root.vertical ? meters.implicitHeight + Style.space(8) : root.barSize - Style.space(4)

    // On glass the meters always sit in a little glass capsule, lit along
    // its top; the other looks show a plate only on hover and while open.
    Rectangle {
      id: plate
      anchors.fill: parent
      radius: look.glass ? height / 2 : Style.space(6)
      color: Qt.rgba(root.barText.r, root.barText.g, root.barText.b,
        root.popupOpen ? (look.glass ? 0.22 : 0.16) : mouse.containsMouse ? (look.glass ? 0.16 : 0.08) : (look.glass ? 0.10 : 0))
      border.width: (look.vice && root.popupOpen) || look.glass ? 1 : 0
      border.color: look.glass ? Qt.rgba(1, 1, 1, root.popupOpen ? 0.38 : 0.24)
        : Qt.rgba(look.sunsetMid.r, look.sunsetMid.g, look.sunsetMid.b, 0.55)
      Behavior on color { ColorAnimation { duration: Style.duration(140) } }

      Rectangle {
        visible: look.glass
        anchors.top: parent.top
        anchors.topMargin: 1
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - parent.radius * 2
        height: 1
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0; color: "transparent" }
          GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.45) }
          GradientStop { position: 1; color: "transparent" }
        }
      }
    }

    Grid {
      id: meters
      anchors.centerIn: parent
      columns: root.vertical ? 1 : 2
      columnSpacing: Style.space(10)
      rowSpacing: Style.space(6)

      Meter {
        visible: root.showCpu
        label: strings.t("bar.cpu")
        value: sampler.cpu
        tone: root.cpuTone
        fillStops: look.vice && sampler.cpu < 60 ? look.cpuStops : []
      }
      Meter {
        visible: root.showMem
        label: strings.t("bar.mem")
        value: sampler.memPercent
        tone: root.memTone
        fillStops: look.vice && sampler.pressure !== "critical" ? look.memStops : []
      }
    }

    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      onClicked: function(event) {
        if (root.bar) root.bar.hideTooltip(pill)
        if (event.button === Qt.RightButton) root.openMonitor()
        else if (event.button === Qt.MiddleButton) root.cycleStyle()
        else root.popupOpen = !root.popupOpen
      }
      onEntered: if (root.bar && !root.popupOpen) root.bar.showTooltip(pill, root.tooltipText)
      onExited: if (root.bar) root.bar.hideTooltip(pill)
    }
  }

  // ---------------------------------------------------------------- popup

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    padding: 0
    borderSpec: look.vice ? root.viceBorderSpec() : Border.flat(look.popupBorder, 1)
    contentWidth: popup.fittedContentWidth(dash.implicitWidth)
    contentHeight: popup.fittedContentHeight(dash.implicitHeight)

    Rectangle {
      id: surface
      anchors.fill: parent
      radius: Math.max(0, look.popupRadius - 1)
      color: look.popupBackground

      // PopupCard paints its card in the theme's opaque popup color with the
      // theme's corners. Liquid Glass needs that card clear, so the desktop
      // Hyprland blurs behind the popup shows through, and rounder. The card
      // is this surface's grandparent (card > content holder > surface).
      Component.onCompleted: {
        var card = surface.parent ? surface.parent.parent : null
        if (!card || !("borderSpec" in card)) return
        card.color = Qt.binding(function() {
          var c = look.popupBackground
          return look.glass ? "transparent" : Qt.rgba(c.r, c.g, c.b, 1)
        })
        card.radius = Qt.binding(function() { return look.popupRadius })
      }

      // A wash down from the top: a sunset glow on Vice, light on glass.
      Rectangle {
        visible: look.vice || look.glass
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Style.space(140)
        radius: parent.radius
        gradient: Gradient {
          GradientStop { position: 0; color: look.popupGlow }
          GradientStop { position: 1; color: "transparent" }
        }
      }
    }

    Flickable {
      anchors.fill: parent
      contentWidth: width
      contentHeight: dash.implicitHeight
      clip: contentHeight > height
      interactive: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds

      Dashboard {
        id: dash
        width: parent.width
        height: implicitHeight
        visible: popup.visible
        sampler: sampler
        look: look
        strings: strings
        title: root.title
        iconFont: root.barFont
        styleChoice: root.styleChoice
        alertsEnabled: root.alertsEnabled
        showSystem: root.showSystem
        onStyleRequested: function(choice) { root.savePrefs({ style: choice }) }
        onAlertsRequested: function(enabled) { root.savePrefs({ alerts: enabled }) }
        onMonitorRequested: root.openMonitor()
        onCopyRequested: root.copySummary()
        onKillRequested: function(pid) { root.endProcess(pid) }
        onProcessModeRequested: function(mode) { root.savePrefs({ processMode: mode }) }
      }
    }
  }
}
