import AppKit
import Foundation
import Observation
import SwiftUI

enum GameScreenState: Equatable, Sendable {
    case title
    case playing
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

    // Settings
    var soundEnabled: Bool = true {
        didSet { audio.setMasterEnabled(soundEnabled) }
    }
    var radioEnabled: Bool = true {
        didSet { audio.setRadioEnabled(radioEnabled) }
    }
    var crtScanlines: Bool = true

    // Entities
    var player = PlayerState(pos: Vec2(x: 1965, y: 1200))
    var vehicles: [Vehicle] = []
    var pedestrians: [Pedestrian] = []
    var skidMarks: [SkidMark] = []
    var particles: [Particle] = []
    var speedTraps: [SpeedTrap] = []
    var stuntRamps: [StuntRamp] = []
    var activeMission: ActiveMission?
    var banner: FloatingBanner?

    // Camera
    var cameraPos = Vec2(x: 1940, y: 1180)
    var cameraZoom: Double = 1.0
    var screenShake: Double = 0
    var speedFlashAlpha: Double = 0

    // Live Input State (macOS keyCodes)
    private var pressedKeys: Set<UInt16> = []
    private var sprayCooldown: Double = 0
    private var policeSpawnTimer: Double = 0
    private var missionIndex: Int = 0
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
        return Int((abs(v.speed) * 0.28).rounded())
    }

    init() {
        loadSave()
        resetWorldEntities()
        if !CommandLine.arguments.contains("--export-screenshots") {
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
        guard !CommandLine.arguments.contains("--export-screenshots") else { return }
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
        audio.setRadioEnabled(radioEnabled)
        resetWorldEntities()
        screenState = .playing
        showBanner(title: "WELCOME TO VICE COAST", subtitle: "BY ATELIER ASTRA · FOLLOW THE CYAN BEACON", accentHex: "#3FF2FF", duration: 3.4)
    }

    func resetWorldEntities() {
        pressedKeys.removeAll()
        skidMarks.removeAll()
        particles.removeAll()
        speedTraps = world.speedTraps
        stuntRamps = world.stuntRamps
        sprayCooldown = 0
        policeSpawnTimer = 0
        screenShake = 0
        speedFlashAlpha = 0

        let prevHigh = player.highScore
        player = PlayerState(pos: Vec2(x: 1965, y: 1200))
        player.highScore = prevHigh

        // Spawn Player's signature turquoise Palm Spider convertible right on Ocean Drive!
        var starterCar = Vehicle(
            id: UUID(),
            kind: .palmSpider,
            pos: Vec2(x: 1965, y: 1200),
            angle: -.pi / 2,
            colorHex: "#3FF2FF",
            isPlayerOwned: true
        )
        starterCar.speed = 0
        player.vehicleID = starterCar.id

        var spawned: [Vehicle] = [starterCar]

        // Parked exotic cars around iconic landmarks ready to steal!
        let parkedSpecs: [(VehicleKind, Double, Double, Double, String)] = [
            (.cheetah, 1930, 680, -.pi / 2, "#FF5E9C"),
            (.starlightGT, 1345, 720, 0, "#A78BFA"),
            (.muscle, 770, 950, .pi / 2, "#FFB45E"),
            (.viceCab, 1460, 1420, .pi, "#FFD15C"),
            (.cheetah, 395, 1410, 0, "#3FF2FF"),
            (.palmSpider, 1930, 1740, -.pi / 2, "#FF75B5"),
            (.police, 855, 420, .pi / 2, "#F2FAFF")
        ]
        for (kind, x, y, ang, hex) in parkedSpecs {
            spawned.append(Vehicle(id: UUID(), kind: kind, pos: Vec2(x: x, y: y), angle: ang, colorHex: hex))
        }

        // Cruising AI Traffic along avenues
        let trafficKinds: [VehicleKind] = [.viceCab, .palmSpider, .muscle, .cheetah, .starlightGT]
        let trafficColors = ["#FF5E9C", "#FFD15C", "#3FF2FF", "#FFB45E", "#A78BFA", "#7CF5D4", "#FFF5E4"]
        for i in 0..<14 {
            let vertical = i % 2 == 0
            let kind = trafficKinds[i % trafficKinds.count]
            let color = trafficColors[(i * 3) % trafficColors.count]
            if vertical {
                let rx = CityWorld.verticalRoadXs[i % CityWorld.verticalRoadXs.count]
                let dir: Double = (i % 4 < 2) ? .pi / 2 : -.pi / 2
                let laneOffset: Double = dir > 0 ? -24 : 24
                let py = 320.0 + Double((i * 217) % 1500)
                var v = Vehicle(id: UUID(), kind: kind, pos: Vec2(x: rx + laneOffset, y: py), angle: dir, colorHex: color, isTrafficAI: true)
                v.aiTargetSpeed = 120 + Double((i * 19) % 75)
                spawned.append(v)
            } else {
                let ry = CityWorld.horizontalRoadYs[i % CityWorld.horizontalRoadYs.count]
                let dir: Double = (i % 4 < 2) ? 0 : .pi
                let laneOffset: Double = dir == 0 ? 24 : -24
                let px = 340.0 + Double((i * 251) % 1500)
                var v = Vehicle(id: UUID(), kind: kind, pos: Vec2(x: px, y: ry + laneOffset), angle: dir, colorHex: color, isTrafficAI: true)
                v.aiTargetSpeed = 120 + Double((i * 23) % 75)
                spawned.append(v)
            }
        }
        vehicles = spawned

        // Strolling 80s pedestrians on boardwalk, beach & sidewalks
        let shirts = ["#FF5E9C", "#3FF2FF", "#FFD15C", "#FFB45E", "#A78BFA", "#7CF5D4", "#FFFFFF"]
        let hairs = ["#2A1A1F", "#F2C14E", "#5C3A21", "#1B1B2F"]
        var peds: [Pedestrian] = []
        for i in 0..<28 {
            let onBeach = i < 12
            let px: Double = onBeach ? (2125.0 + Double((i * 37) % 180)) : (315.0 + Double((i * 173) % 1620))
            let py: Double = 280.0 + Double((i * 197) % 1600)
            peds.append(
                Pedestrian(
                    id: UUID(),
                    pos: Vec2(x: px, y: py),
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
        cameraZoom = 1.0
        missionIndex = 0
        assignNextMission()
    }

    // MARK: - Keyboard Input (Zero-Latency NSEvent)

    func handleKeyDown(_ event: NSEvent) -> Bool {
        let code = event.keyCode
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) { return false }

        if screenState == .title || screenState == .busted {
            if code == 36 || code == 76 || code == 49 { // Return or Space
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
            case 46: // M -> Toggle Synthwave Radio
                radioEnabled.toggle()
                showBanner(title: radioEnabled ? "VICE FM 86.4 ON" : "RADIO MUTED", subtitle: "PRESS M TO TOGGLE SYNTHWAVE", accentHex: "#3FF2FF", duration: 1.8)
                return true
            case 8: // C -> CRT Scanlines
                crtScanlines.toggle()
                return true
            case 15: // R -> Respawn / fresh car
                respawnPlayerCar()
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

    func clearInputs() {
        pressedKeys.removeAll()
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

        if screenState == .title {
            // Attract mode: gentle scenic cruise along Ocean Drive & sunny beach
            let orbitY = 1050.0 + sin(worldTime * 0.22) * 520.0
            let orbitX = 1960.0 + cos(worldTime * 0.17) * 140.0
            cameraPos = Vec2(x: orbitX, y: orbitY)
            updateTraffic(dt: dt)
            updatePedestrians(dt: dt)
            frameTick &+= 1
            return
        }

        guard screenState == .playing else {
            frameTick &+= 1
            return
        }

        // Update player vehicle OR on-foot movement
        if let vid = player.vehicleID, let idx = vehicles.firstIndex(where: { $0.id == vid }) {
            updatePlayerVehicle(index: idx, dt: dt)
        } else {
            updatePlayerOnFoot(dt: dt)
        }

        updateTraffic(dt: dt)
        updatePoliceAI(dt: dt)
        resolveVehicleCollisions()
        updatePedestrians(dt: dt)
        updateCityFeatures(dt: dt)
        updateMission(dt: dt)
        updateWantedSystem(dt: dt)
        updateParticles(dt: dt)
        updateCamera(dt: dt)

        // Update procedural audio telemetry
        if let v = currentVehicle {
            audio.updateTelemetry(
                inVehicle: true,
                speedRatio: abs(v.speed) / v.kind.maxSpeed,
                drifting: v.drifting,
                siren: player.wantedLevel > 0
            )
        } else {
            audio.updateTelemetry(inVehicle: false, speedRatio: 0, drifting: false, siren: player.wantedLevel > 0)
        }

        frameTick &+= 1
    }

    // MARK: - Player Vehicle & On-Foot Physics

    private func updatePlayerVehicle(index idx: Int, dt: Double) {
        var v = vehicles[idx]

        let accelInput: Double = (isKeyDown(13) || isKeyDown(126)) ? 1.0 : 0.0   // W / Up
        let brakeInput: Double = (isKeyDown(1) || isKeyDown(125)) ? 1.0 : 0.0    // S / Down
        let leftInput: Double = (isKeyDown(0) || isKeyDown(123)) ? 1.0 : 0.0     // A / Left
        let rightInput: Double = (isKeyDown(2) || isKeyDown(124)) ? 1.0 : 0.0    // D / Right
        let handbrake = isKeyDown(49) // Space

        let steer = rightInput - leftInput
        v.steerVisual = steer

        let forward = Vec2(x: cos(v.angle), y: sin(v.angle))
        let rightVec = Vec2(x: -sin(v.angle), y: cos(v.angle))

        // Forward & lateral velocity components (arcade drift!)
        var fwdSpeed = v.vel.x * forward.x + v.vel.y * forward.y
        var latSpeed = v.vel.x * rightVec.x + v.vel.y * rightVec.y

        // Sand slightly slows non-airborne vehicles
        let onSand = v.pos.x > CityWorld.beachSandX && v.heightZ <= 1.0
        let maxSpd = onSand ? v.kind.maxSpeed * 0.72 : v.kind.maxSpeed

        if v.heightZ <= 1.0 {
            if accelInput > 0 {
                fwdSpeed += v.kind.acceleration * accelInput * dt
            }
            if brakeInput > 0 {
                if fwdSpeed > 25 {
                    fwdSpeed -= v.kind.acceleration * 1.45 * dt
                } else {
                    fwdSpeed -= v.kind.acceleration * 0.65 * dt
                }
            }
            // Rolling drag
            let drag = handbrake ? 2.1 : 0.92
            fwdSpeed *= max(0, 1.0 - drag * dt)
            fwdSpeed = max(-maxSpd * 0.36, min(maxSpd, fwdSpeed))

            // Steering scales cleanly with speed and flips in reverse
            let speedFactor = min(1.0, abs(fwdSpeed) / 140.0)
            let reverseSign = fwdSpeed >= -5 ? 1.0 : -1.0
            let driftSteerBoost = handbrake ? 1.38 : 1.0
            v.angle += steer * v.kind.turnRate * driftSteerBoost * speedFactor * reverseSign * dt

            // Lateral grip: tight normally, juicy slide during handbrake drift!
            let grip = handbrake ? 2.2 : (onSand ? 4.2 : 9.0)
            latSpeed *= max(0, 1.0 - grip * dt)
            v.drifting = (handbrake && abs(fwdSpeed) > 120) || abs(latSpeed) > 95
        } else {
            // Airborne physics!
            v.drifting = false
        }

        let newForward = Vec2(x: cos(v.angle), y: sin(v.angle))
        let newRight = Vec2(x: -sin(v.angle), y: cos(v.angle))
        v.vel = newForward * fwdSpeed + newRight * latSpeed
        v.speed = fwdSpeed

        // Vertical stunt jump arc
        if v.heightZ > 0 || v.velZ > 0 {
            v.heightZ += v.velZ * dt
            v.velZ -= 380.0 * dt
            if v.heightZ <= 0 {
                v.heightZ = 0
                v.velZ = 0
                screenShake = max(screenShake, 5.0)
                spawnBurst(at: v.pos, colorHex: "#FFB45E", count: 10)
            }
        }

        let oldPos = v.pos
        var nextPos = v.pos + v.vel * dt

        // World bounds (keep out of deep ocean!)
        nextPos.x = max(90, min(CityWorld.oceanWaterX - 30, nextPos.x))
        nextPos.y = max(90, min(CityWorld.height - 90, nextPos.y))

        // Building collision (only when not flying high over low obstacles)
        if v.heightZ < 24, let hit = world.collidesWithBuilding(pos: nextPos, radius: 18) {
            let impact = v.vel.length
            // Slide along X or Y axis cleanly
            let tryX = Vec2(x: nextPos.x, y: oldPos.y)
            let tryY = Vec2(x: oldPos.x, y: nextPos.y)
            if world.collidesWithBuilding(pos: tryX, radius: 18) == nil {
                nextPos = tryX
                v.vel.y *= -0.25
            } else if world.collidesWithBuilding(pos: tryY, radius: 18) == nil {
                nextPos = tryY
                v.vel.x *= -0.25
            } else {
                nextPos = oldPos
                v.vel = v.vel * -0.25
            }
            v.speed *= 0.45
            if impact > 170 {
                screenShake = max(screenShake, min(11, impact * 0.025))
                audio.play(.crash)
                spawnBurst(at: nextPos, colorHex: hit.neonTrimHex, count: 7)
                v.health = max(15, v.health - impact * 0.022)
            }
        }

        // Leave tire skid marks & smoke when drifting!
        if v.drifting && v.heightZ <= 1.0 {
            let rearOffset = newForward * (-v.kind.length * 0.34)
            let tireHalf = newRight * (v.kind.width * 0.36)
            let p1From = oldPos + rearOffset + tireHalf
            let p1To = nextPos + rearOffset + tireHalf
            let p2From = oldPos + rearOffset - tireHalf
            let p2To = nextPos + rearOffset - tireHalf
            skidMarks.append(SkidMark(from: p1From, to: p1To, alpha: 0.42))
            skidMarks.append(SkidMark(from: p2From, to: p2To, alpha: 0.42))
            if skidMarks.count > 420 {
                skidMarks.removeFirst(skidMarks.count - 420)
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
        }

        v.pos = nextPos
        vehicles[idx] = v
        player.pos = v.pos
        player.angle = v.angle
    }

    private func updatePlayerOnFoot(dt: Double) {
        let up = (isKeyDown(13) || isKeyDown(126)) ? -1.0 : 0.0
        let down = (isKeyDown(1) || isKeyDown(125)) ? 1.0 : 0.0
        let left = (isKeyDown(0) || isKeyDown(123)) ? -1.0 : 0.0
        let right = (isKeyDown(2) || isKeyDown(124)) ? 1.0 : 0.0
        let sprint = isKeyDown(56) || isKeyDown(60) // Shift

        let dir = Vec2(x: left + right, y: up + down)
        if dir.lengthSquared > 0.01 {
            let n = dir.normalized()
            let spd = sprint ? 195.0 : 128.0
            let next = Vec2(
                x: max(70, min(CityWorld.oceanWaterX - 18, player.pos.x + n.x * spd * dt)),
                y: max(70, min(CityWorld.height - 70, player.pos.y + n.y * spd * dt))
            )
            if world.collidesWithBuilding(pos: next, radius: 10) == nil {
                player.pos = next
            }
            player.angle = atan2(n.y, n.x)
            player.stridePhase += dt * (sprint ? 15.0 : 10.0)
        }
    }

    func toggleEnterExitVehicle() {
        if let vid = player.vehicleID, let idx = vehicles.firstIndex(where: { $0.id == vid }) {
            // Exit vehicle onto driver side
            let v = vehicles[idx]
            let side = Vec2(x: -sin(v.angle), y: cos(v.angle)) * -30.0
            var exitPos = v.pos + side
            if world.collidesWithBuilding(pos: exitPos, radius: 10) != nil {
                exitPos = v.pos - side
            }
            player.vehicleID = nil
            player.pos = exitPos
            vehicles[idx].isPlayerOwned = false
            vehicles[idx].vel = vehicles[idx].vel * 0.35
            vehicles[idx].speed *= 0.35
            audio.play(.carDoor)
        } else {
            // Find nearest vehicle within 72px and hop in!
            var bestIdx: Int?
            var bestDist = 72.0
            for (idx, v) in vehicles.enumerated() {
                let d = v.pos.distance(to: player.pos)
                if d < bestDist {
                    bestDist = d
                    bestIdx = idx
                }
            }
            if let idx = bestIdx {
                let wasPolice = vehicles[idx].kind == .police
                let wasTraffic = vehicles[idx].isTrafficAI
                vehicles[idx].isTrafficAI = false
                vehicles[idx].isPoliceAI = false
                vehicles[idx].isPlayerOwned = true
                player.vehicleID = vehicles[idx].id
                player.pos = vehicles[idx].pos
                audio.play(.carDoor)
                showBanner(title: vehicles[idx].kind.displayName, subtitle: "VICE FM 86.4 TUNED", accentHex: vehicles[idx].colorHex, duration: 1.8)
                if wasPolice {
                    addWantedHeat(130, reason: "STOLE VCPD CRUISER!")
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
            pos: Vec2(x: 1965, y: 1200),
            angle: -.pi / 2,
            colorHex: "#3FF2FF",
            isPlayerOwned: true
        )
        fresh.health = 100
        vehicles.append(fresh)
        player.vehicleID = fresh.id
        player.pos = fresh.pos
        player.health = 100
        showBanner(title: "FRESH CONVERTIBLE", subtitle: "BACK ON OCEAN DRIVE", accentHex: "#3FF2FF", duration: 2.0)
    }

    // MARK: - AI Traffic & Police Pursuit

    private func updateTraffic(dt: Double) {
        for idx in vehicles.indices {
            if vehicles[idx].isPlayerOwned || !vehicles[idx].isTrafficAI { continue }
            var v = vehicles[idx]
            if v.aiTurnCooldown > 0 { v.aiTurnCooldown -= dt }

            let fwd = Vec2(x: cos(v.angle), y: sin(v.angle))

            // Brake gently if another car is directly ahead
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

            // Wrap smoothly at road edges or turn at intersections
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

            // Keep inside road network bounds
            if next.x < 190 { v.angle = 0; next.x = 195 }
            if next.x > 2030 { v.angle = .pi; next.x = 2025 }
            if next.y < 190 { v.angle = .pi / 2; next.y = 195 }
            if next.y > CityWorld.height - 190 { v.angle = -.pi / 2; next.y = CityWorld.height - 195 }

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

        // Spawn pursuing VCPD cruisers when Wanted >= 1
        let activeCops = vehicles.filter { $0.isPoliceAI }.count
        let desiredCops = min(4, wanted)
        if wanted > 0 && activeCops < desiredCops {
            policeSpawnTimer -= dt
            if policeSpawnTimer <= 0 {
                policeSpawnTimer = 4.0
                let spawnCandidates: [Vec2] = [
                    Vec2(x: 240, y: 800), Vec2(x: 820, y: 240),
                    Vec2(x: 1400, y: 1920), Vec2(x: 1980, y: 240)
                ]
                let pick = spawnCandidates.max(by: { $0.distance(to: player.pos) < $1.distance(to: player.pos) }) ?? Vec2(x: 820, y: 240)
                let ang = atan2(player.pos.y - pick.y, player.pos.x - pick.x)
                var cop = Vehicle(id: UUID(), kind: .police, pos: pick, angle: ang, colorHex: "#F2FAFF", isPoliceAI: true)
                cop.speed = 180
                vehicles.append(cop)
            }
        }

        for idx in vehicles.indices {
            guard vehicles[idx].isPoliceAI else { continue }
            var v = vehicles[idx]
            v.sirenPhase += dt * 9.0

            if wanted == 0 {
                // Convert back to calm cruiser
                v.isPoliceAI = false
                v.isTrafficAI = true
                v.aiTargetSpeed = 135
                vehicles[idx] = v
                continue
            }

            let toPlayer = player.pos - v.pos
            let desiredAngle = atan2(toPlayer.y, toPlayer.x)
            var diff = desiredAngle - v.angle
            while diff > .pi { diff -= 2 * .pi }
            while diff < -.pi { diff += 2 * .pi }

            v.angle += max(-v.kind.turnRate * dt, min(v.kind.turnRate * dt, diff * 3.0 * dt))
            let chaseMax = 290.0 + Double(wanted) * 42.0
            v.speed = min(chaseMax, v.speed + 260.0 * dt)
            v.vel = Vec2(x: cos(v.angle), y: sin(v.angle)) * v.speed

            let next = v.pos + v.vel * dt
            if world.collidesWithBuilding(pos: next, radius: 18) != nil {
                // Steer around building corner
                v.angle += (diff >= 0 ? 1.1 : -1.1) * dt * 2.5
                v.speed *= 0.72
            } else {
                v.pos = Vec2(
                    x: max(110, min(CityWorld.oceanWaterX - 40, next.x)),
                    y: max(110, min(CityWorld.height - 110, next.y))
                )
            }
            vehicles[idx] = v
        }
    }

    private func resolveVehicleCollisions() {
        guard let pIdx = vehicles.firstIndex(where: { $0.id == player.vehicleID }) else { return }
        if vehicles[pIdx].heightZ > 18 { return }

        for oIdx in vehicles.indices where oIdx != pIdx {
            let delta = vehicles[pIdx].pos - vehicles[oIdx].pos
            let dist = delta.length
            let minDist = 36.0
            if dist > 0.01 && dist < minDist {
                let push = delta.normalized() * ((minDist - dist) * 0.65)
                vehicles[pIdx].pos = vehicles[pIdx].pos + push
                vehicles[oIdx].pos = vehicles[oIdx].pos - push

                let relSpd = (vehicles[pIdx].vel - vehicles[oIdx].vel).length
                if relSpd > 110 {
                    vehicles[pIdx].vel = vehicles[pIdx].vel * 0.72
                    vehicles[oIdx].vel = vehicles[oIdx].vel + (delta.normalized() * -140)
                    screenShake = max(screenShake, min(9.5, relSpd * 0.02))
                    audio.play(.crash)
                    spawnBurst(at: (vehicles[pIdx].pos + vehicles[oIdx].pos) * 0.5, colorHex: "#FFD15C", count: 8)
                    if vehicles[oIdx].kind == .police || vehicles[oIdx].isPoliceAI {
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
            if distToPlayer < 85 && currentSpeedMPH > 18 {
                let away = (p.pos - player.pos).normalized()
                p.angle = atan2(away.y, away.x)
                p.fleeTimer = 1.6
            }
            let spd = p.fleeTimer > 0 ? p.walkSpeed * 2.3 : p.walkSpeed
            if p.fleeTimer > 0 { p.fleeTimer -= dt }
            let next = p.pos + Vec2(x: cos(p.angle), y: sin(p.angle)) * (spd * dt)
            if next.x < 180 || next.x > CityWorld.oceanWaterX - 30 || next.y < 180 || next.y > CityWorld.height - 180
                || world.collidesWithBuilding(pos: next, radius: 9) != nil {
                p.angle += .pi * 0.75
            } else {
                p.pos = next
            }
            p.stridePhase += dt * (p.fleeTimer > 0 ? 14 : 6.5)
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
                player.cash += 350
                player.score += 350
                player.speedTrapsBeaten += 1
                speedFlashAlpha = 0.65
                audio.play(.speedTrap)
                spawnBurst(at: v.pos, colorHex: "#3FF2FF", count: 16)
                showBanner(title: "SPEED TRAP · \(mph) MPH!", subtitle: "\(speedTraps[i].name)  +$350", accentHex: "#3FF2FF", duration: 2.6)
                addWantedHeat(75, reason: nil)
                persistSave()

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
                vehicles[vIdx].velZ = min(230, 120 + Double(mph) * 0.9)
                player.cash += 400
                player.score += 450
                player.stuntsLanded += 1
                audio.play(.stuntJump)
                spawnBurst(at: v.pos, colorHex: "#FFB45E", count: 18)
                showBanner(title: "INSANE STUNT JUMP!", subtitle: "\(stuntRamps[i].name)  +$400", accentHex: "#FFB45E", duration: 2.6)
                persistSave()

                if activeMission?.kind == .stuntRun {
                    completeActiveMission()
                }
            }
        }

        // 3. Pay 'n' Spray Garage
        if sprayCooldown <= 0 && CityWorld.sprayShopRect.contains(CGPoint(x: v.pos.x, y: v.pos.y)) && mph < 60 {
            sprayCooldown = 8.0
            let pastels = ["#3FF2FF", "#FF5E9C", "#FFB45E", "#A78BFA", "#7CF5D4", "#FFD15C"]
            let freshColor = pastels.filter { $0 != v.colorHex }.randomElement() ?? "#3FF2FF"
            vehicles[vIdx].colorHex = freshColor
            vehicles[vIdx].health = 100
            player.health = 100
            let hadWanted = player.wantedLevel > 0
            player.wantedLevel = 0
            player.wantedHeat = 0
            if player.cash >= 250 { player.cash -= 250 }
            audio.play(.missionSuccess)
            spawnBurst(at: v.pos, colorHex: freshColor, count: 24)
            showBanner(
                title: "PAY 'N' SPRAY COMPLETE",
                subtitle: hadWanted ? "FRESH COAT · WANTED STARS CLEARED" : "FRESH 80s RESPRAY & REPAIR",
                accentHex: freshColor,
                duration: 2.6
            )
        }
    }

    // MARK: - Mission System

    private func assignNextMission() {
        let idx = missionIndex % 5
        missionIndex += 1
        switch idx {
        case 0:
            activeMission = ActiveMission(
                kind: .heistEscape,
                title: "SUNSET VAULT HEIST",
                objective: "Grab the briefcase at Vice Vault, then escape to Ocean Pier",
                targetPos: Vec2(x: 440, y: 270),
                rewardCash: 1200,
                timeRemaining: 75,
                stage: 0,
                secondaryTarget: Vec2(x: 1980, y: 1860)
            )
        case 1:
            activeMission = ActiveMission(
                kind: .vipTaxi,
                title: "VIP BEACH RUN",
                objective: "Pick up VIP at Coral Palms → rush to Atelier Club",
                targetPos: Vec2(x: 1920, y: 520),
                rewardCash: 900,
                timeRemaining: 65,
                stage: 0,
                secondaryTarget: Vec2(x: 300, y: 980)
            )
        case 2:
            activeMission = ActiveMission(
                kind: .speedBlitz,
                title: "OCEAN DRIVE BLITZ",
                objective: "Blast through 2 Speed Traps at 105+ MPH",
                targetPos: Vec2(x: 1980, y: 1080),
                rewardCash: 1000,
                timeRemaining: 75,
                stage: 0,
                secondaryTarget: nil,
                progressCount: 0,
                requiredCount: 2
            )
        case 3:
            activeMission = ActiveMission(
                kind: .stuntRun,
                title: "HARBOR STUNT SHOW",
                objective: "Launch off any Stunt Ramp at 65+ MPH",
                targetPos: Vec2(x: 1122, y: 1920),
                rewardCash: 850,
                timeRemaining: 60,
                stage: 0,
                secondaryTarget: nil
            )
        default:
            activeMission = ActiveMission(
                kind: .hotDelivery,
                title: "MIDNIGHT PACKAGE",
                objective: "Deliver the synth cassette to Flamingo Plaza",
                targetPos: Vec2(x: 1110, y: 270),
                rewardCash: 950,
                timeRemaining: 60,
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

        if m.kind != .speedBlitz && m.kind != .stuntRun {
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
        let timeBonus = Int(max(0, m.timeRemaining) * 5)
        let totalReward = m.rewardCash + timeBonus
        player.cash += totalReward
        player.score += totalReward
        player.missionsCompleted += 1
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
            .filter { $0.isPoliceAI }
            .map { $0.pos.distance(to: player.pos) }
            .min() ?? 9999

        if nearestCopDist > 420 {
            player.wantedCooldown -= dt
            if player.wantedCooldown <= 0 {
                player.wantedLevel = max(0, player.wantedLevel - 1)
                player.wantedHeat = Double(player.wantedLevel) * 90.0
                player.wantedCooldown = 11.0
                if player.wantedLevel == 0 {
                    showBanner(title: "ESCAPED THE HEAT!", subtitle: "CLEAN COASTLINE · +$200", accentHex: "#3FF2FF", duration: 2.2)
                    player.cash += 200
                    player.score += 200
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
            // Subtle look-ahead + high-speed camera pullback just like classic GTA!
            target = v.pos + v.vel * 0.24
            let speedFrac = min(1.0, abs(v.speed) / v.kind.maxSpeed)
            targetZoom = 1.0 - speedFrac * 0.16
        }
        let smooth = min(1.0, 6.5 * dt)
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

    private func spawnBurst(at pos: Vec2, colorHex: String, count: Int) {
        for _ in 0..<count {
            let ang = Double.random(in: 0..<(2 * .pi))
            let spd = Double.random(in: 35...180)
            particles.append(
                Particle(
                    pos: pos,
                    vel: Vec2(x: cos(ang) * spd, y: sin(ang) * spd),
                    colorHex: colorHex,
                    size: Double.random(in: 3.5...7.5),
                    life: Double.random(in: 0.35...0.75),
                    maxLife: 0.75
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
