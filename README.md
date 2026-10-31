# Fuji

Tiny native macOS app for the Dark Project 87 Fuji (Dpone 87, USB `1a2c:1513` ISO / `1a2c:1514` ANSI).
Settings are written into the keyboard's own memory, so the app doesn't need to keep running: set things up, save, quit.

- Lighting: effect, brightness, speed, direction, color or rainbow
- Key remaps

```sh
make install   # builds build/Fuji.app and copies it to /Applications
make check     # protocol self-test
```

Needs macOS 14+ on Apple silicon and the Xcode Command Line Tools.
