import AppKit
import SwiftUI

struct MainView: View {
    @Bindable var engine: ViceGameEngine
    var override3DSnapshot: NSImage? = nil
    @State private var downMonitor: Any?
    @State private var upMonitor: Any?
    @State private var flagsMonitor: Any?

    var body: some View {
        ZStack {
            // 1. Live 60fps Metal Retro 3D Vice Coast Viewport (or Retina 3D snapshot in headless export)
            if let snap = override3DSnapshot {
                Image(nsImage: snap)
                    .resizable()
                    .scaledToFill()
                    .ignoresSafeArea()
            } else {
                Vice3DViewport(engine: engine)
                    .ignoresSafeArea()
            }

            // Speed-trap camera flash overlay
            if engine.speedFlashAlpha > 0.01 {
                Color.white.opacity(engine.speedFlashAlpha * 0.55)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            // Arcade Radial Speed Lines during Nitro Turbo or 125+ MPH!
            if engine.screenState == .playing && (engine.currentVehicle?.nitroActive == true || engine.currentSpeedMPH >= 125) {
                NitroSpeedLinesOverlay(time: engine.worldTime, intense: engine.currentVehicle?.nitroActive == true)
                    .allowsHitTesting(false)
            }

            // 2. Optional Retro CRT Scanline Filter
            if engine.crtScanlines {
                CRTScanlineOverlay()
                    .allowsHitTesting(false)
            }

            // 3. In-Game Retro Arcade HUD
            if engine.screenState == .playing {
                hudOverlay
            }

            // 4. Title / Wasted / Busted Overlays
            if engine.screenState == .title {
                titleOverlay
            } else if engine.screenState == .wasted || engine.screenState == .busted {
                endStateOverlay(isBusted: engine.screenState == .busted)
            }
        }
        .background(ViceWindowConfigurator())
        .onAppear { installKeyMonitors() }
        .onDisappear { removeKeyMonitors() }
    }

    // MARK: - Retro Vice Arcade HUD

    private var hudOverlay: some View {
        VStack(spacing: 0) {
            // TOP HUD ROW
            HStack(alignment: .top) {
                // Top-Left: Atelier Astra Badge + Cash + Wanted Stars + Combo + HP/Nitro + Weapons
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 8) {
                        AtelierAstraMark(size: 22)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("VICE COAST")
                                .font(.system(size: 13, weight: .black, design: .rounded))
                                .tracking(0.8)
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [Color(hex: "#FF5E9C"), Color(hex: "#FFB45E"), Color(hex: "#3FF2FF")],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                            Text("BAMBERG · BY ATELIER ASTRA")
                                .font(.system(size: 7.5, weight: .bold, design: .rounded))
                                .tracking(1.1)
                                .foregroundStyle(Color(hex: "#3FF2FF").opacity(0.82))
                        }

                        if engine.player.comboMultiplier > 1 {
                            Text("×\(engine.player.comboMultiplier)")
                                .font(.system(size: 12, weight: .black, design: .monospaced))
                                .foregroundStyle(Color(hex: "#070B12"))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color(hex: "#FFB45E")))
                                .shadow(color: Color(hex: "#FFB45E").opacity(0.65), radius: 5)
                        }
                    }

                    HStack(spacing: 10) {
                        Text(formatCash(engine.player.cash))
                            .font(.system(size: 21, weight: .black, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(Color(hex: "#2FD38F"))
                            .shadow(color: Color.black.opacity(0.6), radius: 3, y: 2)

                        // Wanted Stars
                        HStack(spacing: 3) {
                            ForEach(1...5, id: \.self) { star in
                                let lit = star <= engine.player.wantedLevel
                                Image(systemName: lit ? "star.fill" : "star")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(lit ? Color(hex: "#FFB45E") : Color.white.opacity(0.22))
                                    .shadow(color: lit ? Color(hex: "#FF5E9C").opacity(0.8) : .clear, radius: 4)
                            }
                        }
                    }

                    // HP & Nitro Bars
                    VStack(alignment: .leading, spacing: 4) {
                        let hpMax = engine.currentVehicle?.kind.baseHealth ?? 100.0
                        let hp = engine.currentVehicle?.health ?? engine.player.health
                        hudMeterBar(label: "HP", ratio: hp / max(1, hpMax), colors: [Color(hex: "#FF5E9C"), Color(hex: "#FFB45E")])
                        hudMeterBar(label: "N2O", ratio: engine.player.nitro / 100.0, colors: [Color(hex: "#3FF2FF"), Color(hex: "#A78BFA")])
                        if engine.player.trophiesFound > 0 {
                            Text("★ \(engine.player.trophiesFound)/8")
                                .font(.system(size: 10.5, weight: .black, design: .monospaced))
                                .foregroundStyle(Color(hex: "#FFB45E"))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color(hex: "#FFB45E").opacity(0.16)))
                        }
                    }

                    // Compact Arcade Weapon Selector (1 / 2 / 3) + Quick Garage [G]
                    HStack(spacing: 5) {
                        ForEach(WeaponKind.allCases, id: \.self) { w in
                            let selected = engine.player.weapon == w
                            Button {
                                engine.selectWeapon(w)
                            } label: {
                                HStack(spacing: 3) {
                                    Text(w.shortKey)
                                        .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                        .foregroundStyle(selected ? Color(hex: "#070B12") : Color.white.opacity(0.65))
                                        .frame(width: 13, height: 13)
                                        .background(RoundedRectangle(cornerRadius: 3).fill(selected ? Color(hex: w.accentHex) : Color.white.opacity(0.14)))
                                    Text(w == .blaster ? "SMG" : (w == .rocket ? "RKT" : "GRN"))
                                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(selected ? Color(hex: w.accentHex) : Color.white.opacity(0.55))
                                }
                                .padding(.horizontal, 5)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(selected ? Color(hex: w.accentHex).opacity(0.16) : Color.white.opacity(0.05))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6)
                                                .strokeBorder(selected ? Color(hex: w.accentHex).opacity(0.75) : Color.clear, lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            engine.cyclePlayerCar()
                        } label: {
                            HStack(spacing: 3) {
                                Text("G")
                                    .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                    .foregroundStyle(Color(hex: "#070B12"))
                                    .frame(width: 13, height: 13)
                                    .background(RoundedRectangle(cornerRadius: 3).fill(Color(hex: "#FFB45E")))
                                Text("CAR")
                                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Color(hex: "#FFB45E"))
                            }
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: "#FFB45E").opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background(hudPanelBackground(borderHex: "#3FF2FF"))
                .padding(.leading, 56)

                Spacer()

                // Top-Right: Camera Mode + Time of Day + 3-Station Radio + CRT/SFX + Active Mission Card
                VStack(alignment: .trailing, spacing: 8) {
                    HStack(spacing: 6) {
                        hudTogglePill(
                            icon: engine.cameraMode.icon,
                            label: engine.cameraMode.label,
                            active: true,
                            tintHex: "#3FF2FF"
                        ) {
                            engine.cycleCameraMode()
                        }

                        hudTogglePill(
                            icon: engine.timeOfDay.icon,
                            label: engine.timeOfDay.label,
                            active: true,
                            tintHex: engine.timeOfDay.tintHex
                        ) {
                            engine.cycleTimeOfDay()
                        }

                        hudTogglePill(
                            icon: engine.radioStation == .off ? "speaker.slash" : "music.note",
                            label: engine.radioStation.label,
                            active: engine.radioStation != .off,
                            tintHex: engine.radioStation.tintHex
                        ) {
                            engine.cycleRadioStation()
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
                .padding(.top, 14)
                .transition(.scale(scale: 0.92).combined(with: .opacity))
            }

            // Busted Danger Warning Bar
            if engine.bustedProgress > 0.12 {
                VStack(spacing: 3) {
                    Text("VCPD PINNING YOU — HIT NITRO [SHIFT]!")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundStyle(Color(hex: "#FF5A64"))
                    Capsule()
                        .fill(Color.white.opacity(0.2))
                        .frame(width: 190, height: 6)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(Color(hex: "#FF5A64"))
                                .frame(width: max(6, 190 * engine.bustedProgress))
                        }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(hudPanelBackground(borderHex: "#FF5A64"))
                .padding(.top, 8)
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

                // Bottom-Right: Live Bamberg Street Sign + Digital Speedometer + Controls
                VStack(alignment: .trailing, spacing: 7) {
                    // Live Real Bamberg Street Sign Pill!
                    HStack(spacing: 5) {
                        Image(systemName: "location.fill")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(hex: "#3FF2FF"))
                        Text(engine.currentStreetName)
                            .font(.system(size: 10.5, weight: .black, design: .monospaced))
                            .tracking(0.8)
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(hudPanelBackground(borderHex: "#3FF2FF"))

                    HStack(alignment: .lastTextBaseline, spacing: 10) {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(engine.currentVehicle?.kind.displayName ?? "ON FOOT · \(engine.player.weapon.label)")
                                .font(.system(size: 11, weight: .black, design: .monospaced))
                                .foregroundStyle(Color(hex: engine.currentVehicle?.colorHex ?? engine.player.weapon.accentHex))
                            if engine.currentVehicle?.nitroActive == true {
                                Text("NITRO TURBO!")
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .foregroundStyle(Color(hex: "#3FF2FF"))
                            } else if engine.currentVehicle?.drifting == true {
                                Text(engine.player.activeDriftScore >= 15 ? "DRIFT +\(formatCash(Int(engine.player.activeDriftScore)))" : "DRIFT!")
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
                                .foregroundStyle(engine.currentSpeedMPH >= 110 ? Color(hex: "#FF5E9C") : Color(hex: "#3FF2FF"))
                            Text("MPH")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.65))
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(hudPanelBackground(borderHex: engine.currentVehicle?.nitroActive == true ? "#3FF2FF" : "#FF5E9C"))

                    HStack(spacing: 7) {
                        controlChip("WASD", "Drive")
                        controlChip("Shift", "Nitro")
                        controlChip("Space", "Drift")
                        controlChip("J", "Fire")
                        controlChip("G", "Swap Car")
                        controlChip("V", "Cam")
                        controlChip("N", "Night")
                        controlChip("M", "Radio")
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

            VStack(spacing: 20) {
                HStack(spacing: 9) {
                    AtelierAstraMark(size: 28)
                    Text("ATELIER ASTRA PRESENTS")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .tracking(2.4)
                        .foregroundStyle(Color(hex: "#3FF2FF"))
                }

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

                    Text("RETRO 3D BAMBERG ALTSTADT · ALTES RATHAUS · DOM · NITRO SANDBOX")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(Color.white.opacity(0.86))
                }

                Button {
                    engine.startGame()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 15, weight: .bold))
                        Text("CRUISE BAMBERG")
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

                HStack(spacing: 10) {
                    controlChip("WASD", "Drive")
                    controlChip("Shift", "Nitro")
                    controlChip("Space", "Drift")
                    controlChip("J / 1-3", "Weapons")
                    controlChip("N", "Day/Night")
                    controlChip("M", "3 Radios")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(hudPanelBackground(borderHex: "#3FF2FF"))

                if engine.player.highScore > 0 {
                    Text("HIGH SCORE \(formatCash(engine.player.highScore))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(hex: "#FFB45E"))
                }

                Text("Calm things, carefully made — except when drifting past Altes Rathaus at 150 MPH.")
                    .font(.system(size: 11.5, design: .serif))
                    .italic()
                    .foregroundStyle(Color.white.opacity(0.58))
            }
            .padding(34)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color(hex: "#070B12").opacity(0.82))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color(hex: "#FF5E9C").opacity(0.75), Color(hex: "#3FF2FF").opacity(0.75)],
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

    // MARK: - Classic Retro WASTED / BUSTED Overlay

    private func endStateOverlay(isBusted: Bool) -> some View {
        let title = isBusted ? "BUSTED" : "WASTED"
        let accent = isBusted ? "#3FF2FF" : "#FF5A64"
        let subtitle = isBusted
            ? "VCPD IMPOUNDED YOUR RIDE · 15% BAIL FEE"
            : "PATCHED UP AT OCEAN VIEW MEDICAL · 15% BILL"

        return ZStack {
            Color(hex: "#070B12").opacity(0.68).ignoresSafeArea()

            VStack(spacing: 16) {
                Text(title)
                    .font(.system(size: 64, weight: .black, design: .rounded))
                    .italic()
                    .foregroundStyle(Color(hex: accent))
                    .shadow(color: Color(hex: accent).opacity(0.75), radius: 22)

                Text(subtitle)
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.85))

                HStack(spacing: 18) {
                    Text("SCORE \(formatCash(engine.player.score))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(hex: "#2FD38F"))
                    Text("CHAOS \(engine.player.chaosCount)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(hex: "#FFB45E"))
                }

                Button {
                    engine.startGame()
                } label: {
                    Text("BACK IN BAMBERG  [ENTER]")
                        .font(.system(size: 13, weight: .black, design: .monospaced))
                        .foregroundStyle(Color(hex: "#070B12"))
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(Color(hex: accent)))
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            .padding(32)
            .background(hudPanelBackground(borderHex: accent))
        }
    }

    // MARK: - HUD Helpers

    private func hudMeterBar(label: String, ratio: Double, colors: [Color]) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 8.5, weight: .black, design: .monospaced))
                .foregroundStyle(colors.first ?? .white)
                .frame(width: 24, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14))
                    Capsule()
                        .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(3, g.size.width * min(1, max(0, ratio))))
                }
            }
            .frame(width: 118, height: 5.5)
        }
    }

    private func hudPanelBackground(borderHex: String) -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color(hex: "#070B12").opacity(0.82))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color(hex: borderHex).opacity(0.48), lineWidth: 1.1)
            )
            .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
    }

    private func hudTogglePill(icon: String, label: String, active: Bool, tintHex: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                Text(label)
                    .font(.system(size: 10, weight: .black, design: .monospaced))
            }
            .foregroundStyle(active ? Color(hex: tintHex) : Color.white.opacity(0.5))
            .padding(.horizontal, 9.5)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(Color(hex: "#070B12").opacity(0.82))
                    .overlay(
                        Capsule()
                            .strokeBorder(active ? Color(hex: tintHex).opacity(0.65) : Color.white.opacity(0.16), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func controlChip(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 9.5, weight: .black, design: .monospaced))
                .foregroundStyle(Color(hex: "#070B12"))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: "#3FF2FF")))
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.82))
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

    // MARK: - NSEvent Monitors (KeyDown + KeyUp + Shift FlagsChanged)

    private func installKeyMonitors() {
        guard downMonitor == nil,
              !CommandLine.arguments.contains("--export-screenshots"),
              !CommandLine.arguments.contains("--playtest") else { return }
        downMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if engine.handleKeyDown(event) { return nil }
            return event
        }
        upMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { event in
            engine.handleKeyUp(event)
            return event
        }
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            engine.handleFlagsChanged(event)
            return event
        }
    }

    private func removeKeyMonitors() {
        if let m = downMonitor { NSEvent.removeMonitor(m); downMonitor = nil }
        if let m = upMonitor { NSEvent.removeMonitor(m); upMonitor = nil }
        if let m = flagsMonitor { NSEvent.removeMonitor(m); flagsMonitor = nil }
        engine.clearInputs()
    }
}

// MARK: - 16-Bit Radar Minimap

private struct ViceRadarMinimap: View {
    let engine: ViceGameEngine

    var body: some View {
        let _ = engine.frameTick
        Canvas { ctx, size in
            // Live player-centered 1-to-1 Bamberg GPS window (±420 real meters around the player!)
            let halfSpan = 420.0 * CityWorld.meterScale
            let cx = engine.player.pos.x
            let cy = engine.player.pos.y
            let minX = cx - halfSpan
            let minY = cy - halfSpan
            let span = halfSpan * 2.0

            func pt(_ v: Vec2) -> CGPoint {
                CGPoint(
                    x: (v.x - minX) / span * size.width,
                    y: (v.y - minY) / span * size.height
                )
            }

            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: "#101E2B")))

            // Real Bamberg Parks (emerald)
            for pk in engine.world.parks where pk.points.count >= 3 {
                var p = Path()
                for (i, v) in pk.points.enumerated() {
                    if i == 0 { p.move(to: pt(v)) } else { p.addLine(to: pt(v)) }
                }
                p.closeSubpath()
                ctx.fill(p, with: .color(Color(hex: "#2B7A54").opacity(0.50)))
            }

            // BOTH Real Arms of the Regnitz River!
            for ring in engine.world.waterPolygons where ring.count >= 3 {
                var p = Path()
                for (i, v) in ring.enumerated() {
                    if i == 0 { p.move(to: pt(v)) } else { p.addLine(to: pt(v)) }
                }
                p.closeSubpath()
                ctx.fill(p, with: .color(Color(hex: "#1CA8BE").opacity(0.80)))
            }
            for wl in engine.world.riverPolylines where wl.count >= 2 {
                var rp = Path()
                for (i, v) in wl.enumerated() {
                    if i == 0 { rp.move(to: pt(v)) } else { rp.addLine(to: pt(v)) }
                }
                ctx.stroke(rp, with: .color(Color(hex: "#3FF2FF").opacity(0.45)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }

            // Real 1,477 Bamberg OSM Street Segments (major roads brighter & thicker like Google Maps!)
            let viewRect = CGRect(x: minX - 150, y: minY - 150, width: span + 300, height: span + 300)
            for road in engine.world.roads where road.points.count >= 2 && road.bounds.intersects(viewRect) {
                var sp = Path()
                for (i, v) in road.points.enumerated() {
                    if i == 0 { sp.move(to: pt(v)) } else { sp.addLine(to: pt(v)) }
                }
                let isMajor = road.kind == "primary" || road.kind == "secondary" || road.kind == "tertiary"
                ctx.stroke(
                    sp,
                    with: .color(isMajor ? Color(hex: "#FFE3A3").opacity(0.65) : Color.white.opacity(0.28)),
                    lineWidth: isMajor ? 2.1 : 1.05
                )
            }

            // Pay 'n' Spray dot (amber)
            let sp = pt(Vec2(x: CityWorld.sprayShopRect.midX, y: CityWorld.sprayShopRect.midY))
            ctx.fill(Path(ellipseIn: CGRect(x: sp.x - 3.5, y: sp.y - 3.5, width: 7, height: 7)), with: .color(Color(hex: "#FFB45E")))

            // Golden Atelier Astra Trophies at Bamberg landmarks
            for pk in engine.pickups where pk.kind == .astraTrophy && !pk.collectedForever {
                let p = pt(pk.pos)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.8, y: p.y - 1.8, width: 3.6, height: 3.6)), with: .color(Color(hex: "#FFB45E")))
            }

            for t in engine.speedTraps {
                let p = pt(t.pos)
                ctx.fill(Path(CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4)), with: .color(Color(hex: "#FF5E9C")))
            }

            if let m = engine.activeMission {
                let mp = pt(m.targetPos)
                let clamped = CGPoint(x: max(6, min(size.width - 6, mp.x)), y: max(6, min(size.height - 6, mp.y)))
                let r = 4.0 + 2.0 * sin(engine.worldTime * 6.0)
                ctx.fill(Path(ellipseIn: CGRect(x: clamped.x - r, y: clamped.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: "#3FF2FF")))
            }

            let flashRed = sin(engine.worldTime * 14.0) >= 0
            for v in engine.vehicles where v.isPoliceAI && !v.isWrecked {
                let cp = pt(v.pos)
                ctx.fill(
                    Path(ellipseIn: CGRect(x: cp.x - 3, y: cp.y - 3, width: 6, height: 6)),
                    with: .color(flashRed ? Color(hex: "#FF3B5C") : Color(hex: "#2B9BFF"))
                )
            }

            if engine.chopper.active {
                let hp = pt(engine.chopper.pos)
                ctx.fill(Path(CGRect(x: hp.x - 4.5, y: hp.y - 1.2, width: 9, height: 2.4)), with: .color(.white))
                ctx.fill(Path(CGRect(x: hp.x - 1.2, y: hp.y - 4.5, width: 2.4, height: 9)), with: .color(Color(hex: "#3FF2FF")))
            }

            // Player triangle centered on radar!
            let pp = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            var pCtx = ctx
            pCtx.translateBy(x: pp.x, y: pp.y)
            pCtx.rotate(by: .radians(engine.player.angle))
            var arrow = Path()
            arrow.move(to: CGPoint(x: 6.0, y: 0))
            arrow.addLine(to: CGPoint(x: -4.2, y: -3.8))
            arrow.addLine(to: CGPoint(x: -4.2, y: 3.8))
            arrow.closeSubpath()
            pCtx.fill(arrow, with: .color(.white))
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

// MARK: - Subtle Retro CRT Scanlines

private struct NitroSpeedLinesOverlay: View {
    let time: Double
    let intense: Bool

    var body: some View {
        Canvas { ctx, size in
            let cx = size.width * 0.5
            let cy = size.height * 0.5
            let maxR = hypot(cx, cy)
            let count = intense ? 28 : 16
            let col = intense ? Color(hex: "#3FF2FF") : Color.white
            for i in 0..<count {
                let ang = (Double(i) / Double(count)) * 2.0 * .pi + sin(time * 8.0 + Double(i)) * 0.03
                let inner = maxR * (intense ? 0.66 : 0.78) + sin(time * 24.0 + Double(i) * 1.7) * 18.0
                var p = Path()
                p.move(to: CGPoint(x: cx + cos(ang) * inner, y: cy + sin(ang) * inner))
                p.addLine(to: CGPoint(x: cx + cos(ang) * (maxR + 10), y: cy + sin(ang) * (maxR + 10)))
                ctx.stroke(p, with: .color(col.opacity(intense ? 0.22 : 0.11)), lineWidth: intense ? 1.8 : 1.1)
            }
        }
        .ignoresSafeArea()
    }
}

private struct CRTScanlineOverlay: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(Color.black.opacity(0.08)))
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
                win.isMovableByWindowBackground = true
                win.backgroundColor = NSColor(red: 7.0/255.0, green: 11.0/255.0, blue: 18.0/255.0, alpha: 1.0)
                win.makeKeyAndOrderFront(nil)
                NSApplication.shared.activate(ignoringOtherApps: true)
            }
        }
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
