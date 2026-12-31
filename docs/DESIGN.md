# Fuji: design

The look borrows from the control panels in *Neon Genesis Evangelion*: a black screen, orange outlines, kanji beside
English, hazard stripes, and color only where it means something. It comes from Icebox Fans & Lights, and its pieces are
the same code. That code is in `Sources/UI.swift`, and `Eva` there is the palette.

## Rules

1. **Orange is structure.** Outlines, labels and whatever is selected. Dimmed for anything quiet.
2. **A solid fill is a state**, with black bold text on it. Fuji has one: red, when the keyboard is unplugged or doesn't
   answer. When all is well it says nothing. The exception is the logo's red chip.
3. **The lights have their own colors.** On Lighting a glowing key shows the color the real one has. Nothing else on that
   page may glow, so it's always clear what is a light.
4. **Kanji go next to English, never instead of it.** Ordinary words, no show vocabulary.
5. **Capitals for names, sentences for sentences.** `SPIRAL WAVE`, but "Click a key, or drag a box over several."
6. **Corners are cut at 45°**, top left and bottom right. Nothing is rounded except the app icon, whose shape is macOS's.
7. **Draw the keyboard as it is.** Every key at its real place and width, ISO or ANSI as the one plugged in.
8. **No Save button and no "saved" label.** A change is on the keyboard when it's on the screen.

## Palette

| `Eva.` | Hex | Use |
|---|---|---|
| `orange` | `#FF9A1F` | Structure, what's selected, a key that was changed |
| `ember` | `#B0702A` | Kanji and quiet labels, hover |
| `line` | `#583916` | Rules, outlines, dim stripes, empty meter segments, unlit keys |
| `green` | `#5BE08A` | The logo's two eyes |
| `greenRule` | `#548D67` | The two thin rules around a page title |
| `red` | `#E8302A` | Unplugged, failed |
| `chip` | `#D70000` | The logo, and the mountain in the icon |
| `text` | `#E9E6E0` | What you read |
| `dim` | `#9A958C` | Details and hints |
| `panel` | `#0B0907` | Panels and the sidebar, on pure black |

The window's color space is fixed to sRGB, or an animated view can flicker between two shades after a move to another
display.

## Type

The system's monospaced font everywhere. Page titles 22 heavy, the picked key 20 heavy, values 13 bold, section labels
11 bold, details 11 regular. Section labels are the kanji in `ember` and the English in `orange`. Readings are
`KEY:VALUE` pairs, orange key and dim value.

## Pieces

| Piece | Look |
|---|---|
| `KeyboardView` | The keyboard from above, on both pages |
| `pageHeader` | Kanji and name between two thin green rules, one line of help beside it |
| `Panel` | Near-black box, `line` outline, 12-point cut corners |
| `Chip` | Every button: outlined with 6-point cuts; when on, orange outline and text with a faint orange tint |
| `Badge` | A state: solid fill, black bold kanji and word |
| `MeterSlider` | Slanted segments lit up to the value, a white bar as its handle |
| `drawHazard` | Slanted stripes: orange on the logo and icon, `line` where they only close off a column |
| `Scanlines` | Faint lines over the whole window, like a CRT |
| `Picker` | Our own color picker: a square, a hue strip and a hex field. macOS's panel isn't used |

The pointer is a hand over everything that can be clicked. Controls keep their focus rings and accessibility names.

## Words

| Kanji | English | Where |
|---|---|---|
| 富士 | Fuji | The logo |
| 照明 · 配列 | Lighting · Keys | Pages |
| 色彩 · 効果 · 配色 | Color · Effect · Style | Lighting |
| 輝度 · 速度 · 方向 · 範囲 · 消灯 | Brightness · Speed · Direction · Keys · Off | Lighting |
| 鍵 · 動作 · 変更 | Key · Acts as · Changed keys | Keys |
| 切断 · 警告 | Unplugged · Failed | The link to the keyboard |

## The keyboard

- **Lighting:** a lit key has its color in its outline, legend and face, with some light in the gaps
  around it. Selected keys get an orange outline and no tint, so their color still shows.
- **Keys:** nothing is lit. A changed key says what it does now in orange, under what's printed on it in small `ember`.
- **Effects and styles.** An *effect* is played by the keyboard's own chip. A *style* is painted: one color per key.
- **The picture stands still.** The keyboard doesn't tell where a moving effect is, so a moving picture falls out of step
  with it, which looks broken. It shows the effect's colors, or its color, and leaves the motion to the keys.
- A new style goes in `styles` and `Look.paint` in `Sources/Look.swift`, and the picture follows by itself.

## App icon

Red Fuji as a keycap. From the side a keycap and the mountain are the same shape: wide at the bottom, flat on top, with a
dip that is both a keycap's dish and the crater. It's in the red the mountain turns at dawn, with a snow cap, the sun
behind it cut into slices, and a line of light under the key, on black between two bands of hazard stripes. Everything is
flat color. It's drawn in code (`Resources/icon/main.swift`), the same at every size; `make icon` rebuilds it.
