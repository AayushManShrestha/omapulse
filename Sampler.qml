import QtQuick
import Quickshell
import Quickshell.Io
import "Stats.js" as Stats

// Reads /proc and /sys on a timer. The light sample (CPU, memory, pressure,
// temperature) runs while the widget exists, since the bar shows it and the
// load graph needs its history. The heavier one (every process, network,
// disk, clock speed) runs only while `detailed` is true: the popup is open.
Item {
  id: root
  visible: false

  property int interval: 2000
  property bool detailed: false
  property string processMode: "cpu"
  readonly property int historySeconds: 120

  // CPU
  property real cpu: 0
  property real cpuApps: 0
  property real cpuSystem: 0
  property real cpuIdle: 100
  property var cores: []
  property var history: []
  property bool cpuReady: false

  // Memory
  property var memory: null
  readonly property real memPercent: memory ? memory.percent : 0
  property real psi: -1
  property string pressure: "normal"

  // System
  property real uptime: -1
  property var load: null
  property real temperature: -1
  property real frequency: -1
  property var disk: null
  property real netRx: -1
  property real netTx: -1

  // Top processes: [{ pid, name, cpu, rss, icon, helper }]
  property var processes: []
  property bool processesReady: false

  property var _lastCpu: null
  property var _lastTicks: null
  property real _lastTicksAt: 0
  property var _lastNet: null
  property real _lastNetAt: 0
  property var _names: ({})
  property var _pendingTop: []

  readonly property string fastScript: [
    "echo @@stat; grep '^cpu' /proc/stat",
    "echo @@mem; cat /proc/meminfo",
    "echo @@psi; cat /proc/pressure/memory 2>/dev/null",
    "echo @@zram; for z in /sys/block/zram*/mm_stat; do [ -r \"$z\" ] && read -r l < \"$z\" && echo \"$l\"; done",
    "echo @@up; read -r l < /proc/uptime && echo \"$l\"",
    "echo @@load; read -r l < /proc/loadavg && echo \"$l\"",
    "echo @@temp; for h in /sys/class/hwmon/hwmon*; do read -r n < \"$h/name\" 2>/dev/null || continue; case $n in coretemp|k10temp|zenpower|cpu_thermal|soc_thermal) read -r t < \"$h/temp1_input\" 2>/dev/null && echo \"$t\"; break;; esac; done",
    "true"
  ].join("\n")

  readonly property string detailScript: [
    "echo @@procs",
    "awk 'match($0, /\\(.*\\)/) { n = substr($0, RSTART + 1, RLENGTH - 2); split(substr($0, RSTART + RLENGTH + 1), f, \" \"); gsub(/\\t/, \" \", n); print $1 \"\\t\" (f[12] + f[13]) \"\\t\" f[22] \"\\t\" n }' /proc/[0-9]*/stat 2>/dev/null",
    "echo @@freq; cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq 2>/dev/null",
    "echo @@net; cat /proc/net/dev",
    "echo @@disk; df -B1 --output=size,used / 2>/dev/null | tail -n 1",
    "true"
  ].join("\n")

  // Command lines of the processes on show, fetched once per pid. The pids
  // are passed as arguments, never pasted into the script.
  readonly property string cmdlineScript: "for p in \"$@\"; do printf '%s\\t' \"$p\"; tr '\\000\\n\\t' '   ' < \"/proc/$p/cmdline\" 2>/dev/null | head -c 400; echo; done"

  function refresh() {
    if (!fastProc.running) fastProc.running = true
    if (detailed && !detailProc.running) detailProc.running = true
  }

  function parseFast(text) {
    var s = Stats.sections(text)
    var cpuNow = Stats.parseCpu(s.stat)
    if (cpuNow.all) {
      var d = Stats.cpuDelta(_lastCpu ? _lastCpu.all : null, cpuNow.all)
      if (d) {
        cpu = d.busy
        cpuApps = d.apps
        cpuSystem = d.system
        cpuIdle = d.idle
        cores = Stats.coreDeltas(_lastCpu.cores, cpuNow.cores)
        var capacity = Math.max(10, Math.ceil(historySeconds * 1000 / Math.max(500, interval)))
        var next = history.slice(Math.max(0, history.length - capacity + 1))
        next.push(d.busy)
        history = next
        cpuReady = true
      } else if (!cpuReady) {
        cores = cpuNow.cores.map(function() { return 0 })
      }
      _lastCpu = cpuNow
    }
    var mem = Stats.parseMeminfo(s.mem)
    var breakdown = Stats.memoryBreakdown(mem, Stats.parseZram(s.zram))
    if (breakdown) memory = breakdown
    psi = Stats.parsePsi(s.psi)
    pressure = Stats.pressureLevel(psi, breakdown ? breakdown.available / breakdown.total : 1)
    uptime = Stats.parseUptime(s.up)
    load = Stats.parseLoad(s.load)
    temperature = Stats.parseTemp(s.temp)
  }

  function parseDetail(text) {
    var s = Stats.sections(text)
    var now = Date.now()
    var procs = Stats.parseProcs(s.procs)
    var seconds = _lastTicksAt > 0 ? (now - _lastTicksAt) / 1000 : 0
    var hadPrevious = _lastTicks !== null && seconds > 0
    var top = Stats.rankProcesses(procs, _lastTicks, seconds, processMode, 5)
    _lastTicks = Stats.tickMap(procs)
    _lastTicksAt = now
    if (processMode === "memory" || hadPrevious) applyTop(top)

    frequency = Stats.parseFreq(s.freq)
    disk = Stats.parseDisk(s.disk)
    var net = Stats.parseNet(s.net)
    if (_lastNet && _lastNetAt > 0 && now > _lastNetAt) {
      var dt = (now - _lastNetAt) / 1000
      netRx = Math.max(0, (net.rx - _lastNet.rx) / dt)
      netTx = Math.max(0, (net.tx - _lastNet.tx) / dt)
    }
    _lastNet = net
    _lastNetAt = now
  }

  function applyTop(top) {
    var missing = []
    var rows = []
    for (var i = 0; i < top.length; i++) {
      var row = top[i]
      var key = row.pid + ":" + row.comm
      var known = _names[key]
      if (!known || known.pending) missing.push(String(row.pid))
      if (!known) known = { name: row.comm, icon: "", helper: false, pending: true }
      rows.push({ pid: row.pid, name: known.name, icon: known.icon, helper: known.helper, cpu: row.cpu, rss: row.rss, comm: row.comm })
    }
    processes = rows
    processesReady = true
    if (missing.length > 0 && !cmdlineProc.running) {
      _pendingTop = rows
      cmdlineProc.command = ["sh", "-c", cmdlineScript, "sh"].concat(missing)
      cmdlineProc.running = true
    }
  }

  function lookupApp(exe) {
    if (!exe || typeof DesktopEntries === "undefined" || !DesktopEntries.heuristicLookup) return null
    try {
      var entry = DesktopEntries.heuristicLookup(exe)
      return entry ? { name: String(entry.name || ""), icon: String(entry.icon || "") } : null
    } catch (e) {
      return null
    }
  }

  function iconFor(names) {
    for (var i = 0; i < names.length; i++) {
      if (!names[i]) continue
      var path = Quickshell.iconPath(names[i], true)
      if (path) return path
    }
    return ""
  }

  function parseCmdlines(text) {
    var lines = String(text || "").split("\n")
    var byPid = {}
    for (var i = 0; i < lines.length; i++) {
      var tab = lines[i].indexOf("\t")
      if (tab <= 0) continue
      byPid[lines[i].slice(0, tab)] = lines[i].slice(tab + 1)
    }
    var names = _names
    // Desktop entries load in the background at shell start; a name looked
    // up before then is kept only until the next sample.
    var appsLoaded = typeof DesktopEntries !== "undefined" && DesktopEntries.applications.values.length > 0
    // Forget old pids now and then; the map only ever needs the few on show.
    if (Object.keys(names).length > 400) names = {}
    var rows = processes.slice()
    for (var r = 0; r < rows.length; r++) {
      var row = rows[r]
      var key = row.pid + ":" + row.comm
      if (names[key] && !names[key].pending) continue
      var cmdline = byPid[String(row.pid)] || ""
      var args = cmdline.trim().split(/\s+/)
      var exe = args.length && args[0] ? args[0].replace(/^.*\//, "") : ""
      var helper = Stats.isHelper(cmdline)
      var interpreted = /^(python[\d.]*|node|nodejs|bun|deno|bash|sh|zsh|fish|dash|perl|ruby|lua|java|gjs)$/.test(exe)
      var app = cmdline && !interpreted ? lookupApp(exe) : null
      var name = Stats.prettyName(row.comm, cmdline, app ? Stats.sanitize(app.name, 40) : "")
      var icon = cmdline ? iconFor([app ? app.icon : "", exe.toLowerCase(), row.comm.toLowerCase()]) : ""
      names[key] = { name: name, icon: icon, helper: helper || !cmdline, pending: !appsLoaded && !!cmdline }
      rows[r] = { pid: row.pid, name: name, icon: icon, helper: helper || !cmdline, cpu: row.cpu, rss: row.rss, comm: row.comm }
    }
    _names = names
    processes = rows
  }

  onDetailedChanged: {
    if (detailed) {
      _lastTicks = null
      _lastTicksAt = 0
      _lastNet = null
      processesReady = false
      if (!detailProc.running) detailProc.running = true
      warmup.restart()
    }
  }

  onProcessModeChanged: {
    processesReady = false
    if (detailed) {
      if (processMode === "memory" && !detailProc.running) detailProc.running = true
      else warmup.restart()
    }
  }

  Process {
    id: fastProc
    command: ["sh", "-c", root.fastScript]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.parseFast(text)
    }
  }

  Process {
    id: detailProc
    command: ["sh", "-c", root.detailScript]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.parseDetail(text)
    }
  }

  Process {
    id: cmdlineProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.parseCmdlines(text)
    }
  }

  Timer {
    interval: Math.max(500, root.interval)
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  // A second reading soon after opening, so CPU per process shows within a
  // moment instead of a whole interval.
  Timer {
    id: warmup
    interval: 600
    onTriggered: if (root.detailed && !detailProc.running) detailProc.running = true
  }
}
