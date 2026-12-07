<h1 align="center">recvx-enhanced-port (macOS)</h1>

<p align="center">
  Native macOS port of <em>Resident Evil Code: Veronica X</em> (PS2), built from the community decompilation with modern cameras, high-resolution rendering, randomizers, and online co-op.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-Apple%20Silicon%20%26%20Intel-black?logo=apple" alt="macOS" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License" /></a>
</p>

---

## What it does

- **Graphics and camera:** Widescreen support, up to 8x internal resolution, anti-aliasing, Smoother Motion frame interpolation, optional HUD, PCSX2 HD texture packs, and three camera modes (Fixed, Over Shoulder, First Person).
- **Gameplay and randomizers:** Quick knife, weapon shortcuts, door-skip options, built-in BioRand seed generator with spoiler log, enemy randomizer, and custom character/cutscene cast swaps.
- **Online co-op:** Two-player co-op over LAN or the internet via room codes, with automatic direct/relay connection and cross-play with other builds of the same version.
- **Imports and languages:** Optional character, voice, and language imports from your own copies of *Resident Evil Outbreak File #2*, *Umbrella Chronicles*, *Darkside Chronicles*, and *Code: Veronica* (Dreamcast).

## What you need

- Your own legally obtained PS2 disc image of *Resident Evil Code: Veronica X*, US release (**SLUS-20184**), as an `.iso` file. No game data is included.
- macOS 14+ (Apple Silicon or Intel, 64-bit) with OpenGL 3.3 support.
- Xcode Command Line Tools (`xcode-select --install` — full Xcode is **not** required), plus CMake and Ninja (`brew install cmake ninja`, or installable inside the builder).

## Build and run

Double-click **`MakeRecvxApp.command`** in Finder (or run it in Terminal) to open **RECVX Builder**, which checks your tools, builds the game, and packages **`Code Veronica X.app`** without Xcode:

```zsh
git clone --recursive https://github.com/passs0/recvx-enhanced-port.git
cd recvx-enhanced-port
./MakeRecvxApp.command
```

Or build from the command line:

```zsh
cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=MinSizeRel -DCMAKE_C_FLAGS="-Osize" -DCMAKE_CXX_FLAGS="-Osize" -DCMAKE_EXE_LINKER_FLAGS="-Xlinker -dead_strip"
cmake --build build --target recvx
strip -rSTx build/pc/recvx
./build/pc/recvx /path/to/SLUS-20184.iso
```

If you omit the `.iso` path, a file picker asks for it on first launch and saves the path in `save/recvx.ini`.

**Hotkeys:** `F1` settings overlay, `F2` cheats and tools, `F3` co-op window, `F5` cycle camera mode, `F8` BioRand spoiler log, `F9` import window, `F11` fullscreen.

## Documentation

- [User Guide](docs/USER_GUIDE.md) — settings, controls, saves, cheats, HD texture packs, troubleshooting
- [Menus](docs/MENUS.md) — settings, game setup, pause menu
- [Co-op](docs/COOP.md) — hosting, joining, shared loot, trading
- [Third Person](docs/THIRDPERSON.md) — Over Shoulder and First Person cameras
- [Modding & BioRand](docs/modding/README.md) — custom rooms and randomizer packs
- [Developer Architecture](docs/ARCHITECTURE.md)

## Credits

- **[aikatore/recvx-enhanced-port](https://github.com/aikatore/recvx-enhanced-port)** — upstream PC/Android enhanced port.
- **[AshfordFamily/recvx-decomp](https://github.com/AshfordFamily/recvx-decomp)** — underlying PS2 decompilation (MIT).
- **Libraries:** [SDL 3](https://github.com/libsdl-org/SDL), [Dear ImGui](https://github.com/ocornut/imgui), [miniupnpc and libnatpmp](https://github.com/miniupnp), [Monocypher](https://github.com/LoupVaillant/Monocypher), [zstd](https://github.com/facebook/zstd), [xxHash](https://github.com/Cyan4973/xxHash), and [bcdec](https://github.com/iOrange/bcdec) (see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)).
- Built with [Google Antigravity](https://antigravity.google) — macOS port and repository cleanup on top of upstream `recvx-enhanced-port`, steered and tested by hand.

## License

[MIT](LICENSE)
