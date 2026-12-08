# Vice Coast — Bamberg Retro 3D Edition (an Atelier Astra game)

*Real OpenStreetMap Bamberg Altstadt · Altes Rathaus · Bamberger Dom · Klein-Venedig · Street-Level Retro 3D GTA Sandbox.*

**Vice Coast** is a native macOS retro 3D GTA-inspired sandbox modeled directly after **Bamberg** using the real OpenStreetMap layout & landmarks from *Little Bamberg* — built in Swift 6, Metal-backed `SceneKit`, SwiftUI HUD, and a real-time procedural `AVAudioEngine` synth with zero external dependencies.

![Vice Coast Bamberg Neon Night](docs/screenshots/vice-night.png)

## Real Bamberg 3D World (v4.0)
- **Authentic Bamberg OSM Map**: Loaded directly from real OpenStreetMap Bamberg data — **190 real streets**, **20 named Regnitz bridges** (*Untere Brücke*, *Obere Brücke*, *Bischofsmühlbrücke*, *Nonnenbrücke*, *Geyerswörthbrücke*, *Markusstraße*), the curving **Regnitz River**, and **260 Franconian Fachwerk & Baroque Altstadt houses** with pitched terracotta roofs.
- **8 Bespoke Low-Poly 3D Bamberg Landmarks**:
  - **Altes Rathaus** (island pier in the Regnitz, frescoed baroque body, copper onion-dome gate tower & half-timbered Rottmeisterhaus)
  - **Bamberger Dom** (monumental Romanesque nave & four towering green copper spires)
  - **Klein-Venedig** (colorful half-timbered fishermen's houses with river balconies)
  - **Schlenkerla** (historic dark half-timbered Rauchbier tavern with hanging golden sign)
  - **Rosengarten** (baroque rose beds, fountain & copper-domed pavilion)
  - **Wasserschloss Concordia** (ochre baroque river palace)
  - **Neue Residenz** & **Maxplatz** (*Maximiliansbrunnen* plaza)
- **3 Street-Level 3D Cameras (`V`)**: `3D CHASE` (classic GTA Vice City behind-the-bumper), `3D HOOD` (first-person windshield), and `3D WIDE`.
- **Sunny Bavarian Day / Golden Franconian Sunset / Neon Night (`N`)**: Glowing Fachwerk & hotel windows, 3D car headlights, neon underglow, streetlamp pools, twinkling night starfield, and a sweeping **VCPD Police Chopper** spotlight over the Regnitz.
- **Full Sandbox Arsenal & Juice**: 8 swappable 3D rides (`G`), Nitro Turbo (`Shift`), drift body roll & 3D asphalt skid marks (`Space`), live Drift Cash banking, Plasma SMG / Neon Rockets / Pulse Grenades (`J` / `1`–`3`), 24 spinning 3D pickups (including 8 golden Atelier Astra Trophies — one at each Bamberg landmark!), 3 procedural 80s synthwave radio stations (`M` / `Tab`), and 6 Bamberg missions (*Domberg Vault Heist*, *Schlenkerla Express*, *Altstadt Rampage*, *Klein-Venedig Blitz*, *Regnitz River Jump*, *Rosengarten Cassette*).

![Vice Coast Bamberg Sunny Action](docs/screenshots/vice-action.png)

![Vice Coast Bamberg Title Screen](docs/screenshots/vice-title.png)

## Controls

| Key | Action |
| --- | --- |
| `WASD` / `Arrow Keys` | Drive / Steer / Run on foot |
| `Shift` | **Nitro Turbo Boost** (in car) / Sprint (on foot) |
| `Space` | Handbrake drift (3D skid marks + Drift Cash + Nitro recharge) |
| `G` | **Quick Garage** — swap through all 8 3D vehicles |
| `V` | Cycle **3D Chase / 3D Hood / 3D Wide** camera |
| `J` or `X` | Fire active weapon |
| `1` / `2` / `3` / `Q` | Select or cycle weapon (SMG / Rocket / Grenade) |
| `F` / `E` / `Enter` | Steal / Enter / Exit vehicle |
| `N` | Cycle **Sunny / Sunset / Neon Night** |
| `M` / `Tab` | Cycle **3 Synthwave Radio Stations** |
| `H` / `C` / `R` | Horn / CRT Scanlines / Respawn at Grüner Markt |

## Build & Install

```bash
./Scripts/build_app.sh install
open "/Applications/Vice Coast.app"
```
