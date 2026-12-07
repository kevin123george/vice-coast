# Vice Coast — an Atelier Astra game

*16-Bit Sunny & Neon Vice Beach · Nitro Turbo · 3 Synthwave Radio Stations · Full Chaos Sandbox.*

**Vice Coast** is a native macOS retro top-down GTA-inspired coastal sandbox built in Swift 6, SwiftUI 60fps `Canvas`, and a real-time procedural `AVAudioEngine` synth — zero external dependencies.

![Vice Coast Neon Night](docs/screenshots/vice-night.png)

## What's in v2.0
- **Dynamic Day / Sunset / Neon Night Cycle (`N`)**: Cruise bright turquoise Ocean Drive by day, golden outrun boulevards at sunset, or switch to **Neon Night** with blazing building outlines, glowing streetlamp light pools, car headlight beams, and wet-asphalt VCPD siren reflections.
- **3 Procedural 80s Radio Stations (`M` / `Tab`)**:
  - `VICE FM 86.4` — 112 BPM 80s Outrun Synthwave
  - `PALM GROOVE 98.1` — 104 BPM Miami Beach Disco-Funk
  - `NIGHTDRIVE 104.7` — 126 BPM Turbo Neon Darksynth
- **Nitro Turbo Boost (`Shift`) & Drift Recharge**: Burn rechargeable `N2O` for twin cyan afterburner flames, boosted top speed, and heavy ramming power — handbrake drifting (`Space`) rapidly refills your Nitro tank.
- **Arcade Weapons, Chain-Reaction Explosions & Destructible Street Props (`J` / `1`–`3`)**:
  - Switch between **Plasma SMG** (`1`), **Neon Rocket** (`2`), and bouncing **Pulse Grenades** (`3`) on foot or in-car.
  - Smash **Fire Hydrants** for sparkling water geysers, knock **Street Lamps** & **Beach Umbrellas** flying, pop **Neon Cargo Crates**, and ignite chain-reaction vehicle explosions for `×2`–`×8` **Vice Combo** payouts.
- **5-Star VCPD Escalation & Police Chopper (`★`–`★★★★★`)**: Evade **VCPD Cruisers** (★1–2), high-speed **VCPD Turbo Interceptors** (★3), armored **VCPD Enforcer SWAT vans** (★4–5), and an overhead **VCPD Helicopter** sweeping a searchlight cone across Vice Coast — or clear your heat at **Pay 'n' Spray**.
- **Classic `WASTED` & `BUSTED` Overlays + 6 Rotating Missions**: Heist escapes, Ocean Drive Rampage, VIP Beach Run, Nitro Speed Blitz, Harbor Stunt Show, and Midnight Cassette.

![Vice Coast Sunny Action](docs/screenshots/vice-action.png)

![Vice Coast Title Screen](docs/screenshots/vice-title.png)

## Controls

| Key | Action |
| --- | --- |
| `WASD` / `Arrow Keys` | Drive / Steer / Run on foot |
| `Shift` | **Nitro Turbo Boost** (in car) / Sprint (on foot) |
| `Space` | Handbrake drift (skid marks + fast Nitro recharge) |
| `J` or `X` | Fire active weapon (SMG / Rocket / Grenade) |
| `1` / `2` / `3` / `Q` | Select or cycle weapon |
| `F` / `E` / `Enter` | Steal / Enter / Exit vehicle |
| `N` | Cycle **Sunny / Sunset / Neon Night** |
| `M` / `Tab` | Cycle **3 Synthwave Radio Stations** |
| `H` | Car horn |
| `C` | Toggle retro CRT scanlines |
| `R` | Respawn fresh convertible on Ocean Drive |

## Build & Install

```bash
./Scripts/build_app.sh install
open "/Applications/Vice Coast.app"
```
