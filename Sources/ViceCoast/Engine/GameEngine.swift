import AppKit
import Foundation
import Observation
import SwiftUI

enum GameScreenState: Equatable, Sendable {
    case title
    case playing
    case wasted
    case busted
}

@Observable
@MainActor
final class ViceGameEngine {
    let world = CityWorld.shared
    let audio = RetroAudioEngine()

    var screenState: GameScreenState = .title
    var frameTick: UInt64 = 0
    var worldTime: Double = 0

    // Settings & Atmosphere
    var soundEnabled: Bool = true {
        didSet { audio.setMasterEnabled(soundEnabled) }
    }
    var radioStation: RadioStation = .viceFM {
        didSet { audio.setStation(radioStation) }
    }
    var timeOfDay: TimeOfDay = .sunny
    var cameraMode: CameraMode = .chase3D
    var crtScanlines: Bool = true

    // Entities
    var player = PlayerState(pos: CityWorld.playerSpawnPos)
    var vehicles: [Vehicle] = []
    var pedestrians: [Pedestrian] = []
    var streetProps: [StreetProp] = []
    var pickups: [StreetPickup] = []
    var projectiles: [Projectile] = []
    var explosions: [ExplosionRing] = []
    var chopper = PoliceChopper()
    var skidMarks: [SkidMark] = []
    var particles: [Particle] = []
    var speedTraps: [SpeedTrap] = []
    var stuntRamps: [StuntRamp] = []
    var activeMission: ActiveMission?
    var banner: FloatingBanner?
    var currentStreetName: String = "OBSTMARKT"

    // Camera & Screen FX
    var cameraPos = CityWorld.playerSpawnPos
    var cameraYaw: Double = CityWorld.playerSpawnAngle // smooth 3D chase heading in radians
    var cameraZoom: Double = 1.0
    var screenShake: Double = 0
    var speedFlashAlpha: Double = 0
    var bustedProgress: Double = 0 // 0...1 when cops pin you down

    // Direct 60Hz Metal 3D viewport sync hook (bypasses SwiftUI updateNSView throttling!)
    var onFrameStepped: (() -> Void)?

    // Live Input State (macOS keyCodes)
    private var pressedKeys: Set<UInt16> = []
    private var sprayCooldown: Double = 0
    private var policeSpawnTimer: Double = 0
    private var trafficRespawnTimer: Double = 0
    private var missionIndex: Int = 0
    private var wasNitroActive: Bool = false
    private var loopTask: Task<Void, Never>?
    private var lastFrameDate = Date()

    private let saveURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let folder = appSupport.appendingPathComponent("ViceCoast", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("save.json")
    }()

    var currentVehicle: Vehicle? {
        guard let vid = player.vehicleID else { return nil }
        return vehicles.first(where: { $0.id == vid })
    }

    var currentSpeedMPH: Int {
        guard let v = currentVehicle else { return 0 }
        return Int((abs(v.speed) * 0.44).rounded())
    }

    init() {
        loadSave()
        resetWorldEntities()
        if !CommandLine.arguments.contains("--export-screenshots") && !CommandLine.arguments.contains("--playtest") {
            startGameLoop()
        }
    }

    // MARK: - Save Persistence

    private func loadSave() {
        guard let data = try? Data(contentsOf: saveURL),
              let saved = try? JSONDecoder().decode(ViceSaveData.self, from: data)
        else { return }
        player.highScore = saved.highScore
    }

    private func persistSave() {
        guard !CommandLine.arguments.contains("--export-screenshots") && !CommandLine.arguments.contains("--playtest") else { return }
        if player.score > player.highScore {
            player.highScore = player.score
        }
        let saved = ViceSaveData(
            highScore: player.highScore,
            bestCash: player.cash,
            missionsCompleted: player.missionsCompleted
        )
        if let data = try? JSONEncoder().encode(saved) {
            try? data.write(to: saveURL, options: .atomic)
        }
    }

    // MARK: - World Setup & Start

    func startGame() {
        audio.startIfNeeded()
        audio.setMasterEnabled(soundEnabled)
        audio.setStation(radioStation)
        resetWorldEntities()
        screenState = .playing
        showBanner(
            title: "WELCOME TO BAMBERG",
            subtitle: "ALTES RATHAUS AHEAD · SHIFT NITRO · G SWAP CAR · N NIGHT",
            accentHex: "#3FF2FF",
            duration: 3.6
        )
    }

    func cycleRadioStation() {
        radioStation = radioStation.next()
        audio.play(.radioSwitch)
        showBanner(title: radioStation.label, subtitle: radioStation.genreTag, accentHex: radioStation.tintHex, duration: 2.0)
    }

    func cycleTimeOfDay() {
        timeOfDay = timeOfDay.next()
        let sub = switch timeOfDay {
        case .sunny: "TURQUOISE SURF · CLASSIC 1986 COAST"
        case .sunset: "OUTRUN HORIZON · STREETLAMPS IGNITED"
        case .neonNight: "HEADLIGHTS ON · NEON STRIP OVERDRIVE"
        }
        showBanner(title: timeOfDay.label, subtitle: sub, accentHex: timeOfDay.tintHex, duration: 2.0)
    }

    func cycleCameraMode() {
        cameraMode = cameraMode.next()
        let sub = switch cameraMode {
        case .chase3D: "STREET-LEVEL THIRD-PERSON CHASE CAM"
        case .hood3D: "FIRST-PERSON HOOD & WINDSHIELD CAM"
        case .wideChase3D: "CINEMATIC WIDE THIRD-PERSON CHASE CAM"
        }
        showBanner(title: cameraMode.label, subtitle: sub, accentHex: "#3FF2FF", duration: 1.8)
    }

    func selectWeapon(_ kind: WeaponKind) {
        player.weapon = kind
        showBanner(title: kind.label, subtitle: "PRESS J OR X TO FIRE", accentHex: kind.accentHex, duration: 1.5)
    }

    func resetWorldEntities() {
        pressedKeys.removeAll()
        skidMarks.removeAll()
        particles.removeAll()
        projectiles.removeAll()
        explosions.removeAll()
        streetProps = world.initialProps
        pickups = world.initialPickups
        speedTraps = world.speedTraps
        stuntRamps = world.stuntRamps
        chopper = PoliceChopper()
        sprayCooldown = 0
        policeSpawnTimer = 0
        trafficRespawnTimer = 0
        screenShake = 0
        speedFlashAlpha = 0
        bustedProgress = 0
        wasNitroActive = false

        let prevHigh = player.highScore
        let prevCash = screenState == .title ? 500 : max(500, Int(Double(player.cash) * 0.85))
        player = PlayerState(pos: CityWorld.playerSpawnPos)
        player.angle = CityWorld.playerSpawnAngle
        player.highScore = prevHigh
        player.cash = prevCash

        // Spawn Player's signature turquoise Palm Spider convertible on Grüner Markt facing Altes Rathaus & Bamberger Dom!
        var starterCar = Vehicle(
            id: UUID(),
            kind: .palmSpider,
            pos: CityWorld.playerSpawnPos,
            angle: CityWorld.playerSpawnAngle,
            colorHex: "#3FF2FF",
            health: 100,
            isPlayerOwned: true
        )
        starterCar.speed = 0
        player.vehicleID = starterCar.id

        var spawned: [Vehicle] = [starterCar]

        // Parked exotic rides around exact Google Maps Bamberg landmarks ready to steal!
        let parkedMeterSpecs: [(VehicleKind, Double, Double, Double, String)] = [
            (.cheetah, 185, -285, 2.1, "#FF5E9C"),        // Maxplatz
            (.starlightGT, -125, -10, 0.1, "#A78BFA"),    // Schlenkerla / Dominikanerstraße
            (.muscle, -265, 80, -0.4, "#FFB45E"),         // Bamberger Dom / Karolinenstraße
            (.viceCab, 122, -122, 2.2, "#FFD15C"),        // Grüner Markt
            (.cheetah, -255, -265, 0.6, "#3FF2FF"),       // Klein-Venedig / Sandstraße
            (.palmSpider, 118, 515, -1.4, "#FF75B5"),     // Concordia
            (.police, 370, -4, 3.0, "#F2FAFF"),           // Schönleinsplatz / Lange Straße
            (.interceptor, -335, -55, 0.3, "#182235")     // Rosengarten / Neue Residenz
        ]
        for (kind, mx, my, ang, hex) in parkedMeterSpecs {
            spawned.append(Vehicle(id: UUID(), kind: kind, pos: CityWorld.fromMeters(mx, my), angle: ang, colorHex: hex, health: kind.baseHealth))
        }

        // Cruising AI Traffic on real Bamberg streets!
        for i in 0..<18 {
            spawned.append(makeTrafficVehicle(seed: i))
        }
        vehicles = spawned

        // Strolling Bamberg Altstadt pedestrians on Maxplatz, Grüner Markt, Lange Straße, Dominikanerstraße & Domplatz
        let shirts = ["#FF5E9C", "#3FF2FF", "#FFD15C", "#FFB45E", "#A78BFA", "#7CF5D4", "#FFFFFF"]
        let hairs = ["#2A1A1F", "#F2C14E", "#5C3A21", "#1B1B2F"]
        let pedMeterZones: [(Double, Double)] = [
            (182, -288), (138, -168), (52, -68), (-132, -8),
            (-265, 78), (-355, -62), (-250, -240), (260, -54)
        ]
        var peds: [Pedestrian] = []
        for i in 0..<30 {
            let base = pedMeterZones[i % pedMeterZones.count]
            let p = CityWorld.fromMeters(
                base.0 + Double(((i * 11) % 24) - 12),
                base.1 + Double(((i * 13) % 24) - 12)
            )
            peds.append(
                Pedestrian(
                    id: UUID(),
                    pos: p,
                    angle: Double(i) * 0.9,
                    walkSpeed: 28 + Double(i % 4) * 7,
                    shirtHex: shirts[i % shirts.count],
                    hairHex: hairs[i % hairs.count],
                    stridePhase: Double(i) * 0.6
                )
            )
        }
        pedestrians = peds

        cameraPos = player.pos
        cameraYaw = CityWorld.playerSpawnAngle
        cameraZoom = 1.0
        currentStreetName = world.nearestStreetName(to: player.pos)
        missionIndex = 0
        assignNextMission()
    }

    private func makeTrafficVehicle(seed i: Int) -> Vehicle {
        let trafficKinds: [VehicleKind] = [.viceCab, .palmSpider, .muscle, .cheetah, .starlightGT]
        let trafficColors = ["#FF5E9C", "#FFD15C", "#3FF2FF", "#FFB45E", "#A78BFA", "#7CF5D4", "#FFF5E4"]
        let kind = trafficKinds[i % trafficKinds.count]
        let color = trafficColors[(i * 3) % trafficColors.count]

        // Prefer real drivable Bamberg avenues (primary, secondary, tertiary, residential)
        let drivable = world.roads.filter { $0.points.count >= 2 && ($0.kind == "primary" || $0.kind == "secondary" || $0.kind == "tertiary" || $0.kind == "residential") }
        let pool = drivable.isEmpty ? world.roads : drivable
        if !pool.isEmpty {
            let road = pool[abs(i * 17) % pool.count]
            let segIdx = abs(i * 3) % max(1, road.points.count - 1)
            let a = road.points[segIdx]
            let b = road.points[min(road.points.count - 1, segIdx + 1)]
            let ang = atan2(b.y - a.y, b.x - a.x)
            var v = Vehicle(id: UUID(), kind: kind, pos: (a + b) * 0.5, angle: ang, colorHex: color, health: kind.baseHealth, isTrafficAI: true)
            v.aiTargetSpeed = 115 + Double((i * 19) % 65)
            return v
        }
        var fallback = Vehicle(id: UUID(), kind: kind, pos: CityWorld.fromMeters(210, -64), angle: 0.16, colorHex: color, health: kind.baseHealth, isTrafficAI: true)
        fallback.aiTargetSpeed = 130
        return fallback
    }

    // MARK: - Keyboard Input (Zero-Latency NSEvent)

    func handleKeyDown(_ event: NSEvent) -> Bool {
        let code = event.keyCode
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) { return false }

        if screenState == .title || screenState == .busted || screenState == .wasted {
            if code == 36 || code == 76 || code == 49 || code == 15 { // Return, Space, or R
                startGame()
                return true
            }
            return false
        }

        if !event.isARepeat {
            switch code {
            case 3, 14, 36: // F, E, Return -> enter / exit car
                toggleEnterExitVehicle()
                return true
            case 4: // H -> Horn
                if player.vehicleID != nil {
                    audio.play(.horn)
                }
                return true
            case 46, 48: // M or Tab -> Cycle 3 Synthwave Radio Stations
                cycleRadioStation()
                return true
            case 45: // N -> Cycle Sunny / Sunset / Neon Night
                cycleTimeOfDay()
                return true
            case 9: // V -> Cycle 3D Camera Mode
                cycleCameraMode()
                return true
            case 8: // C -> CRT Scanlines
                crtScanlines.toggle()
                return true
            case 15: // R -> Respawn fresh car
                respawnPlayerCar()
                return true
            case 5: // G -> Instant Car Spawner / Cycle through all 8 3D rides!
                cyclePlayerCar()
                return true
            case 18: // 1 -> Plasma SMG
                selectWeapon(.blaster)
                return true
            case 19: // 2 -> Neon Rocket
                selectWeapon(.rocket)
                return true
            case 20: // 3 -> Pulse Grenade
                selectWeapon(.grenade)
                return true
            case 12: // Q -> Cycle weapon
                selectWeapon(player.weapon.next())
                return true
            default:
                break
            }
        }

        pressedKeys.insert(code)
        return true
    }

    func handleKeyUp(_ event: NSEvent) {
        pressedKeys.remove(event.keyCode)
    }

    func handleFlagsChanged(_ event: NSEvent) {
        // Track Shift cleanly for Nitro Turbo & Sprint!
        if event.modifierFlags.contains(.shift) {
            pressedKeys.insert(56)
        } else {
            pressedKeys.remove(56)
            pressedKeys.remove(60)
        }
    }

    func clearInputs() {
        pressedKeys.removeAll()
    }

    func setSimulatedKey(_ code: UInt16, down: Bool) {
        if down { pressedKeys.insert(code) } else { pressedKeys.remove(code) }
    }

    // MARK: - 60fps Loop

    private func startGameLoop() {
        loopTask?.cancel()
        lastFrameDate = Date()
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard !Task.isCancelled, let self else { break }
                let now = Date()
                let dt = min(0.05, max(0.004, now.timeIntervalSince(self.lastFrameDate)))
                self.lastFrameDate = now
                self.step(dt: dt)
            }
        }
    }

    func step(dt: Double) {
        worldTime += dt

        if let b = banner {
            if b.remaining - dt <= 0 {
                banner = nil
            } else {
                banner?.remaining = b.remaining - dt
            }
        }

        if screenShake > 0 { screenShake = max(0, screenShake - dt * 28.0) }
        if speedFlashAlpha > 0 { speedFlashAlpha = max(0, speedFlashAlpha - dt * 2.2) }
        if sprayCooldown > 0 { sprayCooldown = max(0, sprayCooldown - dt) }
        if player.fireCooldown > 0 { player.fireCooldown = max(0, player.fireCooldown - dt) }

        if player.comboTimer > 0 {
            player.comboTimer -= dt
            if player.comboTimer <= 0 {
                player.comboMultiplier = 1
            }
        }

        if screenState == .title {
            let orbitY = 1050.0 + sin(worldTime * 0.22) * 520.0
            let orbitX = 1960.0 + cos(worldTime * 0.17) * 140.0
            cameraPos = Vec2(x: orbitX, y: orbitY)
            updateTraffic(dt: dt)
            updatePedestrians(dt: dt)
            frameTick &+= 1
            onFrameStepped?()
            return
        }

        guard screenState == .playing else {
            updateParticles(dt: dt)
            updateExplosions(dt: dt)
            audio.updateTelemetry(inVehicle: false, speedRatio: 0, drifting: false, nitro: false, siren: false, chopper: false)
            frameTick &+= 1
            onFrameStepped?()
            return
        }

        // Player movement (car or on foot)
        if let vid = player.vehicleID, let idx = vehicles.firstIndex(where: { $0.id == vid }) {
            updatePlayerVehicle(index: idx, dt: dt)
        } else {
            updatePlayerOnFoot(dt: dt)
        }

        // Fire weapon (J = 38, X = 7)
        if (isKeyDown(38) || isKeyDown(7)) && player.fireCooldown <= 0 {
            fireActiveWeapon()
        }

        updateTraffic(dt: dt)
        updatePoliceAI(dt: dt)
        updateChopper(dt: dt)
        resolveVehicleCollisions()
        updateBurningAndWreckedVehicles(dt: dt)
        updateStreetProps(dt: dt)
        updatePickups(dt: dt)
        updateProjectiles(dt: dt)
        updateExplosions(dt: dt)
        updatePedestrians(dt: dt)
        updateCityFeatures(dt: dt)
        updateMission(dt: dt)
        updateWantedSystem(dt: dt)
        updateParticles(dt: dt)
        updateCamera(dt: dt)
        if frameTick % 12 == 0 {
            currentStreetName = world.nearestStreetName(to: player.pos)
        }

        // Maintain lively traffic density after explosions
        trafficRespawnTimer += dt
        if trafficRespawnTimer > 4.0 {
            trafficRespawnTimer = 0
            let activeTraffic = vehicles.filter { $0.isTrafficAI && !$0.isWrecked }.count
            if activeTraffic < 12 {
                vehicles.append(makeTrafficVehicle(seed: Int.random(in: 0...999)))
            }
        }

        // Update procedural audio telemetry
        if let v = currentVehicle {
            audio.updateTelemetry(
                inVehicle: true,
                speedRatio: abs(v.speed) / v.kind.maxSpeed,
                drifting: v.drifting,
                nitro: v.nitroActive,
                siren: player.wantedLevel > 0,
                chopper: chopper.active
            )
        } else {
            audio.updateTelemetry(
                inVehicle: false,
                speedRatio: 0,
                drifting: false,
                nitro: false,
                siren: player.wantedLevel > 0,
                chopper: chopper.active
            )
        }

        frameTick &+= 1
        onFrameStepped?()
    }

    // MARK: - Player Vehicle & Nitro Physics

    private func updatePlayerVehicle(index idx: Int, dt: Double) {
        var v = vehicles[idx]
        if v.isWrecked {
            toggleEnterExitVehicle()
            return
        }

        let accelInput: Double = (isKeyDown(13) || isKeyDown(126)) ? 1.0 : 0.0   // W / Up
        let brakeInput: Double = (isKeyDown(1) || isKeyDown(125)) ? 1.0 : 0.0    // S / Down
        let leftInput: Double = (isKeyDown(0) || isKeyDown(123)) ? 1.0 : 0.0     // A / Left
        let rightInput: Double = (isKeyDown(2) || isKeyDown(124)) ? 1.0 : 0.0    // D / Right
        let handbrake = isKeyDown(49)                                             // Space
        let shiftDown = isKeyDown(56) || isKeyDown(60)                            // Shift -> NITRO!

        let steer = rightInput - leftInput
        v.steerVisual = steer
        v.braking = brakeInput > 0 || handbrake

        let forward = Vec2(x: cos(v.angle), y: sin(v.angle))
        let rightVec = Vec2(x: -sin(v.angle), y: cos(v.angle))

        var fwdSpeed = v.vel.x * forward.x + v.vel.y * forward.y
        var latSpeed = v.vel.x * rightVec.x + v.vel.y * rightVec.y

        // Nitro Turbo Boost!
        let wantsNitro = shiftDown && player.nitro > 4.0 && v.heightZ <= 2.0 && (accelInput > 0 || fwdSpeed > 80)
        v.nitroActive = wantsNitro
        if wantsNitro {
            if !wasNitroActive { audio.play(.nitroIgnite) }
            player.nitro = max(0, player.nitro - 40.0 * dt)
            screenShake = max(screenShake, 1.4)
        } else {
            let recharge = v.drifting ? 34.0 : 17.0
            player.nitro = min(100, player.nitro + recharge * dt)
        }
        wasNitroActive = wantsNitro

        let onSand = v.pos.x > CityWorld.beachSandX && v.heightZ <= 1.0
        let baseMax = onSand ? v.kind.maxSpeed * 0.74 : v.kind.maxSpeed
        let maxSpd = wantsNitro ? baseMax * 1.32 : baseMax

        if v.heightZ <= 1.0 {
            if accelInput > 0 || wantsNitro {
                let boost = wantsNitro ? 1.68 : 1.0
                fwdSpeed += v.kind.acceleration * max(accelInput, wantsNitro ? 1.0 : 0.0) * boost * dt
            }
            if brakeInput > 0 {
                if fwdSpeed > 25 {
                    fwdSpeed -= v.kind.acceleration * 1.45 * dt
                } else {
                    fwdSpeed -= v.kind.acceleration * 0.65 * dt
                }
            }
            let drag = handbrake ? 2.1 : (wantsNitro ? 0.38 : 0.90)
            fwdSpeed *= max(0, 1.0 - drag * dt)
            fwdSpeed = max(-baseMax * 0.36, min(maxSpd, fwdSpeed))

            let speedFactor = min(1.0, abs(fwdSpeed) / 70.0)
            let reverseSign = fwdSpeed >= -5 ? 1.0 : -1.0
            let driftSteerBoost = handbrake ? 1.38 : 1.0
            v.angle += steer * v.kind.turnRate * driftSteerBoost * speedFactor * reverseSign * dt

            let grip = handbrake ? 2.2 : (onSand ? 4.2 : 9.0)
            latSpeed *= max(0, 1.0 - grip * dt)
            v.drifting = (handbrake && abs(fwdSpeed) > 120) || abs(latSpeed) > 95
        } else {
            v.drifting = false
        }

        let newForward = Vec2(x: cos(v.angle), y: sin(v.angle))
        let newRight = Vec2(x: -sin(v.angle), y: cos(v.angle))
        v.vel = newForward * fwdSpeed + newRight * latSpeed
        v.speed = fwdSpeed

        // Nitro afterburner flames!
        if wantsNitro {
            let tail = v.pos - newForward * (v.kind.length * 0.54)
            let exhaustL = tail + newRight * (v.kind.width * 0.22)
            let exhaustR = tail - newRight * (v.kind.width * 0.22)
            let flameCol = Bool.random() ? "#3FF2FF" : "#FF5E9C"
            particles.append(Particle(pos: exhaustL, vel: newForward * -55 + Vec2(x: Double.random(in: -10...10), y: Double.random(in: -10...10)), colorHex: flameCol, size: Double.random(in: 2.2...3.8), life: 0.14, maxLife: 0.14))
            particles.append(Particle(pos: exhaustR, vel: newForward * -55 + Vec2(x: Double.random(in: -10...10), y: Double.random(in: -10...10)), colorHex: "#FFB45E", size: Double.random(in: 2.0...3.4), life: 0.14, maxLife: 0.14))
        }

        // Vertical stunt jump arc
        if v.heightZ > 0 || v.velZ > 0 {
            v.heightZ += v.velZ * dt
            v.velZ -= 380.0 * dt
            if v.heightZ <= 0 {
                v.heightZ = 0
                v.velZ = 0
                screenShake = max(screenShake, 5.5)
                spawnBurst(at: v.pos, colorHex: "#FFB45E", count: 12)
            }
        }

        let oldPos = v.pos
        var nextPos = v.pos + v.vel * dt
        nextPos.x = max(240, min(CityWorld.width - 240, nextPos.x))
        nextPos.y = max(240, min(CityWorld.height - 240, nextPos.y))

        // Smooth wall-sliding Building Collision (never snags on narrow Bamberg corners!)
        if v.heightZ < 24, let hit = world.collidesWithBuilding(pos: nextPos, radius: 7.5) {
            let impact = v.vel.length
            let tryX = Vec2(x: nextPos.x, y: oldPos.y)
            let tryY = Vec2(x: oldPos.x, y: nextPos.y)
            if world.collidesWithBuilding(pos: tryX, radius: 7.5) == nil {
                nextPos = tryX
                v.vel.y *= 0.0
                v.vel.x *= 0.85
            } else if world.collidesWithBuilding(pos: tryY, radius: 7.5) == nil {
                nextPos = tryY
                v.vel.x *= 0.0
                v.vel.y *= 0.85
            } else {
                nextPos = oldPos
                v.vel = v.vel * -0.18
            }
            v.speed *= 0.65
            if impact > 145 {
                screenShake = max(screenShake, min(8, impact * 0.02))
                audio.play(.crash)
                spawnBurst(at: nextPos, colorHex: hit.neonTrimHex, count: 6)
                v.health = max(0, v.health - impact * 0.016)
                if v.health <= 25 && !v.isBurning {
                    igniteVehicle(&v, isPlayerCar: true)
                }
            }
        }

        // Tire skid marks, smoke & live Drift Cash banking!
        if v.drifting && v.heightZ <= 1.0 {
            if abs(v.speed) > 150 {
                player.activeDriftScore += abs(v.speed) * 0.42 * dt
            }
            let rearOffset = newForward * (-v.kind.length * 0.34)
            let tireHalf = newRight * (v.kind.width * 0.36)
            skidMarks.append(SkidMark(from: oldPos + rearOffset + tireHalf, to: nextPos + rearOffset + tireHalf, alpha: 0.44))
            skidMarks.append(SkidMark(from: oldPos + rearOffset - tireHalf, to: nextPos + rearOffset - tireHalf, alpha: 0.44))
            if skidMarks.count > 440 {
                skidMarks.removeFirst(skidMarks.count - 440)
            }
            if Int(worldTime * 60) % 2 == 0 {
                particles.append(
                    Particle(
                        pos: nextPos + rearOffset,
                        vel: Vec2(x: Double.random(in: -25...25), y: Double.random(in: -25...25)),
                        colorHex: onSand ? "#F5D7A1" : "#E6F4FA",
                        size: Double.random(in: 5...9),
                        life: 0.45,
                        maxLife: 0.45
                    )
                )
            }
        } else if player.activeDriftScore > 0 {
            let banked = Int(player.activeDriftScore.rounded())
            player.activeDriftScore = 0
            if banked >= 45 {
                let payout = banked * player.comboMultiplier
                player.cash += payout
                player.score += payout
                player.comboMultiplier = min(8, player.comboMultiplier + 1)
                player.comboTimer = 5.5
                audio.play(.driftBank)
                showBanner(title: "SLICK DRIFT! +$\(payout)", subtitle: "COMBO ×\(player.comboMultiplier) · NITRO CHARGED", accentHex: "#FF5E9C", duration: 1.8)
                persistSave()
            }
        }

        v.pos = nextPos
        vehicles[idx] = v
        player.pos = v.pos
        player.angle = v.angle
    }

    private func updatePlayerOnFoot(dt: Double) {
        let fwdInput = (isKeyDown(13) || isKeyDown(126)) ? 1.0 : 0.0
        let backInput = (isKeyDown(1) || isKeyDown(125)) ? 1.0 : 0.0
        let leftInput = (isKeyDown(0) || isKeyDown(123)) ? 1.0 : 0.0
        let rightInput = (isKeyDown(2) || isKeyDown(124)) ? 1.0 : 0.0
        let sprint = isKeyDown(56) || isKeyDown(60)

        // Always camera-relative third-person / first-person 3D movement!
        let camFwd = Vec2(x: cos(cameraYaw), y: sin(cameraYaw))
        let camRight = Vec2(x: -sin(cameraYaw), y: cos(cameraYaw))
        let dir = camFwd * (fwdInput - backInput) + camRight * (rightInput - leftInput)
        if dir.lengthSquared > 0.01 {
            let n = dir.normalized()
            let spd = sprint ? 205.0 : 132.0
            let next = Vec2(
                x: max(220, min(CityWorld.width - 220, player.pos.x + n.x * spd * dt)),
                y: max(220, min(CityWorld.height - 220, player.pos.y + n.y * spd * dt))
            )
            if world.collidesWithBuilding(pos: next, radius: 10) == nil {
                player.pos = next
            }
            player.angle = atan2(n.y, n.x)
            player.stridePhase += dt * (sprint ? 15.0 : 10.0)
        }
        player.nitro = min(100, player.nitro + 12.0 * dt)
    }

    // MARK: - Weapons & Explosions

    func fireActiveWeapon() {
        let weapon = player.weapon
        player.fireCooldown = weapon.cooldown

        let fwd = Vec2(x: cos(player.angle), y: sin(player.angle))
        let right = Vec2(x: -sin(player.angle), y: cos(player.angle))
        let inCar = player.vehicleID != nil
        let origin = player.pos + fwd * (inCar ? 32.0 : 16.0)

        switch weapon {
        case .blaster:
            let spread = Double.random(in: -0.05...0.05)
            let ang = player.angle + spread
            let dir = Vec2(x: cos(ang), y: sin(ang))
            let speed = 780.0 + (inCar ? max(0, currentVehicle?.speed ?? 0) * 0.5 : 0)
            projectiles.append(Projectile(kind: .blaster, pos: origin + (inCar ? right * Double.random(in: -8...8) : .zero), vel: dir * speed, heightZ: 8, velZ: 0, life: 0.72, fromPlayer: true, colorHex: "#3FF2FF"))
            audio.play(.blaster)
            spawnBurst(at: origin, colorHex: "#3FF2FF", count: 3)

        case .rocket:
            let speed = 560.0 + (inCar ? max(0, currentVehicle?.speed ?? 0) * 0.35 : 0)
            projectiles.append(Projectile(kind: .rocket, pos: origin, vel: fwd * speed, heightZ: 10, velZ: 0, life: 1.45, fromPlayer: true, colorHex: "#FF5E9C"))
            audio.play(.rocketLaunch)
            screenShake = max(screenShake, 3.5)
            spawnBurst(at: origin, colorHex: "#FFB45E", count: 6)

        case .grenade:
            let speed = 340.0 + (inCar ? max(0, currentVehicle?.speed ?? 0) * 0.55 : 0)
            projectiles.append(Projectile(kind: .grenade, pos: origin, vel: fwd * speed, heightZ: 14, velZ: 165, life: 1.15, fromPlayer: true, colorHex: "#FFB45E"))
            audio.play(.carDoor)
        }
    }

    private func updateProjectiles(dt: Double) {
        for idx in projectiles.indices.reversed() {
            var pr = projectiles[idx]
            pr.life -= dt

            if pr.kind == .grenade {
                pr.pos = pr.pos + pr.vel * dt
                pr.vel = pr.vel * max(0, 1.0 - 1.2 * dt)
                pr.heightZ += pr.velZ * dt
                pr.velZ -= 420.0 * dt
                if pr.heightZ < 0 {
                    pr.heightZ = 0
                    pr.velZ = abs(pr.velZ) * 0.45
                    pr.vel = pr.vel * 0.72
                }
                if world.collidesWithBuilding(pos: pr.pos, radius: 6) != nil {
                    pr.vel = pr.vel * -0.5
                }
                if pr.life <= 0 {
                    triggerExplosion(at: pr.pos, radius: 138, damage: 115, fromPlayer: pr.fromPlayer)
                    projectiles.remove(at: idx)
                    continue
                }
                projectiles[idx] = pr
                continue
            }

            // Blaster & Rocket straight flight
            pr.pos = pr.pos + pr.vel * dt
            if pr.kind == .rocket {
                particles.append(Particle(pos: pr.pos, vel: Vec2(x: Double.random(in: -20...20), y: Double.random(in: -20...20)), colorHex: Bool.random() ? "#FFB45E" : "#E6F4FA", size: 5.5, life: 0.28, maxLife: 0.28))
            }

            // Building hit
            if world.collidesWithBuilding(pos: pr.pos, radius: 6) != nil || pr.pos.x < 70 || pr.pos.x > CityWorld.oceanWaterX || pr.pos.y < 70 || pr.pos.y > CityWorld.height - 70 {
                if pr.kind == .rocket {
                    triggerExplosion(at: pr.pos, radius: 125, damage: 110, fromPlayer: pr.fromPlayer)
                } else {
                    spawnBurst(at: pr.pos, colorHex: "#3FF2FF", count: 5)
                }
                projectiles.remove(at: idx)
                continue
            }

            // Vehicle hit
            var hitSomething = false
            for vIdx in vehicles.indices {
                if pr.fromPlayer && vehicles[vIdx].id == player.vehicleID { continue }
                if vehicles[vIdx].isWrecked { continue }
                if pr.pos.distance(to: vehicles[vIdx].pos) < 28 {
                    hitSomething = true
                    if pr.kind == .rocket {
                        triggerExplosion(at: pr.pos, radius: 128, damage: 120, fromPlayer: pr.fromPlayer)
                    } else {
                        damageVehicle(at: vIdx, amount: 24, impulse: pr.vel.normalized() * 80, byPlayer: pr.fromPlayer)
                        spawnBurst(at: pr.pos, colorHex: "#3FF2FF", count: 6)
                    }
                    break
                }
            }
            if hitSomething {
                projectiles.remove(at: idx)
                continue
            }

            // Street prop hit
            for pIdx in streetProps.indices where streetProps[pIdx].intact {
                if pr.pos.distance(to: streetProps[pIdx].pos) < 18 {
                    smashProp(at: pIdx, impactVel: pr.vel.normalized() * 260)
                    if pr.kind == .rocket {
                        triggerExplosion(at: pr.pos, radius: 120, damage: 100, fromPlayer: pr.fromPlayer)
                    }
                    hitSomething = true
                    break
                }
            }
            if hitSomething || pr.life <= 0 {
                if pr.kind == .rocket && pr.life <= 0 {
                    triggerExplosion(at: pr.pos, radius: 115, damage: 90, fromPlayer: pr.fromPlayer)
                }
                projectiles.remove(at: idx)
                continue
            }

            projectiles[idx] = pr
        }
    }

    func triggerExplosion(at pos: Vec2, radius: Double, damage: Double, fromPlayer: Bool) {
        explosions.append(ExplosionRing(pos: pos, radius: 14, maxRadius: radius, life: 0.44, maxLife: 0.44, colorHex: "#FFB45E"))
        explosions.append(ExplosionRing(pos: pos, radius: 8, maxRadius: radius * 0.72, life: 0.34, maxLife: 0.34, colorHex: "#FF5E9C"))
        screenShake = max(screenShake, 14.0)
        audio.play(.explosion)

        spawnBurst(at: pos, colorHex: "#FFB45E", count: 22)
        spawnBurst(at: pos, colorHex: "#FF5E9C", count: 16)
        spawnBurst(at: pos, colorHex: "#FFFFFF", count: 10)

        // Blast vehicles in radius (chain reactions!)
        for vIdx in vehicles.indices {
            let delta = vehicles[vIdx].pos - pos
            let d = delta.length
            if d < radius && !vehicles[vIdx].isWrecked {
                let falloff = 1.0 - (d / radius)
                let push = delta.normalized() * (340.0 * falloff)
                let dmg = damage * max(0.3, falloff)
                // Gently reduce self-splash when firing close range
                let applied = (vehicles[vIdx].id == player.vehicleID) ? dmg * 0.35 : dmg
                damageVehicle(at: vIdx, amount: applied, impulse: push, byPlayer: fromPlayer)
            }
        }

        // Blast player if on foot nearby
        if player.vehicleID == nil {
            let d = player.pos.distance(to: pos)
            if d < radius * 0.8 {
                let dmg = (1.0 - d / (radius * 0.8)) * 45.0
                player.health = max(0, player.health - dmg)
                if player.health <= 0 {
                    triggerWasted()
                }
            }
        }

        // Blast all nearby street props
        for pIdx in streetProps.indices where streetProps[pIdx].intact {
            let delta = streetProps[pIdx].pos - pos
            if delta.length < radius {
                smashProp(at: pIdx, impactVel: delta.normalized() * 340)
            }
        }

        // Scare pedestrians
        for pedIdx in pedestrians.indices {
            let delta = pedestrians[pedIdx].pos - pos
            if delta.length < radius * 2.2 {
                pedestrians[pedIdx].angle = atan2(delta.y, delta.x)
                pedestrians[pedIdx].fleeTimer = 3.0
            }
        }
    }

    private func damageVehicle(at idx: Int, amount: Double, impulse: Vec2, byPlayer: Bool) {
        guard vehicles.indices.contains(idx), !vehicles[idx].isWrecked else { return }
        vehicles[idx].health = max(0, vehicles[idx].health - amount)
        vehicles[idx].vel = vehicles[idx].vel + impulse
        let isPlayerCar = vehicles[idx].id == player.vehicleID

        if vehicles[idx].health <= 0 {
            detonateVehicle(at: idx, byPlayer: byPlayer)
        } else if vehicles[idx].health <= 28 && !vehicles[idx].isBurning {
            igniteVehicle(&vehicles[idx], isPlayerCar: isPlayerCar)
        }
    }

    private func igniteVehicle(_ v: inout Vehicle, isPlayerCar: Bool) {
        v.isBurning = true
        v.burnTimer = 2.1
        if isPlayerCar {
            showBanner(title: "ENGINE ON FIRE!", subtitle: "BAIL OUT NOW [F] BEFORE IT BLOWS!", accentHex: "#FF5A64", duration: 2.2)
        }
    }

    private func detonateVehicle(at idx: Int, byPlayer: Bool) {
        guard vehicles.indices.contains(idx), !vehicles[idx].isWrecked else { return }
        let wasPlayerCar = vehicles[idx].id == player.vehicleID
        let wasPolice = vehicles[idx].kind.isLawEnforcement || vehicles[idx].isPoliceAI
        let pos = vehicles[idx].pos

        vehicles[idx].isWrecked = true
        vehicles[idx].isBurning = false
        vehicles[idx].isPoliceAI = false
        vehicles[idx].isTrafficAI = false
        vehicles[idx].colorHex = "#242830"
        vehicles[idx].speed = 0
        vehicles[idx].vel = .zero
        vehicles[idx].wreckTimer = 10.0

        triggerExplosion(at: pos, radius: 132, damage: 95, fromPlayer: byPlayer)

        if wasPlayerCar {
            player.vehicleID = nil
            player.health = 0
            triggerWasted()
            return
        }

        if byPlayer {
            let baseCash = wasPolice ? 250 : 140
            let earned = awardChaosBonus(baseCash: baseCash)
            addWantedHeat(wasPolice ? 120 : 65, reason: wasPolice ? "VCPD TAKEDOWN!" : nil)
            showBanner(
                title: wasPolice ? "VCPD WRECKED! ×\(player.comboMultiplier)" : "CAR BOOM! ×\(player.comboMultiplier)",
                subtitle: "+$\(earned) CHAOS BONUS",
                accentHex: "#FF5E9C",
                duration: 2.0
            )
            recordChaosMissionProgress(points: 2)
        }
    }

    private func updateBurningAndWreckedVehicles(dt: Double) {
        for idx in vehicles.indices.reversed() {
            if vehicles[idx].isBurning && !vehicles[idx].isWrecked {
                vehicles[idx].burnTimer -= dt
                if Int(worldTime * 35) % 2 == 0 {
                    particles.append(
                        Particle(
                            pos: vehicles[idx].pos + Vec2(x: Double.random(in: -10...10), y: Double.random(in: -10...10)),
                            vel: Vec2(x: Double.random(in: -24...24), y: Double.random(in: -45 ... -12)),
                            colorHex: Bool.random() ? "#FFB45E" : "#FF5A64",
                            size: Double.random(in: 6...11),
                            life: 0.42,
                            maxLife: 0.42
                        )
                    )
                }
                if vehicles[idx].burnTimer <= 0 {
                    detonateVehicle(at: idx, byPlayer: true)
                }
            } else if vehicles[idx].isWrecked {
                vehicles[idx].wreckTimer -= dt
                if vehicles[idx].wreckTimer <= 0 {
                    vehicles.remove(at: idx)
                }
            }
        }
    }

    private func updateExplosions(dt: Double) {
        for idx in explosions.indices.reversed() {
            explosions[idx].life -= dt
            let progress = 1.0 - max(0, explosions[idx].life / max(0.01, explosions[idx].maxLife))
            explosions[idx].radius = 12.0 + (explosions[idx].maxRadius - 12.0) * sqrt(progress)
            if explosions[idx].life <= 0 {
                explosions.remove(at: idx)
            }
        }
    }

    // MARK: - Destructible Street Props (Hydrants, Lamps, Umbrellas, Crates)

    private func smashProp(at idx: Int, impactVel: Vec2) {
        guard streetProps.indices.contains(idx), streetProps[idx].intact else { return }
        streetProps[idx].intact = false
        streetProps[idx].vel = impactVel * 1.1 + Vec2(x: Double.random(in: -40...40), y: Double.random(in: -40...40))
        streetProps[idx].spin = Double.random(in: -11...11)

        let prop = streetProps[idx]
        switch prop.kind {
        case .hydrant:
            streetProps[idx].sprayTimer = 9.0
            audio.play(.hydrantBurst)
            spawnBurst(at: prop.pos, colorHex: "#3FF2FF", count: 16)
            let earned = awardChaosBonus(baseCash: 55)
            showBanner(title: "HYDRANT GEYSER! ×\(player.comboMultiplier)", subtitle: "+$\(earned)", accentHex: "#3FF2FF", duration: 1.5)
        case .streetLamp:
            audio.play(.crash)
            spawnBurst(at: prop.pos, colorHex: "#FFB45E", count: 14)
            _ = awardChaosBonus(baseCash: 60)
        case .umbrella:
            audio.play(.carDoor)
            spawnBurst(at: prop.pos, colorHex: prop.colorHex, count: 10)
            _ = awardChaosBonus(baseCash: 40)
        case .neonCrate:
            audio.play(.speedTrap)
            spawnBurst(at: prop.pos, colorHex: "#FFB45E", count: 16)
            let earned = awardChaosBonus(baseCash: 100)
            showBanner(title: "STASH CRATE! +$\(earned)", subtitle: "COMBO ×\(player.comboMultiplier)", accentHex: "#FFB45E", duration: 1.5)
        }
        screenShake = max(screenShake, 3.0)
        recordChaosMissionProgress(points: 1)
    }

    private func updateStreetProps(dt: Double) {
        let playerVeh = currentVehicle
        for idx in streetProps.indices {
            var prop = streetProps[idx]

            // Hydrant geyser fountain particles!
            if !prop.intact && prop.kind == .hydrant && prop.sprayTimer > 0 {
                prop.sprayTimer -= dt
                if Int(worldTime * 60) % 2 == 0 {
                    particles.append(
                        Particle(
                            pos: prop.pos,
                            vel: Vec2(x: Double.random(in: -55...55), y: Double.random(in: -90...30)),
                            colorHex: Bool.random() ? "#3FF2FF" : "#FFFFFF",
                            size: Double.random(in: 4.5...8.5),
                            life: 0.45,
                            maxLife: 0.45
                        )
                    )
                }
            }

            if prop.intact {
                // Check player car collision
                if let v = playerVeh, v.heightZ < 16 {
                    let hitR: Double = prop.kind == .umbrella ? 28 : 22
                    if v.pos.distance(to: prop.pos) < hitR && abs(v.speed) > 45 {
                        smashProp(at: idx, impactVel: v.vel)
                        continue
                    }
                }
            } else if prop.vel.lengthSquared > 4.0 {
                prop.pos = prop.pos + prop.vel * dt
                prop.vel = prop.vel * max(0, 1.0 - 4.2 * dt)
                prop.angle += prop.spin * dt
                prop.spin *= max(0, 1.0 - 3.5 * dt)
            }

            streetProps[idx] = prop
        }
    }

    private func awardChaosBonus(baseCash: Int) -> Int {
        player.chaosCount += 1
        player.comboMultiplier = min(8, player.comboMultiplier + 1)
        player.comboTimer = 5.5
        let earned = baseCash * player.comboMultiplier
        player.cash += earned
        player.score += earned
        persistSave()
        return earned
    }

    private func recordChaosMissionProgress(points: Int) {
        if activeMission?.kind == .chaosRampage {
            activeMission?.progressCount += points
            if (activeMission?.progressCount ?? 0) >= (activeMission?.requiredCount ?? 8) {
                completeActiveMission()
            }
        }
    }

    private func updatePickups(dt: Double) {
        for idx in pickups.indices {
            if pickups[idx].collectedForever { continue }
            if pickups[idx].respawnTimer > 0 {
                pickups[idx].respawnTimer = max(0, pickups[idx].respawnTimer - dt)
                continue
            }
            if player.pos.distance(to: pickups[idx].pos) < 48 {
                let p = pickups[idx]
                audio.play(.pickup)
                spawnBurst(at: p.pos, colorHex: p.accentHex, count: 16)
                switch p.kind {
                case .cash:
                    let earned = 250 * player.comboMultiplier
                    player.cash += earned
                    player.score += earned
                    pickups[idx].respawnTimer = 22.0
                    showBanner(title: "CASH STASH! +$\(earned)", subtitle: "VICE COAST STREET BONUS", accentHex: "#2FD38F", duration: 1.6)
                case .nitro:
                    player.nitro = 100
                    pickups[idx].respawnTimer = 18.0
                    showBanner(title: "FULL N2O TURBO!", subtitle: "HOLD SHIFT TO BLAST OFF", accentHex: "#3FF2FF", duration: 1.6)
                case .repair:
                    player.health = 100
                    if let vid = player.vehicleID, let vIdx = vehicles.firstIndex(where: { $0.id == vid }) {
                        vehicles[vIdx].health = vehicles[vIdx].kind.baseHealth
                        vehicles[vIdx].isBurning = false
                    }
                    pickups[idx].respawnTimer = 24.0
                    showBanner(title: "INSTANT REPAIR!", subtitle: "CHASSIS & HEALTH 100%", accentHex: "#FF5E9C", duration: 1.6)
                case .astraTrophy:
                    pickups[idx].collectedForever = true
                    player.trophiesFound += 1
                    player.cash += 1000
                    player.score += 1200
                    player.nitro = 100
                    showBanner(title: "ATELIER ASTRA TROPHY \(player.trophiesFound)/8!", subtitle: "+$1,000 HIDDEN PACKAGE FOUND", accentHex: "#FFB45E", duration: 2.6)
                }
                persistSave()
            }
        }
    }

    func cyclePlayerCar() {
        let allKinds = VehicleKind.allCases
        let currentKind = currentVehicle?.kind
        let nextIdx: Int
        if let cur = currentKind, let idx = allKinds.firstIndex(of: cur) {
            nextIdx = (idx + 1) % allKinds.count
        } else {
            nextIdx = 0
        }
        let nextKind = allKinds[nextIdx]
        let pos = player.pos
        let ang = player.angle
        let vel = currentVehicle?.vel ?? .zero
        let spd = currentVehicle?.speed ?? 0

        if let vid = player.vehicleID, let oldIdx = vehicles.firstIndex(where: { $0.id == vid }) {
            vehicles.remove(at: oldIdx)
        }

        var ride = Vehicle(
            id: UUID(),
            kind: nextKind,
            pos: pos,
            vel: vel,
            angle: ang,
            speed: spd,
            colorHex: nextKind.defaultColorHex,
            health: nextKind.baseHealth,
            isPlayerOwned: true
        )
        ride.health = nextKind.baseHealth
        vehicles.append(ride)
        player.vehicleID = ride.id
        player.nitro = 100
        audio.play(.carDoor)
        spawnBurst(at: pos, colorHex: nextKind.defaultColorHex, count: 14)
        showBanner(title: nextKind.displayName, subtitle: "QUICK GARAGE [G] · FULL NITRO", accentHex: nextKind.defaultColorHex, duration: 1.8)
    }

    // MARK: - Enter / Exit / Respawn / Wasted / Busted

    func toggleEnterExitVehicle() {
        if let vid = player.vehicleID, let idx = vehicles.firstIndex(where: { $0.id == vid }) {
            let v = vehicles[idx]
            let side = Vec2(x: -sin(v.angle), y: cos(v.angle)) * -30.0
            var exitPos = v.pos + side
            if world.collidesWithBuilding(pos: exitPos, radius: 10) != nil {
                exitPos = v.pos - side
            }
            player.vehicleID = nil
            player.pos = exitPos
            vehicles[idx].isPlayerOwned = false
            vehicles[idx].nitroActive = false
            vehicles[idx].vel = vehicles[idx].vel * 0.35
            vehicles[idx].speed *= 0.35
            audio.play(.carDoor)
        } else {
            var bestIdx: Int?
            var bestDist = 74.0
            for (idx, v) in vehicles.enumerated() where !v.isWrecked {
                let d = v.pos.distance(to: player.pos)
                if d < bestDist {
                    bestDist = d
                    bestIdx = idx
                }
            }
            if let idx = bestIdx {
                let wasLaw = vehicles[idx].kind.isLawEnforcement
                let wasTraffic = vehicles[idx].isTrafficAI
                vehicles[idx].isTrafficAI = false
                vehicles[idx].isPoliceAI = false
                vehicles[idx].isPlayerOwned = true
                player.vehicleID = vehicles[idx].id
                player.pos = vehicles[idx].pos
                audio.play(.carDoor)
                showBanner(title: vehicles[idx].kind.displayName, subtitle: "\(radioStation.label) TUNED", accentHex: vehicles[idx].colorHex, duration: 1.8)
                if wasLaw {
                    addWantedHeat(130, reason: "HIJACKED VCPD UNIT!")
                } else if wasTraffic {
                    addWantedHeat(45, reason: nil)
                }
            }
        }
    }

    func respawnPlayerCar() {
        var fresh = Vehicle(
            id: UUID(),
            kind: .palmSpider,
            pos: CityWorld.playerSpawnPos,
            angle: CityWorld.playerSpawnAngle,
            colorHex: "#3FF2FF",
            health: 100,
            isPlayerOwned: true
        )
        fresh.health = 100
        vehicles.append(fresh)
        player.vehicleID = fresh.id
        player.pos = fresh.pos
        player.angle = fresh.angle
        cameraYaw = fresh.angle
        player.health = 100
        player.nitro = 100
        bustedProgress = 0
        showBanner(title: "FRESH CONVERTIBLE", subtitle: "BACK AT GRÜNER MARKT · FULL NITRO", accentHex: "#3FF2FF", duration: 2.0)
    }

    private func triggerWasted() {
        guard screenState == .playing else { return }
        screenState = .wasted
        audio.play(.wasted)
        persistSave()
    }

    private func triggerBusted() {
        guard screenState == .playing else { return }
        screenState = .busted
        audio.play(.wasted)
        persistSave()
    }

    // MARK: - AI Traffic, Police Escalation & Chopper

    private func updateTraffic(dt: Double) {
        for idx in vehicles.indices {
            if vehicles[idx].isPlayerOwned || !vehicles[idx].isTrafficAI || vehicles[idx].isWrecked { continue }
            var v = vehicles[idx]
            if v.aiTurnCooldown > 0 { v.aiTurnCooldown -= dt }

            let fwd = Vec2(x: cos(v.angle), y: sin(v.angle))
            var targetSpd = v.aiTargetSpeed
            let probe = v.pos + fwd * 68.0
            for other in vehicles where other.id != v.id {
                if other.pos.distance(to: probe) < 42 {
                    targetSpd = 0
                    break
                }
            }

            v.speed += (targetSpd - v.speed) * min(1.0, 3.5 * dt)
            v.vel = fwd * v.speed
            var next = v.pos + v.vel * dt

            if v.aiTurnCooldown <= 0 {
                for rx in CityWorld.verticalRoadXs {
                    for ry in CityWorld.horizontalRoadYs {
                        if abs(next.x - rx) < 16 && abs(next.y - ry) < 16 {
                            if Int.random(in: 0..<4) == 0 {
                                let turnDir: Double = Bool.random() ? (.pi / 2) : (-.pi / 2)
                                v.angle += turnDir
                                v.aiTurnCooldown = 2.4
                            } else {
                                v.aiTurnCooldown = 1.4
                            }
                        }
                    }
                }
            }

            if next.x < 400 { v.angle = 0; next.x = 420 }
            if next.x > CityWorld.width - 400 { v.angle = .pi; next.x = CityWorld.width - 420 }
            if next.y < 400 { v.angle = .pi / 2; next.y = 420 }
            if next.y > CityWorld.height - 400 { v.angle = -.pi / 2; next.y = CityWorld.height - 420 }

            if world.collidesWithBuilding(pos: next, radius: 17) != nil {
                v.angle += .pi
                v.aiTurnCooldown = 1.5
            } else {
                v.pos = next
            }
            vehicles[idx] = v
        }
    }

    private func updatePoliceAI(dt: Double) {
        let wanted = player.wantedLevel

        // Escalate units by Wanted Stars: ★1-2 Cruiser, ★3 Interceptor, ★4-5 SWAT Enforcer + Chopper!
        let activeCops = vehicles.filter { $0.isPoliceAI && !$0.isWrecked }.count
        let desiredCops = min(5, wanted + (wanted >= 3 ? 1 : 0))
        if wanted > 0 && activeCops < desiredCops {
            policeSpawnTimer -= dt
            if policeSpawnTimer <= 0 {
                policeSpawnTimer = 3.2
                let spawnCandidates: [Vec2] = [
                    CityWorld.fromMeters(185, -285), CityWorld.fromMeters(-270, 82),
                    CityWorld.fromMeters(-255, -245), CityWorld.fromMeters(145, 420),
                    CityWorld.fromMeters(380, -4)
                ]
                let pick = spawnCandidates.max(by: { $0.distance(to: player.pos) < $1.distance(to: player.pos) }) ?? Vec2(x: 820, y: 240)
                let ang = atan2(player.pos.y - pick.y, player.pos.x - pick.x)

                let unitKind: VehicleKind
                if wanted >= 4 && activeCops % 2 == 1 {
                    unitKind = .swat
                } else if wanted >= 3 {
                    unitKind = .interceptor
                } else {
                    unitKind = .police
                }

                var cop = Vehicle(
                    id: UUID(),
                    kind: unitKind,
                    pos: pick,
                    angle: ang,
                    colorHex: unitKind.defaultColorHex,
                    health: unitKind.baseHealth,
                    isPoliceAI: true
                )
                cop.speed = 210
                vehicles.append(cop)
            }
        }

        var pinnedByCop = false
        for idx in vehicles.indices {
            guard vehicles[idx].isPoliceAI && !vehicles[idx].isWrecked else { continue }
            var v = vehicles[idx]
            v.sirenPhase += dt * 9.5

            if wanted == 0 {
                v.isPoliceAI = false
                v.isTrafficAI = true
                v.aiTargetSpeed = 135
                vehicles[idx] = v
                continue
            }

            let toPlayer = player.pos - v.pos
            let dist = toPlayer.length
            if dist < 52 && currentSpeedMPH < 16 {
                pinnedByCop = true
            }

            let desiredAngle = atan2(toPlayer.y, toPlayer.x)
            var diff = desiredAngle - v.angle
            while diff > .pi { diff -= 2 * .pi }
            while diff < -.pi { diff += 2 * .pi }

            v.angle += max(-v.kind.turnRate * dt, min(v.kind.turnRate * dt, diff * 3.1 * dt))
            let chaseMax = min(v.kind.maxSpeed * 0.92, 295.0 + Double(wanted) * 44.0)
            v.speed = min(chaseMax, v.speed + 275.0 * dt)
            v.vel = Vec2(x: cos(v.angle), y: sin(v.angle)) * v.speed

            let next = v.pos + v.vel * dt
            if world.collidesWithBuilding(pos: next, radius: 18) != nil {
                v.angle += (diff >= 0 ? 1.15 : -1.15) * dt * 2.6
                v.speed *= 0.72
            } else {
                v.pos = Vec2(
                    x: max(260, min(CityWorld.width - 260, next.x)),
                    y: max(260, min(CityWorld.height - 260, next.y))
                )
            }
            vehicles[idx] = v
        }

        // Busted buildup if cops pin you down!
        if wanted > 0 && pinnedByCop {
            bustedProgress = min(1.0, bustedProgress + dt * 0.38)
            if bustedProgress >= 1.0 {
                triggerBusted()
            }
        } else {
            bustedProgress = max(0.0, bustedProgress - dt * 0.55)
        }
    }

    private func updateChopper(dt: Double) {
        let shouldActive = player.wantedLevel >= 4
        if shouldActive && !chopper.active {
            chopper.active = true
            chopper.pos = player.pos + Vec2(x: -420, y: -320)
            showBanner(title: "VCPD CHOPPER INBOUND!", subtitle: "★\(player.wantedLevel) AIR SUPPORT · SEARCHLIGHT LOCKED", accentHex: "#FF5E9C", duration: 2.6)
        } else if !shouldActive {
            chopper.active = false
            return
        }

        chopper.rotorAngle += dt * 24.0
        // Orbit gracefully around the player from above
        let orbitOffset = Vec2(x: cos(worldTime * 0.75) * 165.0, y: sin(worldTime * 0.75) * 135.0)
        let desired = player.pos + orbitOffset
        let delta = desired - chopper.pos
        chopper.pos = chopper.pos + delta * min(1.0, 2.2 * dt)
        chopper.angle = atan2(player.pos.y - chopper.pos.y, player.pos.x - chopper.pos.x)
        // Smooth spotlight tracking
        let spotTarget = player.pos + Vec2(x: sin(worldTime * 2.1) * 28.0, y: cos(worldTime * 1.9) * 28.0)
        chopper.spotlightPos = chopper.spotlightPos + (spotTarget - chopper.spotlightPos) * min(1.0, 4.5 * dt)
    }

    private func resolveVehicleCollisions() {
        guard let pIdx = vehicles.firstIndex(where: { $0.id == player.vehicleID }) else { return }
        if vehicles[pIdx].heightZ > 18 { return }

        for oIdx in vehicles.indices where oIdx != pIdx {
            let delta = vehicles[pIdx].pos - vehicles[oIdx].pos
            let dist = delta.length
            let minDist = 20.0
            if dist > 0.01 && dist < minDist {
                let push = delta.normalized() * ((minDist - dist) * 0.65)
                vehicles[pIdx].pos = vehicles[pIdx].pos + push
                if !vehicles[oIdx].isWrecked {
                    vehicles[oIdx].pos = vehicles[oIdx].pos - push
                }

                let relSpd = (vehicles[pIdx].vel - vehicles[oIdx].vel).length
                if relSpd > 110 {
                    let nitroRam = vehicles[pIdx].nitroActive
                    vehicles[pIdx].vel = vehicles[pIdx].vel * (nitroRam ? 0.86 : 0.72)
                    screenShake = max(screenShake, min(11, relSpd * 0.022))
                    audio.play(.crash)
                    spawnBurst(at: (vehicles[pIdx].pos + vehicles[oIdx].pos) * 0.5, colorHex: "#FFD15C", count: 9)

                    // Ramming deals heavy damage to enemy/traffic car (especially with Nitro!)
                    let ramDmg = relSpd * (nitroRam ? 0.19 : 0.10)
                    damageVehicle(at: oIdx, amount: ramDmg, impulse: delta.normalized() * (nitroRam ? -260 : -150), byPlayer: true)

                    // Player car takes mild damage (less while boosting)
                    let selfDmg = relSpd * (nitroRam ? 0.012 : 0.024)
                    vehicles[pIdx].health = max(0, vehicles[pIdx].health - selfDmg)
                    if vehicles[pIdx].health <= 25 && !vehicles[pIdx].isBurning {
                        igniteVehicle(&vehicles[pIdx], isPlayerCar: true)
                    }

                    if vehicles[oIdx].kind.isLawEnforcement || vehicles[oIdx].isPoliceAI {
                        addWantedHeat(80, reason: "RAMMED VCPD!")
                    }
                }
            }
        }
    }

    private func updatePedestrians(dt: Double) {
        for idx in pedestrians.indices {
            var p = pedestrians[idx]
            let distToPlayer = p.pos.distance(to: player.pos)
            if distToPlayer < 95 && (currentSpeedMPH > 18 || player.fireCooldown > 0) {
                let away = (p.pos - player.pos).normalized()
                p.angle = atan2(away.y, away.x)
                p.fleeTimer = 2.0
            }
            let spd = p.fleeTimer > 0 ? p.walkSpeed * 2.5 : p.walkSpeed
            if p.fleeTimer > 0 { p.fleeTimer -= dt }
            let next = p.pos + Vec2(x: cos(p.angle), y: sin(p.angle)) * (spd * dt)
            if next.x < 180 || next.x > CityWorld.oceanWaterX - 30 || next.y < 180 || next.y > CityWorld.height - 180
                || world.collidesWithBuilding(pos: next, radius: 9) != nil {
                p.angle += .pi * 0.75
            } else {
                p.pos = next
            }
            p.stridePhase += dt * (p.fleeTimer > 0 ? 15 : 6.5)
            pedestrians[idx] = p
        }
    }

    // MARK: - Speed Traps, Stunt Ramps & Pay 'n' Spray

    private func updateCityFeatures(dt: Double) {
        guard let vid = player.vehicleID, let vIdx = vehicles.firstIndex(where: { $0.id == vid }) else { return }
        let v = vehicles[vIdx]
        let mph = currentSpeedMPH

        // 1. Speed Traps
        for i in speedTraps.indices {
            if speedTraps[i].cooldown > 0 {
                speedTraps[i].cooldown = max(0, speedTraps[i].cooldown - dt)
                continue
            }
            if v.pos.distance(to: speedTraps[i].pos) < 58 && mph >= speedTraps[i].targetMPH {
                speedTraps[i].cooldown = 12.0
                let earned = awardChaosBonus(baseCash: 350)
                player.speedTrapsBeaten += 1
                speedFlashAlpha = 0.65
                audio.play(.speedTrap)
                spawnBurst(at: v.pos, colorHex: "#3FF2FF", count: 16)
                showBanner(title: "SPEED TRAP · \(mph) MPH!", subtitle: "\(speedTraps[i].name)  +$\(earned)", accentHex: "#3FF2FF", duration: 2.6)
                addWantedHeat(75, reason: nil)

                if activeMission?.kind == .speedBlitz {
                    activeMission?.progressCount += 1
                    if (activeMission?.progressCount ?? 0) >= (activeMission?.requiredCount ?? 2) {
                        completeActiveMission()
                    }
                }
            }
        }

        // 2. Stunt Ramps
        for i in stuntRamps.indices {
            if stuntRamps[i].cooldown > 0 {
                stuntRamps[i].cooldown = max(0, stuntRamps[i].cooldown - dt)
                continue
            }
            if stuntRamps[i].rect.contains(CGPoint(x: v.pos.x, y: v.pos.y)) && v.heightZ <= 1.0 && mph >= 65 {
                stuntRamps[i].cooldown = 5.0
                vehicles[vIdx].velZ = min(245, 125 + Double(mph) * 0.95)
                let earned = awardChaosBonus(baseCash: 400)
                player.stuntsLanded += 1
                player.nitro = min(100, player.nitro + 35)
                audio.play(.stuntJump)
                spawnBurst(at: v.pos, colorHex: "#FFB45E", count: 18)
                showBanner(title: "INSANE STUNT JUMP!", subtitle: "\(stuntRamps[i].name)  +$\(earned) · +NITRO", accentHex: "#FFB45E", duration: 2.6)

                if activeMission?.kind == .stuntRun {
                    completeActiveMission()
                }
            }
        }

        // 3. Pay 'n' Spray Garage
        if sprayCooldown <= 0 && CityWorld.sprayShopRect.contains(CGPoint(x: v.pos.x, y: v.pos.y)) && mph < 65 {
            sprayCooldown = 8.0
            let pastels = ["#3FF2FF", "#FF5E9C", "#FFB45E", "#A78BFA", "#7CF5D4", "#FFD15C"]
            let freshColor = pastels.filter { $0 != v.colorHex }.randomElement() ?? "#3FF2FF"
            vehicles[vIdx].colorHex = freshColor
            vehicles[vIdx].health = vehicles[vIdx].kind.baseHealth
            vehicles[vIdx].isBurning = false
            player.health = 100
            player.nitro = 100
            let hadWanted = player.wantedLevel > 0
            player.wantedLevel = 0
            player.wantedHeat = 0
            bustedProgress = 0
            if player.cash >= 250 { player.cash -= 250 }
            audio.play(.missionSuccess)
            spawnBurst(at: v.pos, colorHex: freshColor, count: 24)
            showBanner(
                title: "PAY 'N' SPRAY COMPLETE",
                subtitle: hadWanted ? "FRESH COAT · WANTED STARS CLEARED · FULL NITRO" : "FRESH 80s RESPRAY, REPAIR & NITRO",
                accentHex: freshColor,
                duration: 2.6
            )
        }
    }

    // MARK: - Mission System (6 Rotating Sandbox Jobs)

    private func assignNextMission() {
        let idx = missionIndex % 6
        missionIndex += 1
        switch idx {
        case 0:
            activeMission = ActiveMission(
                kind: .heistEscape,
                title: "DOMBERG VAULT HEIST",
                objective: "Grab the briefcase at Bamberger Dom, then escape to Concordia",
                targetPos: CityWorld.fromMeters(-275, 82),
                rewardCash: 1200,
                timeRemaining: 85,
                stage: 0,
                secondaryTarget: CityWorld.fromMeters(118, 520)
            )
        case 1:
            activeMission = ActiveMission(
                kind: .vipTaxi,
                title: "SCHLENKERLA EXPRESS",
                objective: "Pick up the VIP keg at Schlenkerla → rush down Grüner Markt to Maxplatz",
                targetPos: CityWorld.fromMeters(-132, -8),
                rewardCash: 950,
                timeRemaining: 75,
                stage: 0,
                secondaryTarget: CityWorld.fromMeters(185, -288)
            )
        case 2:
            activeMission = ActiveMission(
                kind: .chaosRampage,
                title: "LANGE STRASSE RAMPAGE",
                objective: "Smash props or blast cars (J) along Lange Straße for 8 chaos points!",
                targetPos: CityWorld.fromMeters(255, -56),
                rewardCash: 1400,
                timeRemaining: 75,
                stage: 0,
                secondaryTarget: nil,
                progressCount: 0,
                requiredCount: 8
            )
        case 3:
            activeMission = ActiveMission(
                kind: .speedBlitz,
                title: "ALTSTADT SPEED BLITZ",
                objective: "Blast through 2 Bamberg Speed Traps at 95+ MPH",
                targetPos: CityWorld.fromMeters(255, -56),
                rewardCash: 1050,
                timeRemaining: 80,
                stage: 0,
                secondaryTarget: nil,
                progressCount: 0,
                requiredCount: 2
            )
        case 4:
            activeMission = ActiveMission(
                kind: .stuntRun,
                title: "REGNITZ RIVER JUMP",
                objective: "Launch off any Bamberg Stunt Ramp at 65+ MPH",
                targetPos: CityWorld.fromMeters(24, -48),
                rewardCash: 900,
                timeRemaining: 65,
                stage: 0,
                secondaryTarget: nil
            )
        default:
            activeMission = ActiveMission(
                kind: .hotDelivery,
                title: "ROSENGARTEN CASSETTE",
                objective: "Deliver the synth master tape up to Rosengarten Pavilion",
                targetPos: CityWorld.fromMeters(-358, -66),
                rewardCash: 1000,
                timeRemaining: 75,
                stage: 0,
                secondaryTarget: nil
            )
        }
    }

    private func updateMission(dt: Double) {
        guard var m = activeMission else { return }
        m.timeRemaining -= dt
        if m.timeRemaining <= 0 {
            showBanner(title: "JOB EXPIRED", subtitle: "NEW PAYPHONE CALL INCOMING", accentHex: "#FF5A64", duration: 2.2)
            assignNextMission()
            return
        }

        if m.kind != .speedBlitz && m.kind != .stuntRun && m.kind != .chaosRampage {
            if player.pos.distance(to: m.targetPos) < 62 {
                if m.stage == 0, let drop = m.secondaryTarget {
                    m.stage = 1
                    let isHeist = m.kind == .heistEscape
                    let nextObj = isHeist ? "2-STAR HEAT! Escape to Ocean Pier drop zone!" : "VIP aboard! Race to Atelier Club!"
                    activeMission = ActiveMission(
                        kind: m.kind,
                        title: m.title,
                        objective: nextObj,
                        targetPos: drop,
                        rewardCash: m.rewardCash,
                        timeRemaining: max(45, m.timeRemaining + 20),
                        stage: 1,
                        secondaryTarget: nil
                    )
                    audio.play(.speedTrap)
                    spawnBurst(at: player.pos, colorHex: "#3FF2FF", count: 16)
                    if isHeist {
                        addWantedHeat(185, reason: "ALARM TRIPPED — ESCAPE!")
                    } else {
                        showBanner(title: "VIP PICKED UP!", subtitle: "STEP ON IT TO ATELIER CLUB", accentHex: "#FFB45E", duration: 2.4)
                    }
                    return
                } else {
                    completeActiveMission()
                    return
                }
            }
        }

        activeMission = m
    }

    private func completeActiveMission() {
        guard let m = activeMission else { return }
        let timeBonus = Int(max(0, m.timeRemaining) * 6)
        let totalReward = m.rewardCash + timeBonus
        player.cash += totalReward
        player.score += totalReward
        player.missionsCompleted += 1
        player.nitro = 100
        audio.play(.missionSuccess)
        spawnBurst(at: player.pos, colorHex: "#2FD38F", count: 28)
        showBanner(title: "MISSION PASSED! +$\(totalReward)", subtitle: "\(m.title) · NEXT JOB ON RADAR", accentHex: "#2FD38F", duration: 3.2)
        persistSave()
        assignNextMission()
    }

    // MARK: - Wanted Level & Cooldown

    private func addWantedHeat(_ delta: Double, reason: String?) {
        let oldLevel = player.wantedLevel
        player.wantedHeat = min(500, player.wantedHeat + delta)
        player.wantedLevel = min(5, max(player.wantedLevel, Int((player.wantedHeat / 95.0).rounded(.up))))
        player.wantedCooldown = 14.0
        if player.wantedLevel > oldLevel {
            audio.play(.wantedStar)
            if let reason {
                showBanner(title: reason, subtitle: "WANTED LEVEL \(player.wantedLevel) ★ · FIND PAY 'N' SPRAY", accentHex: "#FF5E9C", duration: 2.6)
            }
        }
    }

    private func updateWantedSystem(dt: Double) {
        guard player.wantedLevel > 0 else { return }
        let nearestCopDist = vehicles
            .filter { $0.isPoliceAI && !$0.isWrecked }
            .map { $0.pos.distance(to: player.pos) }
            .min() ?? 9999

        if nearestCopDist > 420 {
            player.wantedCooldown -= dt
            if player.wantedCooldown <= 0 {
                player.wantedLevel = max(0, player.wantedLevel - 1)
                player.wantedHeat = Double(player.wantedLevel) * 90.0
                player.wantedCooldown = 11.0
                if player.wantedLevel == 0 {
                    showBanner(title: "ESCAPED THE HEAT!", subtitle: "CLEAN COASTLINE · +$250", accentHex: "#3FF2FF", duration: 2.2)
                    player.cash += 250
                    player.score += 250
                    persistSave()
                }
            }
        } else {
            player.wantedCooldown = min(14.0, player.wantedCooldown + dt * 0.5)
        }
    }

    // MARK: - Camera & Particles

    private func updateCamera(dt: Double) {
        var target = player.pos
        var targetZoom = 1.0
        if let v = currentVehicle {
            target = v.pos + v.vel * (v.nitroActive ? 0.28 : 0.24)
            let speedFrac = min(1.3, abs(v.speed) / v.kind.maxSpeed)
            targetZoom = 1.0 - speedFrac * 0.17

            // Smooth 3D chase camera yaw follows car heading (gentle lag during drifts!)
            let desiredYaw = v.angle
            var diff = desiredYaw - cameraYaw
            while diff > .pi { diff -= 2 * .pi }
            while diff < -.pi { diff += 2 * .pi }
            let yawRate = v.drifting ? 3.2 : 5.4
            cameraYaw += diff * min(1.0, yawRate * dt)
        }
        let smooth = min(1.0, 7.0 * dt)
        cameraPos = cameraPos + (target - cameraPos) * smooth
        cameraZoom += (targetZoom - cameraZoom) * min(1.0, 3.0 * dt)
    }

    private func updateParticles(dt: Double) {
        for idx in particles.indices.reversed() {
            particles[idx].pos = particles[idx].pos + particles[idx].vel * dt
            particles[idx].life -= dt
            if particles[idx].life <= 0 {
                particles.remove(at: idx)
            }
        }
    }

    func spawnBurst(at pos: Vec2, colorHex: String, count: Int) {
        for _ in 0..<count {
            let ang = Double.random(in: 0..<(2 * .pi))
            let spd = Double.random(in: 35...205)
            particles.append(
                Particle(
                    pos: pos,
                    vel: Vec2(x: cos(ang) * spd, y: sin(ang) * spd),
                    colorHex: colorHex,
                    size: Double.random(in: 3.5...8.0),
                    life: Double.random(in: 0.35...0.78),
                    maxLife: 0.78
                )
            )
        }
    }

    func showBanner(title: String, subtitle: String, accentHex: String, duration: Double) {
        banner = FloatingBanner(title: title, subtitle: subtitle, accentHex: accentHex, remaining: duration)
    }

    private func isKeyDown(_ code: UInt16) -> Bool {
        pressedKeys.contains(code)
    }
}
