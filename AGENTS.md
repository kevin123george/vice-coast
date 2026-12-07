# Vice Coast — Agent Instructions

## Overview
**Vice Coast — an Atelier Astra game** (`com.atelierastra.vicecoast`) is a native macOS 16-bit retro top-down GTA-style sunny coastal sandbox built with Swift 6, SwiftUI 60fps `Canvas`, and procedural `AVAudioEngine` 80s synthwave + vehicle DSP.

## Layout
- `Sources/ViceCoast/Models/GameModels.swift` — Vehicles, pedestrians, buildings, missions, speed traps, stunt ramps, save state.
- `Sources/ViceCoast/Engine/CityWorld.swift` — 2800×2200 sunny coastal city (Ocean Drive, golden beach, 2.5D art-deco blocks, Pay 'n' Spray, 4 speed traps, 4 stunt ramps).
- `Sources/ViceCoast/Engine/GameEngine.swift` — 60fps arcade drift physics, on-foot + carjacking, traffic AI, Wanted-star police pursuit, and 5 rotating getaway missions.
- `Sources/ViceCoast/Audio/RetroAudioEngine.swift` — Offline procedural 80s synthwave radio (`VICE FM 86.4`), dynamic RPM engine, tire drift screech, siren, and SFX.
- `Sources/ViceCoast/Views/{ViceRenderer,MainView,ScreenshotExporter}.swift` — 2.5D parallax Canvas renderer, radar minimap, CRT scanlines, Atelier Astra `Aa` HUD.

## Build & Verify
- Build & install: `./Scripts/build_app.sh install`
- Export Retina screenshots: `"/Applications/Vice Coast.app/Contents/MacOS/ViceCoast" --export-screenshots docs/screenshots`
- Remotes: `forgejo` (`ssh://git@100.79.4.107:2223/atelier-astra/vice-coast.git`) & public GitHub `kevin123george/vice-coast`.
