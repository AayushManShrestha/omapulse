// Run: node tests/stats.test.js
const fs = require("fs")
const path = require("path")
const vm = require("vm")
const assert = require("assert")

const source = fs.readFileSync(path.join(__dirname, "..", "Stats.js"), "utf8").replace(/^\.pragma library/m, "")
const sandbox = { module: { exports: {} } }
vm.runInNewContext(source, sandbox)
const S = sandbox.module.exports

let passed = 0
function test(name, fn) {
  try { fn(); passed++ } catch (e) { console.error("FAIL " + name + "\n  " + e.message); process.exitCode = 1 }
}
const near = (a, b, eps = 0.01) => assert.ok(Math.abs(a - b) < eps, `${a} != ${b}`)

test("sections split on markers and drop blank lines", () => {
  const s = S.sections("@@a\n1\n\n2\n@@b\nx\n")
  assert.deepStrictEqual(JSON.parse(JSON.stringify(s)), { a: ["1", "2"], b: ["x"] })
})

test("cpu delta splits apps, system and idle", () => {
  const a = S.parseCpu(["cpu  100 0 50 800 50 0 0 0 0 0", "cpu0 50 0 25 400 25 0 0 0 0 0", "cpu1 50 0 25 400 25 0 0 0 0 0"])
  const b = S.parseCpu(["cpu  160 0 70 880 50 0 0 0 0 0", "cpu0 110 0 45 420 25 0 0 0 0 0", "cpu1 50 0 25 460 25 0 0 0 0 0"])
  const d = S.cpuDelta(a.all, b.all)
  near(d.apps, 37.5); near(d.system, 12.5); near(d.idle, 50); near(d.busy, 50)
  const cores = S.coreDeltas(a.cores, b.cores)
  near(cores[0], 80); near(cores[1], 0)
})

test("cpu delta with no time passing is null", () => {
  const a = S.parseCpu(["cpu 1 2 3 4"])
  assert.strictEqual(S.cpuDelta(a.all, a.all), null)
  assert.strictEqual(S.cpuDelta(null, a.all), null)
})

test("memory breakdown adds up to used", () => {
  const mem = S.parseMeminfo([
    "MemTotal:       16000000 kB", "MemFree:         1000000 kB", "MemAvailable:    4000000 kB",
    "Buffers:          100000 kB", "Cached:          4000000 kB", "SwapCached:        10000 kB",
    "SwapTotal:       8000000 kB", "SwapFree:        7000000 kB", "Shmem:            500000 kB",
    "SReclaimable:     800000 kB", "SUnreclaim:       300000 kB", "KernelStack:       40000 kB",
    "PageTables:       100000 kB", "Zswap:                  0 kB"
  ])
  const zram = S.parseZram(["4000000000 1000000000 1100000000 0 1200000000 1 0 1 1"])
  const m = S.memoryBreakdown(mem, zram)
  near(m.total, 16000000 * 1024, 1)
  near(m.used, 12000000 * 1024, 1)
  near(m.apps + m.system + m.compressed, m.used, 1)
  near(m.compressed, 1100000000, 1)
  near(m.percent, 75)
  near(m.swapUsed, 990000 * 1024, 1)
  assert.ok(m.cached > 0 && m.cached <= m.total - m.used)
})

test("memory breakdown never goes negative", () => {
  const m = S.memoryBreakdown({ MemTotal: 1000, MemAvailable: 900, MemFree: 950, SUnreclaim: 5000 }, { used: 9999 })
  assert.ok(m.apps >= 0 && m.system >= 0 && m.compressed >= 0 && m.cached >= 0)
  near(m.apps + m.system + m.compressed, m.used, 1)
})

test("pressure levels", () => {
  assert.strictEqual(S.parsePsi(["some avg10=12.50 avg60=1.00 avg300=0.00 total=1", "full avg10=0.00"]), 12.5)
  assert.strictEqual(S.parsePsi([]), -1)
  assert.strictEqual(S.pressureLevel(0.2, 0.4), "normal")
  assert.strictEqual(S.pressureLevel(12, 0.4), "elevated")
  assert.strictEqual(S.pressureLevel(55, 0.4), "critical")
  assert.strictEqual(S.pressureLevel(-1, 0.03), "critical")
})

test("process ranking by cpu skips new pids and sorts", () => {
  const procs = S.parseProcs(["10\t500\t100\tbrave", "11\t300\t900\tDiscord", "12\t50\t10\tawk", "bad line"])
  const prev = { 10: 400, 11: 290 }
  const cpu = S.rankProcesses(procs, prev, 2, "cpu", 5)
  assert.deepStrictEqual([...cpu.map(r => r.pid)], [10, 11])
  near(cpu[0].cpu, 50)
  const mem = S.rankProcesses(procs, prev, 2, "memory", 2)
  assert.deepStrictEqual([...mem.map(r => r.pid)], [11, 10])
  assert.strictEqual(mem[0].rss, 900 * 4096)
})

test("process names keep comm from becoming markup or control text", () => {
  const p = S.parseProcs(["5\t1\t1\t<img src=x>\u0007bad"])
  assert.strictEqual(p[0].comm, "<img src=x> bad")
})

test("pretty names", () => {
  assert.strictEqual(S.prettyName("brave", "/opt/brave-bin/brave --type=renderer --foo", "Brave"), "Brave (Renderer)")
  assert.strictEqual(S.prettyName("Discord", "/opt/discord/Discord --type=gpu-process", ""), "Discord (GPU)")
  assert.strictEqual(S.prettyName("python3", "/usr/bin/python3 -u /x/theme_auto.py --watch", ""), "theme_auto.py (python3)")
  assert.strictEqual(S.prettyName("WebKitWebProces", "/usr/lib/webkit2gtk-4.1/WebKitWebProcess 7 51", ""), "WebKitWebProcess")
  assert.strictEqual(S.prettyName("kworker/0:1", "", ""), "kworker/0:1")
  assert.strictEqual(S.prettyName("next-server (v1", "next-server (v16.1.1) --port 3000", ""), "next-server (v16.1.1)")
  assert.ok(S.isHelper("/opt/x --type=utility"))
  assert.ok(!S.isHelper("/opt/x"))
})

test("net, disk, temp, freq, load, uptime", () => {
  const net = S.parseNet([
    "Inter-|   Receive", " face |bytes",
    "    lo: 999 1 0 0 0 0 0 0 999 1 0 0 0 0 0 0",
    "wlp0s20f3: 1000 5 0 0 0 0 0 0 200 3 0 0 0 0 0 0",
    "docker0: 50 1 0 0 0 0 0 0 50 1 0 0 0 0 0 0"
  ])
  assert.deepStrictEqual({ ...net }, { rx: 1000, tx: 200 })
  near(S.parseDisk(["  1000 250"]).percent, 25)
  assert.strictEqual(S.parseDisk([]), null)
  assert.strictEqual(S.parseTemp(["59000"]), 59)
  assert.strictEqual(S.parseTemp([]), -1)
  near(S.parseFreq(["2000000", "3000000"]), 2.5)
  assert.deepStrictEqual([...S.parseLoad(["0.97 1.26 1.93 1/2307 69192"])], [0.97, 1.26, 1.93])
  assert.strictEqual(S.parseUptime(["126000.5 1000"]), 126000.5)
})

test("formatting helpers", () => {
  const g = S.bytesParts(12.3 * 1024 ** 3)
  assert.strictEqual(g.unit, "GB"); near(g.value, 12.3); assert.strictEqual(g.decimals, 1)
  const m = S.bytesParts(528 * 1024 ** 2)
  assert.strictEqual(m.unit, "MB"); assert.strictEqual(m.decimals, 0)
  assert.deepStrictEqual({ ...S.uptimeParts(126000) }, { a: 1, aUnit: "d", b: 11, bUnit: "h" })
  assert.deepStrictEqual({ ...S.uptimeParts(600) }, { a: 10, aUnit: "m", b: -1, bUnit: "" })
  assert.strictEqual(S.cpuMood(10), "idle")
  assert.strictEqual(S.cpuMood(95), "maxed")
  assert.strictEqual(S.wantedLevel(3), 0)
  assert.strictEqual(S.wantedLevel(81), 5)
})

console.log(`${passed} passed`)
