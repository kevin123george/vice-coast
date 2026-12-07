import AppKit
import SwiftUI

struct MainView: View {
    @Bindable var engine: ViceGameEngine
    @State private var downMonitor: Any?
    @State private var upMonitor: Any?

    var body: some View {
        ZStack {
            ViceWorldCanvasView(engine: engine)

            if engine.crtScanlines {
                CRTScanlineOverlay()
                    .allowsHitTesting(false)
            }

            if engine.screenState == .playing {
                gameHUD
            } else {
                titleOverlay
            }
        }
        .background(ViceWindowConfigurator())
        .preferredColorScheme(.dark)
        .onAppear { installKeyMonitors() }
        .onDisappear { removeKeyMonitors() }
    }

    // MARK: - Live Arcade HUD

    private var gameHUD: some View {
        VStack(spacing: 0) {
            // TOP HUD ROW
            HStack(alignment: .top, spacing: 14) {
                // Top-Left: Atelier Astra + Vice Coast + Cash + Wanted Stars
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 9) {
                        AtelierAstraMark(size: 26)
                        VStack(alignment: .leading, spacing: 0.5) {
                            Text("VICE COAST")
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .italic()
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [Color(hex: "#FF5E9C"), Color(hex: "#FFB45E"), Color(hex: "#3FF2FF")],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                            Text("BY ATELIER ASTRA")
                                .font(.system(size: 7.5, weight: .bold, design: .rounded))
                                .tracking(1.1)
                                .foregroundStyle(Color(hex: "#3FF2FF").opacity(0.82))
                        }
                    }

                    HStack(spacing: 12) {
                        Text(formatCash(engine.player.cash))
                            .font(.system(size: 22, weight: .black, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(Color(hex: "#2FD38F"))
                            .shadow(color: Color.black.opacity(0.6), radius: 3, y: 2)

                        // Wanted Stars
                        HStack(spacing: 3) {
                            ForEach(1...5, id: \.self) { star in
                                let lit = star <= engine.player.wantedLevel
                                Image(systemName: lit ? "star.fill" : "star")
                                    .font(.system(size: 13))
                                    .foregroundStyle(lit ? Color(hex: "#FFB45E") : Color.white.opacity(0.22))
                                    .shadow(color: lit ? Color(hex: "#FF5E9C").opacity(0.8) : .clear, radius: 4)
                            }
                        }
                    }

                    // Vehicle / Player Armor Bar
                    HStack(spacing: 6) {
                        Text("HP")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                            .foregroundStyle(Color(hex: "#FF5E9C"))
                        let hp = engine.currentVehicle?.health ?? engine.player.health
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.14))
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color(hex: "#FF5E9C"), Color(hex: "#FFB45E")],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: max(4, g.size.width * min(1, max(0, hp / 100.0))))
                            }
                        }
                        .frame(width: 112, height: 6)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(hudPanelBackground(borderHex: "#3FF2FF"))
                .padding(.leading, 56)

                Spacer()

                // Top-Right: Mission Card + Quick Toggles
                VStack(alignment: .trailing, spacing: 8) {
                    HStack(spacing: 7) {
                        hudTogglePill(
                            icon: engine.radioEnabled ? "music.note" : "speaker.slash",
                            label: engine.radioEnabled ? "VICE FM 86.4" : "RADIO OFF",
                            active: engine.radioEnabled,
                            tintHex: "#FF5E9C"
                        ) {
                            engine.radioEnabled.toggle()
                        }

                        hudTogglePill(
                            icon: "tv",
                            label: "CRT",
                            active: engine.crtScanlines,
                            tintHex: "#3FF2FF"
                        ) {
                            engine.crtScanlines.toggle()
                        }

                        hudTogglePill(
                            icon: engine.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                            label: engine.soundEnabled ? "SFX" : "MUTE",
                            active: engine.soundEnabled,
                            tintHex: "#FFB45E"
                        ) {
                            engine.soundEnabled.toggle()
                        }
                    }

                    if let mission = engine.activeMission {
                        VStack(alignment: .trailing, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(mission.title)
                                    .font(.system(size: 11.5, weight: .black, design: .monospaced))
                                    .foregroundStyle(mission.stage == 1 ? Color(hex: "#FFB45E") : Color(hex: "#3FF2FF"))

                                Text(formatTime(mission.timeRemaining))
                                    .font(.system(size: 12, weight: .black, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(mission.timeRemaining < 15 ? Color(hex: "#FF5A64") : .white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.12)))
                            }

                            Text(mission.objective)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.84))
                                .multilineTextAlignment(.trailing)

                            HStack(spacing: 8) {
                                if mission.requiredCount > 1 {
                                    Text("PROGRESS \(mission.progressCount)/\(mission.requiredCount)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(Color(hex: "#FFB45E"))
                                }
                                Text("REWARD \(formatCash(mission.rewardCash))")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Color(hex: "#2FD38F"))
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .background(hudPanelBackground(borderHex: mission.stage == 1 ? "#FFB45E" : "#3FF2FF"))
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)

            // Center Arcade Pop-up Banner
            if let b = engine.banner {
                VStack(spacing: 2) {
                    Text(b.title)
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .italic()
                        .foregroundStyle(Color(hex: b.accentHex))
                        .shadow(color: Color.black.opacity(0.75), radius: 6, y: 2)
                    Text(b.subtitle)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 10)
                .background(hudPanelBackground(borderHex: b.accentHex))
                .padding(.top, 16)
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }

            Spacer()

            // BOTTOM HUD ROW
            HStack(alignment: .bottom) {
                // Bottom-Left: 16-Bit Live Radar Minimap
                ViceRadarMinimap(engine: engine)
                    .frame(width: 174, height: 138)
                    .padding(6)
                    .background(hudPanelBackground(borderHex: "#3FF2FF"))

                Spacer()

                // Bottom-Right: Digital Speedometer + Vehicle Badge + Controls
                VStack(alignment: .trailing, spacing: 8) {
                    HStack(alignment: .lastTextBaseline, spacing: 10) {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(engine.currentVehicle?.kind.displayName ?? "ON FOOT")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(Color(hex: engine.currentVehicle?.colorHex ?? "#3FF2FF"))
                            if engine.currentVehicle?.drifting == true {
                                Text("DRIFT!")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundStyle(Color(hex: "#FF5E9C"))
                            } else if (engine.currentVehicle?.heightZ ?? 0) > 6 {
                                Text("AIRBORNE!")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundStyle(Color(hex: "#FFB45E"))
                            }
                        }

                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(engine.currentSpeedMPH)")
                                .font(.system(size: 36, weight: .black, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(engine.currentSpeedMPH >= 105 ? Color(hex: "#FF5E9C") : Color(hex: "#3FF2FF"))
                            Text("MPH")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.65))
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(hudPanelBackground(borderHex: "#FF5E9C"))

                    HStack(spacing: 8) {
                        controlChip("WASD", "Drive")
                        controlChip("Space", "Drift")
                        controlChip("F", "Car")
                        controlChip("H", "Horn")
                        controlChip("R", "Respawn")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(hudPanelBackground(borderHex: "#3FF2FF"))
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: engine.banner?.id)
    }

    // MARK: - 1986 Vice Beach Title Screen Overlay

    private var titleOverlay: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "#070B12").opacity(0.55),
                    Color(hex: "#1C1028").opacity(0.45),
                    Color(hex: "#070B12").opacity(0.75)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                // Studio Lockup
                HStack(spacing: 9) {
                    AtelierAstraMark(size: 28)
                    Text("ATELIER ASTRA PRESENTS")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .tracking(2.4)
                        .foregroundStyle(Color(hex: "#3FF2FF"))
                }

                // Retro 80s Chrome / Sunset Title
                VStack(spacing: 6) {
                    Text("VICE COAST")
                        .font(.system(size: 62, weight: .black, design: .rounded))
                        .italic()
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color(hex: "#FF5E9C"), Color(hex: "#FFB45E"), Color(hex: "#3FF2FF")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .shadow(color: Color(hex: "#FF5E9C").opacity(0.55), radius: 18, y: 4)

                    Text("16-BIT SUNNY BEACH SANDBOX · CONVERTIBLES · SPEED TRAPS · HEIST GETAWAYS")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(Color.white.opacity(0.84))
                }

                // Play CTA
                Button {
                    engine.startGame()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 15, weight: .bold))
                        Text("CRUISE OCEAN DRIVE")
                            .font(.system(size: 15, weight: .black, design: .monospaced))
                            .tracking(1.4)
                    }
                    .foregroundStyle(Color(hex: "#070B12"))
                    .padding(.horizontal, 30)
                    .padding(.vertical, 14)
                    .background(
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "#3FF2FF"), Color(hex: "#FFB45E")],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .shadow(color: Color(hex: "#3FF2FF").opacity(0.65), radius: 16)
                    )
                }
                .buttonStyle(.plain)

                // Crisp Controls Strip
                HStack(spacing: 12) {
                    controlChip("WASD / Arrows", "Drive & Run")
                    controlChip("Space", "Handbrake Drift")
                    controlChip("F / E", "Steal & Exit Car")
                    controlChip("M", "Vice FM 86.4")
                    controlChip("C", "CRT Filter")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(hudPanelBackground(borderHex: "#3FF2FF"))

                if engine.player.highScore > 0 {
                    Text("HIGH SCORE $\(engine.player.highScore)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(hex: "#FFB45E"))
                }

                Text("Calm things, carefully made — except when drifting at 130 MPH.")
                    .font(.system(size: 11.5, design: .serif))
                    .italic()
                    .foregroundStyle(Color.white.opacity(0.55))
            }
            .padding(34)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color(hex: "#070B12").opacity(0.80))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color(hex: "#FF5E9C").opacity(0.7), Color(hex: "#3FF2FF").opacity(0.7)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.5
                            )
                    )
                    .shadow(color: Color.black.opacity(0.5), radius: 28)
            )
        }
    }

    // MARK: - HUD Helpers

    private func hudPanelBackground(borderHex: String) -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color(hex: "#070B12").opacity(0.80))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color(hex: borderHex).opacity(0.45), lineWidth: 1.1)
            )
            .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
    }

    private func hudTogglePill(icon: String, label: String, active: Bool, tintHex: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .bold))
                Text(label)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
            }
            .foregroundStyle(active ? Color(hex: tintHex) : Color.white.opacity(0.45))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(Color(hex: "#070B12").opacity(0.80))
                    .overlay(Capsule().strokeBorder(active ? Color(hex: tintHex).opacity(0.55) : Color.white.opacity(0.15), lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    private func controlChip(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 9.5, weight: .black, design: .monospaced))
                .foregroundStyle(Color(hex: "#070B12"))
                .padding(.horizontal, 5.5)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: "#3FF2FF")))
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.80))
        }
    }

    private func formatTime(_ secs: Double) -> String {
        let s = max(0, Int(secs.rounded(.up)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func formatCash(_ amount: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        let formatted = formatter.string(from: NSNumber(value: amount)) ?? "\(amount)"
        return "$\(formatted)"
    }

    // MARK: - NSEvent Monitors

    private func installKeyMonitors() {
        guard downMonitor == nil, !CommandLine.arguments.contains("--export-screenshots") else { return }
        downMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if engine.handleKeyDown(event) { return nil }
            return event
        }
        upMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { event in
            engine.handleKeyUp(event)
            return event
        }
    }

    private func removeKeyMonitors() {
        if let m = downMonitor { NSEvent.removeMonitor(m); downMonitor = nil }
        if let m = upMonitor { NSEvent.removeMonitor(m); upMonitor = nil }
        engine.clearInputs()
    }
}

// MARK: - 16-Bit Radar Minimap

private struct ViceRadarMinimap: View {
    let engine: ViceGameEngine

    var body: some View {
        let _ = engine.frameTick
        Canvas { ctx, size in
            let sx = size.width / CityWorld.width
            let sy = size.height / CityWorld.height

            // City turf + Beach + Ocean
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: "#12222E")))
            ctx.fill(
                Path(CGRect(x: CityWorld.beachSandX * sx, y: 0, width: (CityWorld.oceanWaterX - CityWorld.beachSandX) * sx, height: size.height)),
                with: .color(Color(hex: "#D9B97E").opacity(0.75))
            )
            ctx.fill(
                Path(CGRect(x: CityWorld.oceanWaterX * sx, y: 0, width: size.width, height: size.height)),
                with: .color(Color(hex: "#1CA8BE").opacity(0.80))
            )

            // Roads
            for rx in CityWorld.verticalRoadXs {
                ctx.fill(Path(CGRect(x: (rx - 64) * sx, y: 176 * sy, width: 128 * sx, height: (CityWorld.height - 352) * sy)), with: .color(Color.white.opacity(0.18)))
            }
            for ry in CityWorld.horizontalRoadYs {
                ctx.fill(Path(CGRect(x: 176 * sx, y: (ry - 64) * sy, width: 1868 * sx, height: 128 * sy)), with: .color(Color.white.opacity(0.18)))
            }

            // Pay 'n' Spray dot (amber)
            let sp = CGPoint(x: CityWorld.sprayShopRect.midX * sx, y: CityWorld.sprayShopRect.midY * sy)
            ctx.fill(Path(ellipseIn: CGRect(x: sp.x - 3.5, y: sp.y - 3.5, width: 7, height: 7)), with: .color(Color(hex: "#FFB45E")))

            // Speed traps (pink ticks)
            for t in engine.speedTraps {
                let p = CGPoint(x: t.pos.x * sx, y: t.pos.y * sy)
                ctx.fill(Path(CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4)), with: .color(Color(hex: "#FF5E9C")))
            }

            // Active Mission Beacon (pulsing cyan)
            if let m = engine.activeMission {
                let mp = CGPoint(x: m.targetPos.x * sx, y: m.targetPos.y * sy)
                let r = 4.0 + 2.0 * sin(engine.worldTime * 6.0)
                ctx.fill(Path(ellipseIn: CGRect(x: mp.x - r, y: mp.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: "#3FF2FF")))
            }

            // Police blips (flashing red/blue)
            let flashRed = sin(engine.worldTime * 14.0) >= 0
            for v in engine.vehicles where v.isPoliceAI {
                let cp = CGPoint(x: v.pos.x * sx, y: v.pos.y * sy)
                ctx.fill(
                    Path(ellipseIn: CGRect(x: cp.x - 3, y: cp.y - 3, width: 6, height: 6)),
                    with: .color(flashRed ? Color(hex: "#FF3B5C") : Color(hex: "#2B9BFF"))
                )
            }

            // Player indicator (bright white triangle)
            let pp = CGPoint(x: engine.player.pos.x * sx, y: engine.player.pos.y * sy)
            var pCtx = ctx
            pCtx.translateBy(x: pp.x, y: pp.y)
            pCtx.rotate(by: .radians(engine.player.angle))
            var arrow = Path()
            arrow.move(to: CGPoint(x: 5.5, y: 0))
            arrow.addLine(to: CGPoint(x: -4, y: -3.5))
            arrow.addLine(to: CGPoint(x: -4, y: 3.5))
            arrow.closeSubpath()
            pCtx.fill(arrow, with: .color(.white))
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

// MARK: - Subtle Retro CRT Scanlines

private struct CRTScanlineOverlay: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(Color.black.opacity(0.085)))
                y += 3
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Official Atelier Astra ("Aa") Mark

struct AtelierAstraMark: View {
    var size: CGFloat = 24

    var body: some View {
        Canvas { ctx, sz in
            let s = min(sz.width, sz.height) / 512.0
            let bgPath = Path(roundedRect: CGRect(origin: .zero, size: sz), cornerRadius: 96.0 * s)
            ctx.fill(bgPath, with: .color(Color(red: 7.0/255.0, green: 11.0/255.0, blue: 18.0/255.0)))

            var inner = ctx
            inner.scaleBy(x: s, y: s)
            inner.translateBy(x: -32, y: -18)
            inner.scaleBy(x: 1.06, y: 1.06)

            var aPath = Path()
            aPath.move(to: CGPoint(x: 108, y: 392))
            aPath.addLine(to: CGPoint(x: 196, y: 124))
            aPath.addLine(to: CGPoint(x: 284, y: 392))
            inner.stroke(aPath, with: .color(Color(hex: "#C4F4FF")), style: StrokeStyle(lineWidth: 58, lineCap: .round, lineJoin: .round))

            var star = Path()
            star.move(to: CGPoint(x: 196, y: 254))
            star.addQuadCurve(to: CGPoint(x: 236, y: 294), control: CGPoint(x: 204.8, y: 285.2))
            star.addQuadCurve(to: CGPoint(x: 196, y: 334), control: CGPoint(x: 204.8, y: 302.8))
            star.addQuadCurve(to: CGPoint(x: 156, y: 294), control: CGPoint(x: 187.2, y: 302.8))
            star.addQuadCurve(to: CGPoint(x: 196, y: 254), control: CGPoint(x: 187.2, y: 285.2))
            star.closeSubpath()
            inner.fill(star, with: .color(Color(hex: "#FFB45E")))

            let holo = Color(hex: "#3FF2FF")
            inner.stroke(Path(ellipseIn: CGRect(x: 374 - 54, y: 338 - 54, width: 108, height: 108)), with: .color(holo), lineWidth: 47.6)
            var stem = Path()
            stem.move(to: CGPoint(x: 428, y: 266))
            stem.addLine(to: CGPoint(x: 428, y: 392))
            inner.stroke(stem, with: .color(holo), style: StrokeStyle(lineWidth: 47.6, lineCap: .round))
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: size * (96.0 / 512.0), style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7)
        )
    }
}

private struct ViceWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            if let win = v.window {
                win.titlebarAppearsTransparent = true
                win.titleVisibility = .hidden
                win.backgroundColor = NSColor(red: 7.0/255.0, green: 11.0/255.0, blue: 18.0/255.0, alpha: 1)
            }
        }
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
