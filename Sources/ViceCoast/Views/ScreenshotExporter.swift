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
        engine.radioEnabled = true

        // 1. Title screen overlooking sunny Vice Beach & Ocean Drive
        engine.screenState = .title
        engine.cameraPos = Vec2(x: 1960, y: 980)
        engine.worldTime = 3.2
        render(view: MainView(engine: engine), to: outDir.appendingPathComponent("vice-title.png"))

        // 2. Live Action Gameplay: drifting Palm Spider on Ocean Drive past Coral Palms + VCPD chase!
        engine.screenState = .playing
        engine.player.cash = 2450
        engine.player.wantedLevel = 2
        engine.worldTime = 8.4
        if let pIdx = engine.vehicles.firstIndex(where: { $0.id == engine.player.vehicleID }) {
            engine.vehicles[pIdx].pos = Vec2(x: 1972, y: 1140)
            engine.vehicles[pIdx].angle = -.pi / 2 + 0.24
            engine.vehicles[pIdx].speed = 435
            engine.vehicles[pIdx].drifting = true
            engine.player.pos = engine.vehicles[pIdx].pos
            engine.player.angle = engine.vehicles[pIdx].angle
        }
        // Add skid marks + chasing VCPD cruiser right behind!
        for i in 0..<10 {
            let y1 = 1230.0 - Double(i) * 9.0
            let x1 = 1954.0 + Double(i) * 1.6
            engine.skidMarks.append(SkidMark(from: Vec2(x: x1, y: y1), to: Vec2(x: x1 + 1.8, y: y1 - 9), alpha: 0.48))
            engine.skidMarks.append(SkidMark(from: Vec2(x: x1 + 16, y: y1), to: Vec2(x: x1 + 17.8, y: y1 - 9), alpha: 0.48))
        }
        var cop = Vehicle(id: UUID(), kind: .police, pos: Vec2(x: 1955, y: 1320), angle: -.pi / 2, colorHex: "#F2FAFF", isPoliceAI: true)
        cop.speed = 340
        engine.vehicles.append(cop)

        engine.cameraPos = Vec2(x: 1965, y: 1090)
        engine.cameraZoom = 0.92
        engine.showBanner(title: "SPEED TRAP · 122 MPH!", subtitle: "OCEAN DRIVE RADAR  +$350", accentHex: "#3FF2FF", duration: 3.0)
        render(view: MainView(engine: engine), to: outDir.appendingPathComponent("vice-action.png"))

        print("Exported 2 Vice Coast Retina screenshots to \(outDir.path)")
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
