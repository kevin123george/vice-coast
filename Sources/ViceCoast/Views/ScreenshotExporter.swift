import AppKit
import SwiftUI

@MainActor
enum ScreenshotExporter {
    static func exportIfRequested() -> Bool {
        let args = CommandLine.arguments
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

        // 1. 3D Accurate Bamberg Title Screen: Sunset over Obstmarkt, Untere Brücke, Altes Rathaus & Bamberger Dom!
        engine.screenState = .title
        engine.timeOfDay = .sunset
        engine.worldTime = 2.0
        let titleSnap = scene3D.renderRetinaSnapshot(engine: engine, size: viewportSize)
        render(view: MainView(engine: engine, override3DSnapshot: titleSnap), to: outDir.appendingPathComponent("vice-title.png"))

        // 2. Sunny 3D Accurate Bamberg: Drifting down Obstmarkt -> Untere Brücke straight at Altes Rathaus & Dom Spires!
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
        let startPos = CityWorld.fromMeters(34, -55)
        if let pIdx = engine.vehicles.firstIndex(where: { $0.id == engine.player.vehicleID }) {
            engine.vehicles[pIdx].pos = startPos
            engine.vehicles[pIdx].angle = 2.48 + 0.14
            engine.vehicles[pIdx].speed = 445
            engine.vehicles[pIdx].steerVisual = 0.85
            engine.vehicles[pIdx].drifting = true
            engine.player.pos = startPos
            engine.player.angle = engine.vehicles[pIdx].angle
        }
        engine.cameraPos = startPos
        engine.cameraYaw = 2.48
        engine.currentStreetName = engine.world.nearestStreetName(to: startPos)
        var cop = Vehicle(id: UUID(), kind: .police, pos: CityWorld.fromMeters(12, -39), angle: 2.48, colorHex: "#F2FAFF", isPoliceAI: true)
        cop.speed = 340
        engine.vehicles.append(cop)
        var exotic = Vehicle(id: UUID(), kind: .cheetah, pos: CityWorld.fromMeters(-4, -28), angle: 2.48, colorHex: "#FF5E9C", isTrafficAI: true)
        exotic.speed = 260
        engine.vehicles.append(exotic)
        engine.showBanner(title: "UNTERE BRÜCKE · 124 MPH!", subtitle: "ALTES RATHAUS RADAR  +$1,400", accentHex: "#3FF2FF", duration: 3.0)
        let actionSnap = scene3D.renderRetinaSnapshot(engine: engine, size: viewportSize)
        render(view: MainView(engine: engine, override3DSnapshot: actionSnap), to: outDir.appendingPathComponent("vice-action.png"))

        // 3. NEON NIGHT ACCURATE BAMBERG: Untere Brücke Nitro Chase + Glowing True-Polygon Altstadt + Chopper!
        engine.timeOfDay = .neonNight
        engine.radioStation = .nightdrive
        engine.cameraMode = .chase3D
        engine.player.weapon = .rocket
        engine.player.wantedLevel = 4
        engine.player.comboMultiplier = 6
        engine.player.cash = 12650
        engine.player.nitro = 62
        let nightPos = CityWorld.fromMeters(30, -52)
        if let pIdx = engine.vehicles.firstIndex(where: { $0.id == engine.player.vehicleID }) {
            engine.vehicles[pIdx].pos = nightPos
            engine.vehicles[pIdx].angle = 2.48
            engine.vehicles[pIdx].speed = 545
            engine.vehicles[pIdx].drifting = false
            engine.vehicles[pIdx].nitroActive = true
            engine.player.pos = nightPos
            engine.player.angle = engine.vehicles[pIdx].angle
        }
        engine.cameraPos = nightPos
        engine.cameraYaw = 2.48
        engine.currentStreetName = engine.world.nearestStreetName(to: nightPos)
        var interceptor = Vehicle(id: UUID(), kind: .interceptor, pos: CityWorld.fromMeters(10, -37), angle: 2.52, colorHex: "#182235", isPoliceAI: true)
        interceptor.speed = 460
        engine.vehicles.append(interceptor)
        var swat = Vehicle(id: UUID(), kind: .swat, pos: CityWorld.fromMeters(-6, -26), angle: 2.44, colorHex: "#1D2A3F", isPoliceAI: true)
        swat.speed = 380
        engine.vehicles.append(swat)
        let boomPos = CityWorld.fromMeters(-18, -18)
        engine.explosions.append(ExplosionRing(pos: boomPos, radius: 70, maxRadius: 128, life: 0.26, maxLife: 0.44, colorHex: "#FFB45E"))
        engine.explosions.append(ExplosionRing(pos: boomPos, radius: 50, maxRadius: 96, life: 0.20, maxLife: 0.34, colorHex: "#FF5E9C"))
        engine.spawnBurst(at: boomPos, colorHex: "#FFB45E", count: 20)
        engine.chopper.active = true
        engine.chopper.pos = CityWorld.fromMeters(8, -44)
        engine.chopper.angle = 2.48
        engine.chopper.rotorAngle = 0.7
        engine.chopper.spotlightPos = CityWorld.fromMeters(30, -52)
        engine.showBanner(title: "VCPD WRECKED! ×6", subtitle: "+$1,500 CHAOS BONUS · ★4 CHOPPER OVER REGNITZ", accentHex: "#FF5E9C", duration: 3.0)
        let nightSnap = scene3D.renderRetinaSnapshot(engine: engine, size: viewportSize)
        render(view: MainView(engine: engine, override3DSnapshot: nightSnap), to: outDir.appendingPathComponent("vice-night.png"))

        print("Exported 3 Vice Coast v4.5 1-to-1 Accurate Bamberg 3D screenshots to \(outDir.path)")
        return true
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
