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

        // 1. 3D Bamberg Title Screen: Sunset over Altes Rathaus, Regnitz River & Bamberger Dom Spires!
        engine.screenState = .title
        engine.timeOfDay = .sunset
        engine.worldTime = 2.0
        let titleSnap = scene3D.renderRetinaSnapshot(engine: engine, size: viewportSize)
        render(view: MainView(engine: engine, override3DSnapshot: titleSnap), to: outDir.appendingPathComponent("vice-title.png"))

        // 2. Sunny 3D Bamberg Street-Level Chase: Drifting Palm Spider toward Altes Rathaus & Bamberger Dom!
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
        if let pIdx = engine.vehicles.firstIndex(where: { $0.id == engine.player.vehicleID }) {
            engine.vehicles[pIdx].pos = Vec2(x: 3545, y: 2225)
            engine.vehicles[pIdx].angle = 2.48 + 0.14
            engine.vehicles[pIdx].speed = 445
            engine.vehicles[pIdx].steerVisual = 0.85
            engine.vehicles[pIdx].drifting = true
            engine.player.pos = engine.vehicles[pIdx].pos
            engine.player.angle = engine.vehicles[pIdx].angle
        }
        engine.cameraPos = engine.player.pos
        engine.cameraYaw = 2.48
        var cop = Vehicle(id: UUID(), kind: .police, pos: Vec2(x: 3440, y: 2335), angle: 2.48, colorHex: "#F2FAFF", isPoliceAI: true)
        cop.speed = 340
        engine.vehicles.append(cop)
        var exotic = Vehicle(id: UUID(), kind: .cheetah, pos: Vec2(x: 3395, y: 2300), angle: 2.48, colorHex: "#FF5E9C", isTrafficAI: true)
        exotic.speed = 260
        engine.vehicles.append(exotic)
        engine.showBanner(title: "UNTERE BRÜCKE · 124 MPH!", subtitle: "ALTES RATHAUS RADAR  +$1,400", accentHex: "#3FF2FF", duration: 3.0)
        let actionSnap = scene3D.renderRetinaSnapshot(engine: engine, size: viewportSize)
        render(view: MainView(engine: engine, override3DSnapshot: actionSnap), to: outDir.appendingPathComponent("vice-action.png"))

        // 3. NEON NIGHT BAMBERG: Glowing Fachwerk Windows, Altes Rathaus, Bamberger Dom Spires, Nitro, Rocket Explosion & Chopper Spotlight!
        engine.timeOfDay = .neonNight
        engine.radioStation = .nightdrive
        engine.cameraMode = .chase3D
        engine.player.weapon = .rocket
        engine.player.wantedLevel = 4
        engine.player.comboMultiplier = 6
        engine.player.cash = 12650
        engine.player.nitro = 62
        if let pIdx = engine.vehicles.firstIndex(where: { $0.id == engine.player.vehicleID }) {
            engine.vehicles[pIdx].pos = Vec2(x: 3530, y: 2235)
            engine.vehicles[pIdx].angle = 2.48
            engine.vehicles[pIdx].speed = 545
            engine.vehicles[pIdx].drifting = false
            engine.vehicles[pIdx].nitroActive = true
            engine.player.pos = engine.vehicles[pIdx].pos
            engine.player.angle = engine.vehicles[pIdx].angle
        }
        engine.cameraPos = engine.player.pos
        engine.cameraYaw = 2.48
        var interceptor = Vehicle(id: UUID(), kind: .interceptor, pos: Vec2(x: 3425, y: 2345), angle: 2.52, colorHex: "#182235", isPoliceAI: true)
        interceptor.speed = 460
        engine.vehicles.append(interceptor)
        var swat = Vehicle(id: UUID(), kind: .swat, pos: Vec2(x: 3380, y: 2295), angle: 2.44, colorHex: "#1D2A3F", isPoliceAI: true)
        swat.speed = 380
        engine.vehicles.append(swat)
        engine.explosions.append(ExplosionRing(pos: Vec2(x: 3340, y: 2385), radius: 70, maxRadius: 128, life: 0.26, maxLife: 0.44, colorHex: "#FFB45E"))
        engine.explosions.append(ExplosionRing(pos: Vec2(x: 3340, y: 2385), radius: 50, maxRadius: 96, life: 0.20, maxLife: 0.34, colorHex: "#FF5E9C"))
        engine.spawnBurst(at: Vec2(x: 3340, y: 2385), colorHex: "#FFB45E", count: 20)
        engine.chopper.active = true
        engine.chopper.pos = Vec2(x: 3310, y: 2340)
        engine.chopper.angle = 2.48
        engine.chopper.rotorAngle = 0.7
        engine.chopper.spotlightPos = Vec2(x: 3440, y: 2300)
        engine.showBanner(title: "VCPD WRECKED! ×6", subtitle: "+$1,500 CHAOS BONUS · ★4 CHOPPER OVER REGNITZ", accentHex: "#FF5E9C", duration: 3.0)
        let nightSnap = scene3D.renderRetinaSnapshot(engine: engine, size: viewportSize)
        render(view: MainView(engine: engine, override3DSnapshot: nightSnap), to: outDir.appendingPathComponent("vice-night.png"))

        print("Exported 3 Vice Coast v4.0 Real Bamberg 3D Retina screenshots to \(outDir.path)")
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
