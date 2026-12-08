import AppKit
import Metal
import SceneKit
import SwiftUI

@MainActor
enum ScreenshotExporter {
    static func exportIfRequested() -> Bool {
        let args = CommandLine.arguments
        if args.contains("--playtest") {
            runAutomatedPlaytest()
            return true
        }
        guard let idx = args.firstIndex(of: "--export-screenshots"), idx + 1 < args.count else {
            return false
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let outDir = URL(fileURLWithPath: args[idx + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let engine = ViceGameEngine()
        let scene3D = Vice3DSceneController()
        let viewportSize = CGSize(width: 1100, height: 720)
        engine.soundEnabled = true
        engine.radioStation = .viceFM
        engine.cameraMode = .chase3D

        // 1. 3D Accurate Bamberg Title Screen: Sunset over Regnitz, Untere Brücke, Altes Rathaus & Bamberger Dom
        engine.screenState = .title
        engine.timeOfDay = .sunset
        engine.worldTime = 2.0
        let titleSnap = scene3D.renderRetinaSnapshot(engine: engine, size: viewportSize)
        render(view: MainView(engine: engine, override3DSnapshot: titleSnap), to: outDir.appendingPathComponent("vice-title.png"))

        // 2. Sunny 3D Accurate Bamberg: Sleek Palm Spider cruising down wide Lange Straße toward Obstmarkt & Altes Rathaus!
        engine.screenState = .playing
        engine.timeOfDay = .sunny
        engine.radioStation = .palmGroove
        engine.cameraMode = .chase3D
        engine.player.cash = 4850
        engine.player.wantedLevel = 2
        engine.player.comboMultiplier = 4
        engine.player.trophiesFound = 3
        engine.player.activeDriftScore = 185
        engine.player.nitro = 84
        engine.worldTime = 8.4
        let startPos = CityWorld.fromMeters(212.0, -73.8)
        if let pIdx = engine.vehicles.firstIndex(where: { $0.id == engine.player.vehicleID }) {
            engine.vehicles[pIdx].pos = startPos
            engine.vehicles[pIdx].angle = -2.96 + 0.10
            engine.vehicles[pIdx].speed = 278
            engine.vehicles[pIdx].steerVisual = 0.72
            engine.vehicles[pIdx].drifting = true
            engine.player.pos = startPos
            engine.player.angle = engine.vehicles[pIdx].angle
        }
        engine.cameraPos = startPos
        engine.cameraYaw = -2.96
        engine.currentStreetName = engine.world.nearestStreetName(to: startPos)
        var cop = Vehicle(id: UUID(), kind: .police, pos: CityWorld.fromMeters(185.0, -77.8), angle: -2.98, colorHex: "#F2FAFF", isPoliceAI: true)
        cop.speed = 225
        engine.vehicles.append(cop)
        var exotic = Vehicle(id: UUID(), kind: .cheetah, pos: CityWorld.fromMeters(162.0, -78.5), angle: -2.99, colorHex: "#FF5E9C", isTrafficAI: true)
        exotic.speed = 210
        engine.vehicles.append(exotic)
        engine.showBanner(title: "LANGE STRASSE · 122 MPH!", subtitle: "ALTES RATHAUS AHEAD  +$1,400", accentHex: "#3FF2FF", duration: 3.0)
        let actionSnap = scene3D.renderRetinaSnapshot(engine: engine, size: viewportSize)
        render(view: MainView(engine: engine, override3DSnapshot: actionSnap), to: outDir.appendingPathComponent("vice-action.png"))

        // 3. NEON NIGHT ACCURATE BAMBERG: Untere Brücke Nitro Chase + Glowing Flattened Altstadt + VCPD Chopper!
        engine.timeOfDay = .neonNight
        engine.radioStation = .nightdrive
        engine.cameraMode = .chase3D
        engine.player.weapon = .rocket
        engine.player.wantedLevel = 4
        engine.player.comboMultiplier = 6
        engine.player.cash = 12650
        engine.player.nitro = 62
        let nightPos = CityWorld.fromMeters(28.0, -50.0)
        if let pIdx = engine.vehicles.firstIndex(where: { $0.id == engine.player.vehicleID }) {
            engine.vehicles[pIdx].pos = nightPos
            engine.vehicles[pIdx].angle = 2.48
            engine.vehicles[pIdx].speed = 338
            engine.vehicles[pIdx].drifting = false
            engine.vehicles[pIdx].nitroActive = true
            engine.player.pos = nightPos
            engine.player.angle = engine.vehicles[pIdx].angle
        }
        engine.cameraPos = nightPos
        engine.cameraYaw = 2.48
        engine.currentStreetName = engine.world.nearestStreetName(to: nightPos)
        var interceptor = Vehicle(id: UUID(), kind: .interceptor, pos: CityWorld.fromMeters(10, -37), angle: 2.50, colorHex: "#182235", isPoliceAI: true)
        interceptor.speed = 290
        engine.vehicles.append(interceptor)
        var swat = Vehicle(id: UUID(), kind: .swat, pos: CityWorld.fromMeters(-4, -27), angle: 2.45, colorHex: "#1D2A3F", isPoliceAI: true)
        swat.speed = 240
        engine.vehicles.append(swat)
        let boomPos = CityWorld.fromMeters(-16, -19)
        engine.explosions.append(ExplosionRing(pos: boomPos, radius: 55, maxRadius: 110, life: 0.26, maxLife: 0.44, colorHex: "#FFB45E"))
        engine.explosions.append(ExplosionRing(pos: boomPos, radius: 38, maxRadius: 82, life: 0.20, maxLife: 0.34, colorHex: "#FF5E9C"))
        engine.spawnBurst(at: boomPos, colorHex: "#FFB45E", count: 20)
        engine.chopper.active = true
        engine.chopper.pos = CityWorld.fromMeters(6, -42)
        engine.chopper.angle = 2.48
        engine.chopper.rotorAngle = 0.7
        engine.chopper.spotlightPos = nightPos
        engine.showBanner(title: "VCPD WRECKED! ×6", subtitle: "+$1,500 CHAOS BONUS · ★4 CHOPPER OVER REGNITZ", accentHex: "#FF5E9C", duration: 3.0)
        let nightSnap = scene3D.renderRetinaSnapshot(engine: engine, size: viewportSize)
        render(view: MainView(engine: engine, override3DSnapshot: nightSnap), to: outDir.appendingPathComponent("vice-night.png"))

        print("Exported 3 Vice Coast v4.6 Accurate Bamberg 3D screenshots to \(outDir.path)")
        return true
    }

    // MARK: - Automated End-to-End Driving + Metal FPS Playtest

    private static func countNodes(_ node: SCNNode) -> Int {
        var total = 1
        for child in node.childNodes { total += countNodes(child) }
        return total
    }

    private static func runAutomatedPlaytest() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let t0 = CFAbsoluteTimeGetCurrent()
        let engine = ViceGameEngine()
        let tWorld = CFAbsoluteTimeGetCurrent() - t0

        let tSceneStart = CFAbsoluteTimeGetCurrent()
        let scene3D = Vice3DSceneController()
        let tScene = CFAbsoluteTimeGetCurrent() - tSceneStart

        let totalNodes = countNodes(scene3D.scene.rootNode)
        let topChildren = scene3D.scene.rootNode.childNodes.count

        engine.startGame()
        let spawnWorld = engine.player.pos
        let spawnMeters = Vec2(x: (spawnWorld.x - CityWorld.originX) / CityWorld.meterScale, y: (spawnWorld.y - CityWorld.originY) / CityWorld.meterScale)
        let startStreet = engine.currentStreetName

        var peakMPH = 0
        var streetsVisited: [String] = [startStreet]
        var stuckFrames = 0
        var prevPos = spawnWorld

        // Simulate 180 frames (3.0 seconds) of real keyboard driving down Lange Straße -> Obstmarkt:
        // 0..89: W (accelerate straight west down Lange Straße)
        // 90..145: W + Shift (Nitro turbo! + gentle curve correction)
        // 146..179: W (coast smoothly toward Obstmarkt)
        let dt = 1.0 / 60.0

        for f in 0..<180 {
            engine.setSimulatedKey(13, down: true) // W
            engine.setSimulatedKey(56, down: f >= 90 && f < 145) // Shift Nitro
            engine.setSimulatedKey(2, down: f >= 105 && f < 115) // gentle slight right follow
            engine.setSimulatedKey(49, down: false)

            engine.step(dt: dt)
            scene3D.sync(engine: engine)

            peakMPH = max(peakMPH, engine.currentSpeedMPH)
            if streetsVisited.last != engine.currentStreetName {
                streetsVisited.append(engine.currentStreetName)
            }
            if f > 20 {
                let moved = (engine.player.pos - prevPos).length
                if moved < 0.25 { stuckFrames += 1 }
            }
            prevPos = engine.player.pos

            if f == 110 {
                let snap = scene3D.renderRetinaSnapshot(engine: engine, size: CGSize(width: 1100, height: 720))
                render(
                    view: MainView(engine: engine, override3DSnapshot: snap),
                    to: URL(fileURLWithPath: "/tmp/vice-playtest-drive.png")
                )
            }
        }
        engine.clearInputs()

        let endWorld = engine.player.pos
        let endMeters = Vec2(x: (endWorld.x - CityWorld.originX) / CityWorld.meterScale, y: (endWorld.y - CityWorld.originY) / CityWorld.meterScale)
        let distMeters = (endWorld - spawnWorld).length / CityWorld.meterScale

        // Real Metal Rendering FPS Benchmark (20 consecutive moving frames at 1100x720 2x MSAA)
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = scene3D.scene
        renderer.pointOfView = scene3D.cameraNode
        renderer.autoenablesDefaultLighting = false
        let benchSize = CGSize(width: 1100, height: 720)

        // Warmup frame
        _ = renderer.snapshot(atTime: engine.worldTime, with: benchSize, antialiasingMode: .multisampling2X)

        let benchFrames = 20
        let tBenchStart = CFAbsoluteTimeGetCurrent()
        engine.setSimulatedKey(13, down: true)
        for _ in 0..<benchFrames {
            engine.step(dt: dt)
            SCNTransaction.begin()
            SCNTransaction.disableActions = true
            SCNTransaction.animationDuration = 0
            scene3D.sync(engine: engine)
            SCNTransaction.commit()
            _ = renderer.snapshot(atTime: engine.worldTime, with: benchSize, antialiasingMode: .multisampling2X)
        }
        engine.clearInputs()
        let benchElapsed = CFAbsoluteTimeGetCurrent() - tBenchStart
        let avgMs = (benchElapsed / Double(benchFrames)) * 1000.0
        let fps = Double(benchFrames) / max(0.0001, benchElapsed)

        print("""
        === VICE COAST v4.6 AUTOMATED PLAYTEST REPORT ===
        Metal Device:     \(MTLCreateSystemDefaultDevice()?.name ?? "NONE (Software!)")
        World Load Time:  \(String(format: "%.2f", tWorld))s
        3D Scene Build:   \(String(format: "%.2f", tScene))s
        Scene Node Count: \(totalNodes) total nodes (\(topChildren) root children)
        Spawn Position:   (\(String(format: "%.1f", spawnMeters.x))m, \(String(format: "%.1f", spawnMeters.y))m) on \(startStreet)
        End Position:     (\(String(format: "%.1f", endMeters.x))m, \(String(format: "%.1f", endMeters.y))m) on \(engine.currentStreetName)
        Distance Driven:  \(String(format: "%.1f", distMeters)) real meters in 3.0s
        Peak Speed:       \(peakMPH) MPH (HP left: \(String(format: "%.0f", engine.currentVehicle?.health ?? 0)))
        Stuck Frames:     \(stuckFrames) / 160
        Streets Passed:   \(streetsVisited.joined(separator: " -> "))
        Metal Render:     \(String(format: "%.2f", avgMs)) ms/frame (\(String(format: "%.1f", fps)) FPS @ 1100x720 2x MSAA)
        Playtest Capture: /tmp/vice-playtest-drive.png
        =================================================
        """)
    }

    private static func render<V: View>(view: V, to url: URL) {
        let width: CGFloat = 1100
        let height: CGFloat = 720
        let sized = view
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

        let hosting = NSHostingView(rootView: sized)
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
        hosting.wantsLayer = true

        let window = NSWindow(
            contentRect: NSRect(x: -20000, y: -20000, width: width, height: height),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = hosting
        window.orderFrontRegardless()

        for _ in 0..<4 {
            hosting.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.04))
        }

        let scale: CGFloat = 2.0
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(width * scale),
            pixelsHigh: Int(height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return }
        rep.size = NSSize(width: width, height: height)

        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        window.orderOut(nil)

        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }
}
