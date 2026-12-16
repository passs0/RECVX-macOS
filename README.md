<p align="center">
  <img src="pc/tools/macos/icon_mac.png" width="160" height="160" alt="Resident Evil Code: Veronica X Cover" />
</p>

<h1 align="center">RECVX-macOS</h1>

<p align="center">
  Native macOS port of <em>Resident Evil Code: Veronica X</em> (PS2) with RECVX Builder, high-res rendering, modern cameras, randomizers, and online co-op.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20%7C%20Apple%20Silicon%20%26%20Intel-black?logo=apple" alt="macOS 14.0+" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License" /></a>
</p>

---

## What it does

- **RECVX Builder (`MakeRecvxApp.command`):** Native Swift macOS app builder that checks dependencies, compiles the port without Xcode, bundles cover-art icons, strips binary size (`-Osize`, `strip -rSTx`), and packages **`Resident Evil Code - Veronica X.app`** in `/Applications` (with the ISO bundled inside by default so you can delete the original `.iso`).
- **macOS display & input polish:** Retina-aware scaling, auto-hiding cursor, `F11` native fullscreen, original PS2 defaults for non-graphics enhancements, and OTS aim snap when Aim Assist is enabled.
- **Graphics & cameras:** Widescreen support, up to `8×` internal resolution, anti-aliasing, MetalFX Spatial Upscaling & EDR HDR (with fixed `'RGhA'` `IOSurface` pixel format and clean OpenGL deprecation handling in `macos_metal.m`), Smoother Motion frame interpolation, optional HUD, PCSX2 HD texture packs, and three camera modes (Fixed, Over Shoulder, First Person).
- **Randomizers & online co-op:** Quick knife, weapon shortcuts, door-skip options, built-in BioRand seed generator with spoiler log, enemy/cast randomizers, and two-player co-op over LAN or internet room codes.
- **Asset imports:** Optional character, voice, and language imports from your own copies of *Resident Evil Outbreak File #2*, *Umbrella Chronicles*, *Darkside Chronicles*, and *Code: Veronica* (Dreamcast).

## Supported ISO

Provide your own legally dumped PS2 disc image of *Resident Evil Code: Veronica X*, US release (**SLUS-20184**), as an `.iso` file. No game data is included.

## Install

Requires macOS 14.0+ (Apple Silicon or Intel, OpenGL 3.3+), Xcode Command Line Tools (`xcode-select --install`), plus CMake and Ninja (`brew install cmake ninja`, or installable inside RECVX Builder):

```zsh
git clone --recursive https://github.com/passs0/RECVX-macOS.git && cd RECVX-macOS
./MakeRecvxApp.command
```

Or build from the command line:

```zsh
cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=MinSizeRel
cmake --build build --target recvx
strip -rSTx build/pc/recvx
./build/pc/recvx /path/to/SLUS-20184.iso
```

*(If you omit the `.iso` path on CLI launch, a file picker asks for it on first launch and saves the path in `save/recvx.ini`.)*

## Controls & Shortcuts

- **`F1`:** Settings overlay
- **`F2`:** Cheats and tools
- **`F3`:** Co-op window
- **`F5`:** Cycle camera mode
- **`F8`:** BioRand spoiler log
- **`F9`:** Import window
- **`F11`:** Toggle fullscreen

## Documentation

- [User Guide](docs/USER_GUIDE.md) — settings, controls, saves, cheats, HD texture packs, troubleshooting
- [Menus](docs/MENUS.md) — settings, game setup, pause menu
- [Co-op](docs/COOP.md) — hosting, joining, shared loot, trading
- [Third Person](docs/THIRDPERSON.md) — Over Shoulder and First Person cameras
- [Modding & BioRand](docs/modding/README.md) — custom rooms and randomizer packs
- [Developer Architecture](docs/ARCHITECTURE.md)

## Credits

- Upstream [aikatore/recvx-enhanced-port](https://github.com/aikatore/recvx-enhanced-port) and [AshfordFamily/recvx-decomp](https://github.com/AshfordFamily/recvx-decomp).
- **Libraries:** [SDL 3](https://github.com/libsdl-org/SDL), [Dear ImGui](https://github.com/ocornut/imgui), [miniupnpc and libnatpmp](https://github.com/miniupnp), [Monocypher](https://github.com/LoupVaillant/Monocypher), [zstd](https://github.com/facebook/zstd), [xxHash](https://github.com/Cyan4973/xxHash), and [bcdec](https://github.com/iOrange/bcdec) (see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)).
- Built with [Google Antigravity](https://antigravity.google) — macOS RECVX Builder, Retina/fullscreen/input polish, and ISO bundling on top of upstream `recvx-enhanced-port`, steered and playtested by hand.

## Credits

- **[camybiohazard/Project-Veronica](https://github.com/camybiohazard/Project-Veronica)**: Ported renderer optimizations (3-buffer vertex ring, VRR pacing), per-pixel lighting, rechargeable flashlight & screen-space shadows, surface materials & wet surfaces, enhanced fog & volumetric light glow, ambient occlusion, bloom, colour grading, anisotropic filtering, Always Have Knife, Antarctic elevator door fix, and official RetroAchievements integration.
- **[aikatore/recvx-enhanced-port](https://github.com/aikatore/recvx-enhanced-port)**: Upstream enhanced PC port.
- **[AshfordFamily/recvx-decomp](https://github.com/AshfordFamily/recvx-decomp)**: Decompilation.

## License

[MIT](LICENSE)
