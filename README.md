# Vice Coast — an Atelier Astra game

*Retro PS1/PS2 Low-Poly 3D Vice Beach · Third-Person Chase Cam · Neon Night · 3 Synthwave Radio Stations.*

**Vice Coast** is a native macOS retro 3D GTA-inspired coastal sandbox built in Swift 6, Metal-backed `SceneKit`, SwiftUI HUD, and a real-time procedural `AVAudioEngine` synth — zero external dependencies.

![Vice Coast 3D Neon Night](docs/screenshots/vice-night.png)

## What's in v3.0 — Retro 3D Edition
- **Real Low-Poly 3D Vice Beach City (Metal `SceneKit`)**: Cruise palm-lined 3D Ocean Drive past towering pastel Art-Deco skyscrapers with procedural pixel-art window facades, glowing rooftop neon signs & pools, angled 3D wedge stunt ramps, neon speed trap arches, and an interactive **Pay 'n' Spray** garage bay against a shimmering turquoise Atlantic and giant 80s Outrun horizon sun.
- **3 Street-Level 3D Cameras (`V`)**:
  - `3D CHASE` — Street-level GTA Vice City third-person behind-the-bumper chase camera
  - `3D HOOD` — First-person windshield / hood street racing cam
  - `3D WIDE` — Cinematic wide third-person 3D chase cam
- **Dynamic Sunny / Sunset / Neon Night Mode (`N`)**: Blazing emissive skyscraper windows & neon roof collars, glowing streetlamp pools, 3D headlight beams, and wet-asphalt VCPD siren glow.
- **3 Procedural 80s Radio Stations (`M` / `Tab`)**: `VICE FM 86.4` (112 BPM Outrun), `PALM GROOVE 98.1` (104 BPM Miami Disco-Funk), and `NIGHTDRIVE 104.7` (126 BPM Darksynth).
- **8 Sculpted Low-Poly 3D Vehicles + Nitro Turbo (`Shift`)**: Palm Spider open-top convertible, Cheetah '86 wedge supercar, Starlight GT, Vice Cab, Sunset GT, VCPD Cruiser, VCPD Turbo Interceptor, and armored VCPD Enforcer SWAT van — with twin cyan 3D afterburner flame cones and drift-recharged `N2O`.
- **Arcade Weapons, 3D Explosions, Destructible Props & 5-Star VCPD Chopper (`J` / `1`–`3`)**: Plasma SMG, Neon Rockets, bouncing 3D Pulse Grenades, fire hydrant fountains, smashable streetlamps & beach umbrellas, `×2`–`×8` combo multiplier, and a hovering 3D **VCPD Helicopter** with a volumetric searchlight cone.

![Vice Coast 3D Sunny Ocean Drive](docs/screenshots/vice-action.png)

![Vice Coast 3D Title Screen](docs/screenshots/vice-title.png)

## Controls

| Key | Action |
| --- | --- |
| `WASD` / `Arrow Keys` | Drive / Steer / Run on foot |
| `Shift` | **Nitro Turbo Boost** (in car) / Sprint (on foot) |
| `Space` | Handbrake drift (fast Nitro recharge) |
| `V` | Cycle **3D Chase / 3D Drift / 3D Retro** camera |
| `J` or `X` | Fire active weapon |
| `1` / `2` / `3` / `Q` | Select or cycle weapon (SMG / Rocket / Grenade) |
| `F` / `E` / `Enter` | Steal / Enter / Exit vehicle |
| `N` | Cycle **Sunny / Sunset / Neon Night** |
| `M` / `Tab` | Cycle **3 Synthwave Radio Stations** |
| `H` / `C` / `R` | Horn / CRT Scanlines / Respawn convertible |

## Build & Install

```bash
./Scripts/build_app.sh install
open "/Applications/Vice Coast.app"
```
