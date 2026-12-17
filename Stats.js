.pragma library

// Pure parsing and formatting helpers for OmaPulse. Nothing here touches QML,
// so tests/stats.test.js can run every function under plain Node.

var CLK_TCK = 100
var PAGE_SIZE = 4096
var KB = 1024

// Split sampler output into named sections. Each section starts with a line
// "@@name"; everything until the next marker belongs to it.
function sections(text) {
  var out = {}
  var current = null
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    if (line.indexOf("@@") === 0) {
      current = line.slice(2).trim()
      out[current] = []
    } else if (current !== null && line.length > 0) {
      out[current].push(line)
    }
  }
  return out
}

function num(value, fallback) {
  var n = Number(value)
  return isFinite(n) ? n : (fallback === undefined ? 0 : fallback)
}

// /proc/stat cpu lines -> { all: {...}, cores: [{...}] }
function parseCpu(lines) {
  var result = { all: null, cores: [] }
  for (var i = 0; i < (lines || []).length; i++) {
    var f = String(lines[i]).trim().split(/\s+/)
    if (f.length < 5 || f[0].indexOf("cpu") !== 0) continue
    var user = num(f[1]), nice = num(f[2]), system = num(f[3]), idle = num(f[4])
    var iowait = num(f[5]), irq = num(f[6]), softirq = num(f[7]), steal = num(f[8])
    // guest and guest_nice are already counted in user and nice.
    var sample = {
      apps: user + nice,
      system: system + irq + softirq + steal,
      idle: idle + iowait
    }
    sample.total = sample.apps + sample.system + sample.idle
    if (f[0] === "cpu") result.all = sample
    else {
      var index = parseInt(f[0].slice(3), 10)
      if (isFinite(index) && index >= 0 && index < 1024) result.cores[index] = sample
    }
  }
  for (var c = 0; c < result.cores.length; c++)
    if (!result.cores[c]) result.cores[c] = { apps: 0, system: 0, idle: 0, total: 0 }
  return result
}

// Percentages between two parsed samples of one cpu line.
function cpuDelta(prev, cur) {
  if (!prev || !cur) return null
  var dt = cur.total - prev.total
  if (!(dt > 0)) return null
  var apps = clamp((cur.apps - prev.apps) / dt * 100, 0, 100)
  var system = clamp((cur.system - prev.system) / dt * 100, 0, 100)
  var idle = clamp(100 - apps - system, 0, 100)
  return { apps: apps, system: system, idle: idle, busy: clamp(apps + system, 0, 100) }
}

function coreDeltas(prevCores, curCores) {
  var out = []
  for (var i = 0; i < (curCores || []).length; i++) {
    var d = cpuDelta(prevCores ? prevCores[i] : null, curCores[i])
    out.push(d ? d.busy : 0)
  }
  return out
}

function clamp(v, lo, hi) {
  return Math.max(lo, Math.min(hi, v))
}

// /proc/meminfo -> { Key: bytes }
function parseMeminfo(lines) {
  var out = {}
  for (var i = 0; i < (lines || []).length; i++) {
    var m = String(lines[i]).match(/^([A-Za-z0-9_()]+):\s+(\d+)(?:\s+kB)?/)
    if (m) out[m[1]] = num(m[2]) * (/kB/.test(lines[i]) ? KB : 1)
  }
  return out
}

// zram mm_stat lines: field 3 (mem_used_total) is the RAM zram really holds.
function parseZram(lines) {
  var used = 0
  var original = 0
  for (var i = 0; i < (lines || []).length; i++) {
    var f = String(lines[i]).trim().split(/\s+/)
    if (f.length >= 3) {
      original += num(f[0])
      used += num(f[2])
    }
  }
  return { used: used, original: original }
}

// Where the RAM goes, laid out the way macOS's memory card reads it:
//   apps        anonymous and shared memory programs hold
//   system      kernel memory that cannot be reclaimed
//   compressed  RAM held by zram / zswap
//   cached      file cache the kernel hands back the moment it is needed
// used = apps + system + compressed = MemTotal - MemAvailable.
function memoryBreakdown(mem, zram) {
  var total = num(mem.MemTotal)
  if (!(total > 0)) return null
  var available = mem.MemAvailable !== undefined ? num(mem.MemAvailable)
    : num(mem.MemFree) + num(mem.Cached) + num(mem.Buffers)
  var used = clamp(total - available, 0, total)
  var compressed = clamp(num(zram ? zram.used : 0) + num(mem.Zswap), 0, used)
  var system = clamp(num(mem.SUnreclaim) + num(mem.KernelStack) + num(mem.PageTables) + num(mem.SecPageTables), 0, used - compressed)
  var apps = Math.max(0, used - compressed - system)
  var reclaimable = num(mem.Cached) + num(mem.Buffers) + num(mem.SReclaimable) - num(mem.Shmem)
  var cached = clamp(Math.min(reclaimable, available - num(mem.MemFree)), 0, total - used)
  var swapTotal = num(mem.SwapTotal)
  var swapUsed = clamp(swapTotal - num(mem.SwapFree) - num(mem.SwapCached), 0, swapTotal)
  // zram is usually also the swap device: what it stores counts as swapped
  // out, but the RAM it takes is already shown as compressed.
  return {
    total: total,
    used: used,
    available: available,
    apps: apps,
    system: system,
    compressed: compressed,
    cached: cached,
    free: Math.max(0, total - used - cached),
    swapTotal: swapTotal,
    swapUsed: swapUsed,
    percent: used / total * 100
  }
}

// /proc/pressure/memory "some avg10=1.23 ..." -> 1.23, or -1 when unknown.
function parsePsi(lines) {
  for (var i = 0; i < (lines || []).length; i++) {
    var m = String(lines[i]).match(/^some\s+avg10=([\d.]+)/)
    if (m) return num(m[1], -1)
  }
  return -1
}

// "normal" | "elevated" | "critical"
function pressureLevel(psi, availableFraction) {
  if (psi >= 0) {
    if (psi >= 40) return "critical"
    if (psi >= 10) return "elevated"
  }
  if (availableFraction < 0.05) return "critical"
  if (availableFraction < 0.12) return "elevated"
  return "normal"
}

// awk output: "pid\tticks\trssPages\tcomm"
function parseProcs(lines) {
  var out = []
  for (var i = 0; i < (lines || []).length; i++) {
    var f = String(lines[i]).split("\t")
    if (f.length < 4) continue
    var pid = parseInt(f[0], 10)
    if (!(pid > 0)) continue
    out.push({
      pid: pid,
      ticks: num(f[1]),
      rss: num(f[2]) * PAGE_SIZE,
      comm: sanitize(f.slice(3).join(" "), 64)
    })
  }
  return out
}

// Strip control characters and bound the length of text read from the system.
function sanitize(value, max) {
  var s = String(value || "").replace(/[\u0000-\u001f\u007f]/g, " ").trim()
  return s.length > max ? s.slice(0, max) : s
}

// Rank processes by "cpu" (percent of one core since the last sample) or
// "memory" (resident bytes). prevTicks maps pid -> ticks from the last call.
function rankProcesses(procs, prevTicks, seconds, mode, limit) {
  var rows = []
  var dt = seconds > 0 ? seconds : 1
  for (var i = 0; i < procs.length; i++) {
    var p = procs[i]
    var before = prevTicks ? prevTicks[p.pid] : undefined
    var cpu = before === undefined ? -1 : Math.max(0, (p.ticks - before) / CLK_TCK / dt * 100)
    rows.push({ pid: p.pid, comm: p.comm, rss: p.rss, cpu: cpu })
  }
  if (mode === "memory") rows.sort(function(a, b) { return b.rss - a.rss || a.pid - b.pid })
  else {
    rows = rows.filter(function(r) { return r.cpu >= 0 })
    rows.sort(function(a, b) { return b.cpu - a.cpu || b.rss - a.rss || a.pid - b.pid })
  }
  return rows.slice(0, limit || 5)
}

function tickMap(procs) {
  var map = {}
  for (var i = 0; i < procs.length; i++) map[procs[i].pid] = procs[i].ticks
  return map
}

var INTERPRETERS = /^(python[\d.]*|node|nodejs|bun|deno|bash|sh|zsh|fish|dash|perl|ruby|lua|java|gjs|electron[\d]*)$/

function titleCase(word) {
  var s = String(word || "")
  return s.length ? s.charAt(0).toUpperCase() + s.slice(1) : s
}

function basename(path) {
  var s = String(path || "")
  var i = s.lastIndexOf("/")
  return i >= 0 ? s.slice(i + 1) : s
}

// A readable name from the kernel's 15-character comm and the command line,
// in the spirit of "Discord Helper (Renderer)".
//   appName - optional desktop-entry name for the executable (may be "")
function prettyName(comm, cmdline, appName) {
  var args = String(cmdline || "").trim().split(/\s+/).filter(function(a) { return a.length > 0 })
  var exe = args.length ? basename(args[0]) : ""
  var name = comm
  // comm is cut at 15 characters; the executable name is not.
  var line = String(cmdline || "").trim()
  if (exe && (comm.length >= 15 && exe.indexOf(comm) === 0 || exe.toLowerCase() === comm.toLowerCase()))
    name = exe
  else if (comm.length >= 15 && line.indexOf(comm) === 0)
    // A process that renamed itself ("next-server (v16.1.1)"): its title
    // runs on past comm's cut, up to its first option.
    name = line.split(/\s+-/)[0]
  var kind = ""
  for (var i = 1; i < args.length; i++) {
    var m = args[i].match(/^--type=([A-Za-z-]+)/)
    if (m) {
      kind = m[1] === "gpu-process" ? "GPU" : m[1] === "crashpad-handler" ? "Crashpad"
        : titleCase(m[1].replace(/-/g, " "))
      break
    }
  }
  if (INTERPRETERS.test(name) && args.length > 1) {
    for (var j = 1; j < args.length; j++) {
      if (args[j].charAt(0) === "-") continue
      if (/^[\w.@+-]+$/.test(basename(args[j])) && basename(args[j]).length > 1)
        return sanitize(basename(args[j]) + " (" + name + ")", 48)
      break
    }
  }
  if (appName) name = appName
  return sanitize(kind ? name + " (" + kind + ")" : name, 48)
}

function isHelper(cmdline) {
  return /\s--type=/.test(" " + String(cmdline || ""))
}

// "/proc/net/dev" -> { rx, tx } summed over physical-ish interfaces.
function parseNet(lines) {
  var rx = 0, tx = 0
  for (var i = 0; i < (lines || []).length; i++) {
    var m = String(lines[i]).match(/^\s*([^:\s]+):\s*(.*)$/)
    if (!m) continue
    var iface = m[1]
    if (/^(lo|veth|docker|br-|virbr|vnet|tun|tap|tailscale|wg|zt)/.test(iface)) continue
    var f = m[2].trim().split(/\s+/)
    rx += num(f[0])
    tx += num(f[8])
  }
  return { rx: rx, tx: tx }
}

// "df -B1 --output=size,used /" last line -> { size, used }
function parseDisk(lines) {
  var line = lines && lines.length ? lines[lines.length - 1] : ""
  var f = String(line).trim().split(/\s+/)
  var size = num(f[0]), used = num(f[1])
  return size > 0 ? { size: size, used: used, percent: used / size * 100 } : null
}

function parseTemp(lines) {
  var v = lines && lines.length ? num(String(lines[0]).trim(), -1) : -1
  return v > 0 ? v / 1000 : -1
}

// kHz per core -> average GHz
function parseFreq(lines) {
  var sum = 0, n = 0
  for (var i = 0; i < (lines || []).length; i++) {
    var v = num(String(lines[i]).trim(), 0)
    if (v > 0) { sum += v; n++ }
  }
  return n ? sum / n / 1e6 : -1
}

function parseLoad(lines) {
  var f = lines && lines.length ? String(lines[0]).trim().split(/\s+/) : []
  return f.length >= 3 ? [num(f[0]), num(f[1]), num(f[2])] : null
}

function parseUptime(lines) {
  var f = lines && lines.length ? String(lines[0]).trim().split(/\s+/) : []
  return f.length ? num(f[0], -1) : -1
}

// { value: number, unit: "GB" } using macOS's decimal-looking binary units.
function bytesParts(bytes) {
  var b = Math.max(0, num(bytes))
  var units = ["B", "KB", "MB", "GB", "TB"]
  var i = 0
  while (b >= 1024 && i < units.length - 1) { b /= 1024; i++ }
  var decimals = i >= 3 ? 1 : 0
  return { value: b, unit: units[i], decimals: decimals }
}

// "1d 11h", "3h 12m", "12m"
function uptimeParts(seconds) {
  var s = Math.max(0, Math.floor(num(seconds)))
  var d = Math.floor(s / 86400)
  var h = Math.floor(s % 86400 / 3600)
  var m = Math.floor(s % 3600 / 60)
  if (d > 0) return { a: d, aUnit: "d", b: h, bUnit: "h" }
  if (h > 0) return { a: h, aUnit: "h", b: m, bUnit: "m" }
  return { a: m, aUnit: "m", b: -1, bUnit: "" }
}

// Which phrase describes the CPU: "idle" | "light" | "busy" | "maxed"
function cpuMood(busy) {
  if (busy < 20) return "idle"
  if (busy < 50) return "light"
  if (busy < 85) return "busy"
  return "maxed"
}

// GTA-style wanted level from CPU load, as in the Vice HUD widget.
function wantedLevel(busy) {
  return busy < 5 ? 0 : busy < 20 ? 1 : busy < 40 ? 2 : busy < 60 ? 3 : busy < 80 ? 4 : 5
}

// For tests under Node.
if (typeof module !== "undefined") {
  module.exports = {
    sections: sections, parseCpu: parseCpu, cpuDelta: cpuDelta, coreDeltas: coreDeltas,
    parseMeminfo: parseMeminfo, parseZram: parseZram, memoryBreakdown: memoryBreakdown,
    parsePsi: parsePsi, pressureLevel: pressureLevel, parseProcs: parseProcs,
    rankProcesses: rankProcesses, tickMap: tickMap, prettyName: prettyName, isHelper: isHelper,
    parseNet: parseNet, parseDisk: parseDisk, parseTemp: parseTemp, parseFreq: parseFreq,
    parseLoad: parseLoad, parseUptime: parseUptime, bytesParts: bytesParts,
    uptimeParts: uptimeParts, cpuMood: cpuMood, wantedLevel: wantedLevel, sanitize: sanitize
  }
}
