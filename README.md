<p align="center"><img src="docs/icon.png" width="128" alt="Fuji icon"></p>

# Fuji

A tiny native macOS app for the **Dark Project 87 Fuji** keyboard (sold as Dark Project One KD87A Fuji).
The official configurator no longer works, so this replaces it.

Settings are written into the keyboard's own memory. Open Fuji, set things up, quit: every change is saved to the keyboard as you make it.
The keyboard keeps its lighting and key remaps on any computer, and nothing needs to keep running.

<p align="center"><img src="docs/screenshot.png" width="440" alt="Fuji window"></p>

## Features

- **Lighting:** Wave, Solid, Breathing, Reactive, Winnower, Color Cycle, Plum Flower, Shoot, Spiral Wave,
  with brightness, speed, direction, a single color or rainbow.
- **Key remaps:** make any key act as another (e.g. Caps Lock → Control). Remove one or reset all.
- **Lights off when the Mac sleeps, locks or shuts down** (optional, off by default). See below.
- About 300 KB, no dependencies, plain Swift + SwiftUI.

## Install

Needs macOS 14+ on Apple silicon and the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/CyberIce2077/fuji.git
cd fuji
make install   # builds build.noindex/Fuji.app, copies it to /Applications and opens it
```

`make check` runs the protocol self-test. `make clean` removes the build.

## Lights off when the Mac sleeps

The keyboard has no sleep timer of its own, and a dock usually keeps it powered while the Mac sleeps,
so it stays lit. Turning on **Lights off when the Mac sleeps, locks or shuts down** installs a small
LaunchAgent (`~/Library/LaunchAgents/io.github.cyberice2077.fuji.agent.plist`) that runs Fuji headless with `--agent`:

| Mac | Keyboard |
| --- | --- |
| Screen locks, display sleeps, Mac sleeps | lights off (brightness 0, your settings are remembered) |
| Unlock, or wake without a password | lights back, saved settings re-applied |
| Keyboard plugged in (e.g. Mac docked) | saved settings re-applied |
| Shut down or log out | lights off |
| Next login | lights back, saved settings re-applied |

The helper has no window and no Dock icon. Turn the toggle off to remove it.

Fuji also keeps a copy of your settings on the Mac. At login, unlock, wake and
when the keyboard is plugged in, the helper compares the keyboard with that copy and writes it back if they differ.
So lighting changed with the keyboard's own Fn keys lasts only until then; change it in Fuji to keep it.
It points at wherever Fuji was when you enabled it, so install to /Applications first.

## Supported keyboards

| USB ID | Model |
| --- | --- |
| `1a2c:1513` | Dark Project 87 Fuji, ISO (tested) |
| `1a2c:1514` | Dark Project 87 Fuji, ANSI (same protocol, untested) |

Check yours with `system_profiler SPUSBDataType`. It shows up as `USB Keyboard` by `JUCHEN`.
Other Dark Project boards (KD87A with a Nuvoton chip, KD3B, Fuji ALU) use different controllers and won't be found.

## How it works

The protocol comes from Dark Project's own web configurator. Every message is a 520-byte HID feature report
(report ID 0) on the vendor interface (usage page `0xFF00`, usage `0x02`):

```
[address: 4][length: 2, little-endian][command: 1][index: 1][payload: 512]
```

Commands of `0x80` and above are reads; the reply echoes the header with the data at byte 8.

| Command | Meaning | Payload |
| --- | --- | --- |
| `0x04` | select effect | `[effect]` |
| `0x05` | effect settings (index = effect) | `[brightness, 0xFF, speed \| direction \| 0x80 rainbow, r, g, b]` |
| `0x09` | key map | 109 × `[HID usage, 0x20]`; `[0, 0]` = stock |
| `0x81` | firmware version | ASCII |
| `0x84` / `0x85` / `0x89` | read effect / effect settings / key map | as above |

Everything lives in two files: [`Sources/Keyboard.swift`](Sources/Keyboard.swift) (protocol) and
[`Sources/main.swift`](Sources/main.swift) (window). [`Sources/Agent.swift`](Sources/Agent.swift) is the optional helper.
The icon is drawn by [`Resources/icon.swift`](Resources/icon.swift) (`swift Resources/icon.swift`).

Not supported yet: per-key custom colors, macros and SnapTap. The keyboard supports all three.

## License

[MIT](LICENSE). Not affiliated with Dark Project.
