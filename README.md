# fuji

Tiny macOS CLI for the Dark Project 87 Fuji (Dpone 87, USB `1a2c:1513` ISO / `1a2c:1514` ANSI).
Settings are written into the keyboard's own memory, so nothing has to keep running.

```sh
swift build -c release && cp .build/release/fuji /usr/local/bin/

fuji info
fuji light wave -d left -s 3 --rainbow
fuji light solid -c ff8800 -b 80
fuji remap CapsLock ControlLeft
fuji remap            # list remaps
fuji remap reset
```

Effects: wave, solid, breathing, reactive, winnower, cycle, plum, shoot, spiral.
Key names follow the web `KeyboardEvent.code` names (`KeyA`, `Digit1`, `CapsLock`, `MetaLeft`, ...).
