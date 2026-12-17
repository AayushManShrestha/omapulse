import QtQuick
import qs.Commons

// Colors, shapes and type for the three looks:
//   classic - a faithful copy of the macOS menu-bar monitor
//   glass   - macOS "Liquid Glass": a translucent card Hyprland blurs the
//             desktop behind, frosted panes with a bright rim, capsule controls
//   vice    - GTA VI: Vice City sunset (violet -> pink -> orange) over an
//             indigo night, neon teal for the CPU. It carries its own colors,
//             so it looks the same under any Omarchy theme.
QtObject {
  id: root

  property string style: "classic"
  readonly property bool vice: style === "vice"
  readonly property bool glass: style === "glass"

  // Value for the current look: classic, vice, glass.
  function pick(c, v, g) { return glass ? g : vice ? v : c }
  function white(a) { return Qt.rgba(1, 1, 1, a) }

  // Adwaita Sans comes with GTK, so nearly every desktop has it; the shell's
  // font stands in otherwise.
  readonly property string fontFamily: Qt.fontFamilies().indexOf("Adwaita Sans") >= 0 ? "Adwaita Sans" : Style.font.family
  function fs(px) { return Math.max(1, Math.round(px * Style.fontScale)) }

  // Sunset stops sampled from the GTA VI cover art (same as the Vice HUD).
  readonly property color sunsetTop: "#9a7cf0"
  readonly property color sunsetMid: "#ff5fa2"
  readonly property color sunsetLow: "#ffad7a"
  readonly property color neonTeal: "#5ef0d8"
  readonly property color sirenRed: "#ff4d6d"
  readonly property color sirenBlue: "#5aa9ff"
  // The night behind it, from the gta6 Vice Beach theme.
  readonly property color viceNight: "#151222"
  readonly property color viceText: "#f2e6f0"
  // The popup's border: the sunset as a Hyprland-style gradient.
  readonly property string viceBorder: "rgba(9a7cf0ee) rgba(ff5fa2ee) rgba(ffad7aee) 45deg"

  // Apple's dark-mode system colors.
  readonly property color appleGreen: "#30d158"
  readonly property color appleOrange: "#ff9f0a"
  readonly property color appleRed: "#ff453a"
  readonly property color appleBlue: "#0a84ff"
  readonly property color appleCyan: "#64d2ff"
  readonly property color appleIndigo: "#5e5ce6"
  readonly property color applePurple: "#bf5af2"
  readonly property color applePink: "#ff375f"

  // Shapes
  readonly property real popupRadius: pick(Style.cornerRadius, Style.cornerRadius, Style.space(22))
  readonly property real cardRadius: pick(Style.space(12), Style.space(12), Style.space(16))
  readonly property bool capsuleControls: glass

  // Surfaces
  readonly property color popupBackground: pick(Qt.rgba(0.118, 0.118, 0.125, 0.98), viceNight, Qt.rgba(0.09, 0.09, 0.11, 0.50))
  // A wash down from the top edge: sunset glow for Vice, light on glass.
  readonly property color popupGlow: pick("transparent", Qt.rgba(1, 0.37, 0.64, 0.10), white(0.10))
  readonly property color cardTop: pick(white(0.055), Qt.rgba(0.60, 0.49, 0.94, 0.10), white(0.11))
  readonly property color cardBottom: pick(white(0.055), Qt.rgba(1, 0.37, 0.64, 0.035), white(0.045))
  readonly property color cardBorder: pick(white(0.075), Qt.rgba(1, 0.37, 0.64, 0.22), white(0.16))
  readonly property color track: pick(white(0.10), Qt.rgba(0.60, 0.49, 0.94, 0.18), white(0.16))
  readonly property color well: pick(white(0.075), Qt.rgba(0.60, 0.49, 0.94, 0.12), white(0.10))
  readonly property color grid: pick(white(0.16), Qt.rgba(0.60, 0.49, 0.94, 0.30), white(0.22))
  readonly property color hover: pick(white(0.06), Qt.rgba(1, 0.37, 0.64, 0.10), white(0.10))
  readonly property color segmentBackground: pick(white(0.08), Qt.rgba(0.60, 0.49, 0.94, 0.14), white(0.10))
  readonly property color segmentSelected: pick(white(0.22), Qt.rgba(1, 0.37, 0.64, 0.35), white(0.30))
  readonly property color menuBackground: pick("#2b2b2e", Qt.darker(viceNight, 1.15), Qt.rgba(0.17, 0.17, 0.19, 0.94))
  readonly property color menuBorder: pick(white(0.12), Qt.rgba(1, 0.37, 0.64, 0.35), white(0.22))
  readonly property color menuHighlight: pick(Qt.rgba(0.04, 0.52, 1, 0.85), Qt.rgba(1, 0.37, 0.64, 0.30), Qt.rgba(0.04, 0.52, 1, 0.75))
  readonly property color popupBorder: pick(white(0.16), sunsetMid, white(0.30))

  // Text
  readonly property color text: pick("#f5f5f7", viceText, "#ffffff")
  readonly property color textSecondary: pick("#c7c7cc", Qt.rgba(text.r, text.g, text.b, 0.78), white(0.80))
  readonly property color textTertiary: pick("#8e8e93", "#9a8fbe", white(0.56))
  readonly property color sectionLabel: pick("#8e8e93", sunsetMid, white(0.58))

  // Series
  readonly property color cpu: pick(appleGreen, neonTeal, appleGreen)
  readonly property var cpuStops: pick([cpu], [neonTeal, sunsetTop], ["#8af0a8", appleGreen])
  readonly property color mem: pick(appleOrange, sunsetMid, appleOrange)
  readonly property var memStops: pick([mem], [sunsetTop, sunsetMid, sunsetLow], ["#ffd27a", appleOrange])
  readonly property color ok: pick(appleGreen, neonTeal, appleGreen)
  readonly property color warn: pick(appleOrange, sunsetLow, appleOrange)
  readonly property color hot: pick(appleRed, sirenRed, appleRed)

  readonly property color cpuApps: pick("#28c8dc", neonTeal, appleCyan)
  readonly property color cpuSystem: pick(appleIndigo, sunsetTop, appleIndigo)
  readonly property color cpuIdle: pick("#48484a", "#5a4d82", white(0.30))

  readonly property color memApps: pick("#5e6af0", sunsetTop, appleBlue)
  readonly property color memSystem: pick("#d43ff0", sunsetMid, applePurple)
  readonly property color memCompressed: pick(applePink, sunsetLow, applePink)
  readonly property color memCached: pick("#5a5a5e", "#6d5d9e", white(0.32))

  readonly property var graphStops: pick([cpu], [sunsetTop, sunsetMid, sunsetLow], [appleCyan, appleGreen])
  readonly property bool graphFill: vice || glass

  // Whether the rings draw a gradient rather than the status color.
  readonly property bool ringGradients: vice || glass

  function cpuColor(percent) {
    if (vice) return percent >= 85 ? hot : percent >= 60 ? warn : cpu
    return percent >= 90 ? hot : percent >= 70 ? warn : cpu
  }

  function memColor(percent, pressure) {
    if (pressure === "critical" || percent >= 95) return hot
    if (!vice && pressure === "elevated") return warn
    return mem
  }

  function pressureColor(level) {
    return level === "critical" ? hot : level === "elevated" ? warn : ok
  }

  // Ring colors: the look's gradient while things are calm, the status
  // color once they are not.
  function cpuRingStops(percent) {
    if (!ringGradients || (glass && percent >= 70)) return [cpuColor(percent)]
    return cpuStops
  }
  function memRingStops(percent, pressure) {
    if (!ringGradients || (glass && pressure !== "normal")) return [memColor(percent, pressure)]
    return memStops
  }

  // A load 0..100 as a color between the cpu color and hot, for core bars.
  function coreColor(percent) {
    if (!vice) return cpuColor(percent)
    var t = Math.max(0, Math.min(1, percent / 100))
    var a = t < 0.5 ? neonTeal : sunsetMid
    var b = t < 0.5 ? sunsetMid : sirenRed
    var k = t < 0.5 ? t * 2 : (t - 0.5) * 2
    return Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, 1)
  }
}
