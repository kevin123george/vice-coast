# Vice Coast — an Atelier Astra game

*16-Bit Sunny Vice Beach · Convertibles · Speed Traps · Heist Getaways.*

**Vice Coast** is a native macOS retro top-down GTA-inspired coastal sandbox built in Swift 6, SwiftUI 60fps `Canvas`, and real-time procedural `AVAudioEngine` 80s synthwave + engine/drift/siren audio — zero external dependencies.

![Vice Coast Action](docs/screenshots/vice-action.png)

## Features
- **True GTA 1/2 2.5D Parallax Coastal City**: Sunlit golden beach, animated turquoise Atlantic surf, swaying palm trees, striped beach umbrellas, Ocean Drive, Downtown avenues, Art-Deco hotels with rooftop pools (*Coral Palms*, *Flamingo Plaza*, *Atelier Club*, *Sunset Tower*), and an interactive **Pay 'n' Spray** garage.
- **Arcade Drift Physics & 6 Iconic 80s Vehicles**: Steal and swap between the **Palm Spider** open-top convertible, **Cheetah '86**, **Starlight GT**, **Vice Cab**, **Sunset GT**, and **VCPD Cruiser** with handbrake drifting (`Space`), persistent tire skid marks, and airborne **Stunt Ramps**.
- **Wanted Star Police Chases (`★`–`★★★★★`)**: Blast **Speed Traps** at 105+ MPH, pull off vault heists, evade pursuing VCPD cruisers with flashing lightbars & sirens, or clear your heat at **Pay 'n' Spray**.
- **Procedural 80s Synthwave Radio (`VICE FM 86.4`)**: Real-time synthesized 112 BPM synthwave bassline, arpeggio, Juno pads, dynamic vehicle RPM rumble, tire screech, and retro SFX — zero audio asset files.
- **Retro HUD & Optional CRT Scanlines (`C`)**: Live radar minimap, digital MPH speedometer, cash & Wanted stars, and the official **Atelier Astra** `Aa` studio lockup.

![Vice Coast Title Screen](docs/screenshots/vice-title.png)

## Controls

| Key | Action |
| --- | --- |
| `WASD` / `Arrow Keys` | Drive / Steer / Run on foot |
| `Space` | Handbrake drift (leaves skid marks) |
| `F` / `E` / `Enter` | Steal / Enter / Exit vehicle |
| `H` | Car horn |
| `M` | Toggle **Vice FM 86.4** 80s Synthwave Radio |
| `C` | Toggle retro CRT scanlines |
| `R` | Respawn fresh convertible on Ocean Drive |

## Build & Install

```bash
./Scripts/build_app.sh install
open "/Applications/Vice Coast.app"
```
