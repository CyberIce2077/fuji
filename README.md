<p align="center">
  <img src="docs/icon.png" width="128" alt="Fuji app icon: Mount Fuji as a red keycap in front of the sun">
</p>

<h1 align="center">Fuji</h1>

<p align="center">
  <b>Lighting and key remaps for the Dark Project 87 Fuji, on a Mac.</b><br>
  9 built-in effects · 4 painted styles · a color for every key · key remaps · lights off when the Mac sleeps
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-ff9a1f?logo=apple">
  <img alt="Swift, no dependencies" src="https://img.shields.io/badge/Swift-no%20dependencies-black?logo=swift">
  <img alt="Keyboard: Dark Project 87 Fuji" src="https://img.shields.io/badge/keyboard-Dark%20Project%2087-d70000">
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-5be08a">
</p>

<p align="center">
  <img src="docs/screenshot.png" width="760" alt="Fuji's Lighting page: the keyboard with a gradient from orange to violet, and under it the color picker, the effects and styles, and brightness and direction">
</p>

## Why Fuji

Dark Project's own configurator is a web page that needs a browser with WebHID, such as Chrome. Fuji is a native Mac app that talks to the keyboard directly.

- **What you change is on the keyboard at once.** There's no Save button. While you drag a slider the keyboard follows about twice a second, and always ends on what you chose.
- **It stays there.** Settings live in the keyboard's own memory, so they work on any computer and nothing has to keep running.
- **You see the keyboard you have.** The picture shows every key in its color, in its real place, for ISO and ANSI.
- **It gets its settings back.** The keyboard sometimes falls back to its factory rainbow after losing power. Fuji keeps a copy on the Mac and can put it back when you log in, unlock or dock.
- **Small.** One app of under 1 MB, plain Swift, no dependencies, no account, no network.

## Lighting

**Effects** are played by the keyboard itself, in one color or as a rainbow:

| Effect | Direction |
|---|---|
| Wave | right, up, left, down |
| Winnower, Spiral Wave | clockwise, counter-clockwise |
| Solid, Breathing, Reactive, Color Cycle, Plum Flower, Shoot | |

**Styles** are painted, one color per key:

| Style | What it does |
|---|---|
| Gradient | from one color to another, in any of four directions |
| Duo | the letters in one color, the rest in another |
| Spectrum | a still rainbow, in any of four directions |
| Custom | your own: click a key or drag a box over several, then pick a color. Shift adds to what's picked |

Colors come from 12 swatches, a picker or a hex code. Brightness works for everything, speed for whatever moves.

The picture shows the colors, not the motion: the keyboard doesn't report where a moving effect is, so a moving picture could never keep in step with it.

## Keys

Click a key and choose what it acts as, for example Caps Lock as Control. Changed keys show in orange with what they were in small above it. Reset one, or all. Fn can be lit but not changed.

## Lights off with the Mac

The keyboard has no sleep timer, and a dock usually keeps it powered while the Mac sleeps, so it stays lit all night. **Off with the Mac** (off by default) starts a small helper at login:

| Mac | Keyboard |
|---|---|
| Screen locks, display sleeps, Mac sleeps | lights off |
| Unlock, or wake without a password | your settings again |
| Keyboard plugged in, for example by docking | your settings again |
| Shut down or log out | lights off |
| Next login | your settings again |

The helper is Fuji itself without a window (`--agent`), run by `~/Library/LaunchAgents/io.github.cyberice2077.fuji.agent.plist`. Turn the switch off to remove it. Lighting changed with the keyboard's own Fn keys lasts until one of these happens; change it in Fuji to keep it.

## Install

Needs macOS 14 or later on Apple silicon, and Xcode's command line tools (`xcode-select --install`):

```sh
git clone https://github.com/CyberIce2077/fuji.git
cd fuji
make install   # builds Fuji.app, copies it to /Applications and opens it
```

## Supported keyboards

| USB ID | Model |
|---|---|
| `1a2c:1513` | Dark Project 87 Fuji, ISO (tested) |
| `1a2c:1514` | Dark Project 87 Fuji, ANSI (same protocol, untested) |

Also sold as Dark Project One KD87A Fuji. Check yours with `system_profiler SPUSBDataType`: it shows up as `USB Keyboard` by `JUCHEN`. Other Dark Project boards (KD87A with a Nuvoton chip, KD3B, Fuji ALU) use other controllers and won't be found.

## If it stops answering

If Fuji says **FAILED**, unplug the keyboard and plug it back in. Its settings channel hangs when it gets changes too quickly, though typing keeps working. Fuji spaces them out to prevent this, so please open an issue if it happens.

## How it works

The protocol comes from [Dark Project's own web configurator](https://software.darkproject.eu/). Every message is a 520-byte HID feature report (report ID 0) on the vendor interface (usage page `0xFF00`, usage `0x02`):

```
[address: 4][length: 2, little-endian][command: 1][index: 1][payload: 512]
```

Commands of `0x80` and above are reads; the reply echoes the header with the data at byte 8.

| Command | Meaning | Payload |
|---|---|---|
| `0x04` | select effect | `[effect]`, 0–8, or 10 for a color per key |
| `0x05` | effect settings (index = effect) | `[brightness, 0xFF, speed \| direction \| 0x80 rainbow, r, g, b]` |
| `0x07` | key colors, after selecting effect 10 | 108 × `[r, g, b, 0x70]` |
| `0x09` | key map | 109 × `[HID usage, 0x20]`; `[0, 0]` = stock |
| `0x81` | firmware version | ASCII |
| `0x84` / `0x85` / `0x87` / `0x89` | read effect / effect settings / key colors / key map | as above |

Learned the hard way, on firmware V0047:

- **Leave it half a second of rest after a change.** A second one about 60 ms later hung the settings channel until the keyboard was replugged. 20 in a row with the rest in between were fine.
- **Write the key map again after every lighting change.** Selecting Spiral Wave kills T and Y until the key map is written, even if `0x89` says it's fine. The firmware seems to damage its working copy.
- **Don't believe what it says it shows.** `0x84` only ever answers 0, 1 or 2, and `0x87` can answer with the factory colors while the keys show others. So Fuji goes by its own copy.

| File | |
|---|---|
| [`Keyboard.swift`](Sources/Keyboard.swift) | the protocol |
| [`Look.swift`](Sources/Look.swift) | effects, styles and where the keys are |
| [`main.swift`](Sources/main.swift) | what the keyboard should show, and sending it |
| [`Agent.swift`](Sources/Agent.swift) | the helper |
| [`Window.swift`](Sources/Window.swift), [`KeyboardView.swift`](Sources/KeyboardView.swift), [`UI.swift`](Sources/UI.swift) | the window, the picture, the pieces |

The look is described in [`docs/DESIGN.md`](docs/DESIGN.md). `make check` runs the self-test, `make icon` redraws the app icon.

## Update

In the folder you cloned:

```sh
git pull
make install
```

## Uninstall

Turn off **Off with the Mac** first, then:

```sh
rm -rf /Applications/Fuji.app
defaults delete io.github.cyberice2077.fuji   # optional: the Mac's copy of your settings
```

## Next

- Macros and SnapTap: the keyboard has both, Fuji doesn't yet

## License

[MIT](LICENSE). Not affiliated with Dark Project.
