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
        engine.soundEnabled = true
        engine.radioStation = .viceFM
        engine.timeOfDay = .sunny

        // 1. Title screen overlooking sunny Vice Beach & Ocean Drive
        engine.screenState = .title
        engine.cameraPos = Vec2(x: 1960, y: 980)
        engine.worldTime = 3.2
        render(view: MainView(engine: engine), to: outDir.appendingPathComponent("vice-title.png"))

        // 2. Sunny Ocean Drive Action: drifting Palm Spider + Hydrant Geyser + VCPD Chase + Combo!
        engine.screenState = .playing
        engine.timeOfDay = .sunny
        engine.radioStation = .palmGroove
        engine.player.cash = 4850
        engine.player.wantedLevel = 2
        engine.player.comboMultiplier = 4
        engine.player.nitro = 78
        engine.worldTime = 8.4
        if let pIdx = engine.vehicles.firstIndex(where: { $0.id == engine.player.vehicleID }) {
            engine.vehicles[pIdx].pos = Vec2(x: 1972, y: 1140)
            engine.vehicles[pIdx].angle = -.pi / 2 + 0.24
            engine.vehicles[pIdx].speed = 435
            engine.vehicles[pIdx].drifting = true
            engine.player.pos = engine.vehicles[pIdx].pos
            engine.player.angle = engine.vehicles[pIdx].angle
        }
        for i in 0..<10 {
            let y1 = 1230.0 - Double(i) * 9.0
            let x1 = 1954.0 + Double(i) * 1.6
            engine.skidMarks.append(SkidMark(from: Vec2(x: x1, y: y1), to: Vec2(x: x1 + 1.8, y: y1 - 9), alpha: 0.48))
            engine.skidMarks.append(SkidMark(from: Vec2(x: x1 + 16, y: y1), to: Vec2(x: x1 + 17.8, y: y1 - 9), alpha: 0.48))
        }
        var cop = Vehicle(id: UUID(), kind: .police, pos: Vec2(x: 1955, y: 1320), angle: -.pi / 2, colorHex: "#F2FAFF", isPoliceAI: true)
        cop.speed = 340
        engine.vehicles.append(cop)
        // Smash nearest fire hydrant for sparkling geyser!
        if let hIdx = engine.streetProps.firstIndex(where: { $0.kind == .hydrant && abs($0.pos.y - 1255) < 40 }) {
            engine.streetProps[hIdx].intact = false
            engine.streetProps[hIdx].sprayTimer = 8.0
            engine.spawnBurst(at: engine.streetProps[hIdx].pos, colorHex: "#3FF2FF", count: 14)
        }
        engine.cameraPos = Vec2(x: 1965, y: 1090)
        engine.cameraZoom = 0.92
        engine.showBanner(title: "SPEED TRAP · 122 MPH!", subtitle: "OCEAN DRIVE RADAR  +$1,400", accentHex: "#3FF2FF", duration: 3.0)
        render(view: MainView(engine: engine), to: outDir.appendingPathComponent("vice-action.png"))

        // 3. NEON NIGHT OVERDRIVE: Headlights, Glowing Neon Buildings, Nitro Flames, Rocket Blast & VCPD Chopper Spotlight!
        engine.timeOfDay = .neonNight
        engine.radioStation = .nightdrive
        engine.player.weapon = .rocket
        engine.player.wantedLevel = 4
        engine.player.comboMultiplier = 6
        engine.player.cash = 12650
        engine.player.nitro = 62
        if let pIdx = engine.vehicles.firstIndex(where: { $0.id == engine.player.vehicleID }) {
            engine.vehicles[pIdx].pos = Vec2(x: 1978, y: 1080)
            engine.vehicles[pIdx].angle = -.pi / 2
            engine.vehicles[pIdx].speed = 540
            engine.vehicles[pIdx].drifting = false
            engine.vehicles[pIdx].nitroActive = true
            engine.player.pos = engine.vehicles[pIdx].pos
            engine.player.angle = engine.vehicles[pIdx].angle
        }
        // Add VCPD Turbo Interceptor + SWAT Enforcer + Rocket Explosion + Chopper Spotlight!
        var interceptor = Vehicle(id: UUID(), kind: .interceptor, pos: Vec2(x: 1945, y: 1215), angle: -.pi / 2 + 0.08, colorHex: "#182235", isPoliceAI: true)
        interceptor.speed = 460
        engine.vehicles.append(interceptor)
        var swat = Vehicle(id: UUID(), kind: .swat, pos: Vec2(x: 2008, y: 1285), angle: -.pi / 2 - 0.1, colorHex: "#1D2A3F", isPoliceAI: true)
        swat.speed = 380
        engine.vehicles.append(swat)
        engine.explosions.append(ExplosionRing(pos: Vec2(x: 1935, y: 920), radius: 74, maxRadius: 128, life: 0.24, maxLife: 0.44, colorHex: "#FFB45E"))
        engine.explosions.append(ExplosionRing(pos: Vec2(x: 1935, y: 920), radius: 52, maxRadius: 96, life: 0.18, maxLife: 0.34, colorHex: "#FF5E9C"))
        engine.spawnBurst(at: Vec2(x: 1935, y: 920), colorHex: "#FFB45E", count: 22)
        engine.spawnBurst(at: Vec2(x: 1935, y: 920), colorHex: "#FF5E9C", count: 16)
        engine.chopper.active = true
        engine.chopper.pos = Vec2(x: 2135, y: 970)
        engine.chopper.angle = 2.65
        engine.chopper.rotorAngle = 0.7
        engine.chopper.spotlightPos = Vec2(x: 1978, y: 1075)
        engine.cameraPos = Vec2(x: 1975, y: 1055)
        engine.cameraZoom = 0.88
        engine.showBanner(title: "VCPD WRECKED! ×6", subtitle: "+$1,500 CHAOS BONUS · ★4 CHOPPER LOCKED", accentHex: "#FF5E9C", duration: 3.0)
        render(view: MainView(engine: engine), to: outDir.appendingPathComponent("vice-night.png"))

        print("Exported 3 Vice Coast v2.0 Retina screenshots to \(outDir.path)")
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
