# Vice Vitals

A CPU and memory monitor for the [Omarchy](https://omarchy.org) bar, modelled on
the macOS menu-bar monitor. It has three looks: **Classic**, **Liquid Glass** and **Vice City**.

![The card in its three looks, side by side: Classic, Liquid Glass and Vice City](docs/looks.png)

![The bar meter in each look: CPU and memory percentages beside small level bars](docs/bar.png)

## Install

Paste this into a terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/AayushManShrestha/omarchy-vice-vitals/main/install.sh | bash
```

It installs the widget with Omarchy's own plugin manager and puts it at the start of
the bar's right side. It then offers to add one Hyprland rule so Liquid Glass is
frosted (see below). Run the same command again to update.

You need a recent Omarchy (4 or later) with the shell bar. You don't need any
particular theme: every look carries its own colors.

<details>
<summary>Install by hand instead</summary>

```bash
omarchy plugin add https://github.com/AayushManShrestha/omarchy-vice-vitals.git --enable
```

Update with `omarchy plugin update aayush.vice-vitals`.
</details>

## The looks

| Look | What it is |
|---|---|
| **Classic** | The macOS card: dark gray, Apple's system colors |
| **Liquid Glass** | macOS Liquid Glass: a see-through, frosted card with a bright rim and pill-shaped controls |
| **Vice City** | GTA VI: a sunset gradient (violet, pink, orange) over an indigo night, neon teal, a VI badge, wanted stars that flash red and blue under heavy load, and GTA wording ("Laying low", "MOST WANTED", "On the run 3h") |
| **Auto** (default) | Vice City when your Omarchy theme's name has `gta` or `vice` in it, Classic otherwise |

To switch looks, use the `⋯` menu in the card or middle-click the meter. From a
terminal:

```bash
omarchy-shell aayush.vice-vitals style glass   # auto | classic | glass | vice
```

### Frosting Liquid Glass

Liquid Glass is see-through, and Hyprland only blurs what's behind it when told to
blur the bar's popups. The installer asks before adding this to
`~/.config/hypr/looknfeel.lua`, and keeps a backup:

```lua
-- >>> vice-vitals: blur behind the bar's popups (Liquid Glass)
hl.layer_rule({
  match = { namespace = "^omarchy-bar$" },
  blur_popups = true,
  ignore_alpha = 0.3,
})
-- <<< vice-vitals
```

Other popups are solid, so they look the same with it. Without the rule, Liquid
Glass still works, but you see the desktop through it clearly instead of frosted.

## What's in the card

- **CPU**: a ring split into apps, system and idle; a load graph of the last 2 minutes; a bar for each core
- **Memory**: used of total, pressure (from Linux PSI), swap, and a breakdown into
  apps, system, compressed (zram and zswap) and cached
- **System**: CPU temperature, clock speed and load, disk use, network speed
- **Top processes**: the top 5 by CPU or memory, with app icons. Hover one and click
  ✕ twice to end it (it gets SIGTERM, and only your own processes can be ended).

## Using it

| | |
|---|---|
| Left click | open the card |
| Right click | open btop |
| Middle click | next look |
| `⋯` in the card | pick the look, turn alerts on or off, copy a summary, open btop |

Alerts: you get a notification when the CPU stays above 90% for 30 seconds, or when
memory pressure turns critical.

To open the card with a key, add this to `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + M", "Vice Vitals", "omarchy-shell aayush.vice-vitals toggle")
```

Other IPC commands are `open` and `close`.

## Settings

Change these with `omarchy bar set aayush.vice-vitals <key> <value>`:

| Key | Values | Default |
|---|---|---|
| `style` | `auto`, `classic`, `glass`, `vice` | `auto` |
| `show` | `both`, `cpu`, `memory`: which meters the bar shows | `both` |
| `interval` | seconds between readings, 1–10 | `2` |
| `alerts` | `true`, `false` | `true` |
| `cpuAlertAt` | CPU % that counts as high, 50–100 | `90` |
| `showSystem` | show the temperature, clock, disk and network row | `true` |

A look or alert choice made in the `⋯` menu is saved to
`~/.local/state/omarchy/aayush.vice-vitals.json` and wins over these settings.

## Removing it

```bash
curl -fsSL https://raw.githubusercontent.com/AayushManShrestha/omarchy-vice-vitals/main/install.sh | bash -s -- --uninstall
```

This takes the widget off the bar, deletes it, deletes its saved choices and takes
the blur rule back out. `omarchy plugin remove aayush.vice-vitals` does the first
two steps alone.

## Notes

- **Cost.** While the card is closed, the widget runs one short `sh` per interval
  to read `/proc` and `/sys`. It reads processes, disk and network only while the card is open.
- **No GPU stats.** Reading a discrete GPU wakes it up and drains the battery on laptops.
- **Memory numbers are close to macOS's, not the same.** Linux divides memory up differently.
  "Compressed" is zram and zswap, and "Cached" is file cache the kernel can hand back.
- **Temperature** comes from `coretemp` (Intel), `k10temp` or `zenpower` (AMD), or
  `cpu_thermal` (ARM). The tile shows a dash when none of them is present.

## Development

The plugin is plain QML plus one JavaScript file with all the parsing (`Stats.js`).

```bash
node tests/stats.test.js                                   # parsing tests
omarchy plugin validate ~/.config/omarchy/plugins/aayush.vice-vitals
omarchy restart shell                                      # load changed QML
```

## License

MIT
