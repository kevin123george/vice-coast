import SwiftUI

/// 60fps 16-Bit Sunny / Sunset / Neon Night Vice Beach Top-Down 2.5D Canvas Renderer
struct ViceWorldCanvasView: View {
    let engine: ViceGameEngine

    var body: some View {
        let _ = engine.frameTick
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let zoom = engine.cameraZoom
            let tod = engine.timeOfDay
            let isNight = tod == .neonNight
            let isSunset = tod == .sunset
            let lightsOn = isNight || isSunset

            let shakeX = engine.screenShake > 0.1 ? Double.random(in: -engine.screenShake...engine.screenShake) : 0
            let shakeY = engine.screenShake > 0.1 ? Double.random(in: -engine.screenShake...engine.screenShake) : 0
            let cam = Vec2(x: engine.cameraPos.x + shakeX, y: engine.cameraPos.y + shakeY)

            func toScreen(_ p: Vec2) -> CGPoint {
                CGPoint(
                    x: (p.x - cam.x) * zoom + w * 0.5,
                    y: (p.y - cam.y) * zoom + h * 0.5
                )
            }

            func toScreenRect(_ r: CGRect) -> CGRect {
                CGRect(
                    x: (r.origin.x - cam.x) * zoom + w * 0.5,
                    y: (r.origin.y - cam.y) * zoom + h * 0.5,
                    width: r.width * zoom,
                    height: r.height * zoom
                )
            }

            // 1. Base tropical turf & city sidewalk palette per Time of Day
            let turfHex = isNight ? "#0B1922" : (isSunset ? "#2B4646" : "#2C5E54")
            let sidewalkHex = isNight ? "#262B3A" : (isSunset ? "#B89B8C" : "#D4C6B2")
            let boardwalkHex = isNight ? "#33282E" : (isSunset ? "#A8745B" : "#C89D70")
            let roadHex = isNight ? "#121622" : (isSunset ? "#232535" : "#2B303E")
            let intersectionHex = isNight ? "#161B2A" : (isSunset ? "#292B3D" : "#313747")

            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: turfHex)))

            let cityBase = toScreenRect(CGRect(x: 110, y: 110, width: CityWorld.boardwalkX - 110, height: CityWorld.height - 220))
            ctx.fill(Path(cityBase), with: .color(Color(hex: sidewalkHex)))

            // 2. Golden / Sunset / Midnight Beach, Boardwalk & Animated Atlantic Surf
            let boardwalkRect = toScreenRect(CGRect(x: CityWorld.boardwalkX, y: 0, width: CityWorld.beachSandX - CityWorld.boardwalkX, height: CityWorld.height))
            ctx.fill(Path(boardwalkRect), with: .color(Color(hex: boardwalkHex)))

            let sandColors: [Color] = isNight
                ? [Color(hex: "#272C3D"), Color(hex: "#1B2233")]
                : (isSunset ? [Color(hex: "#E8A87C"), Color(hex: "#D68268")] : [Color(hex: "#F8DFA6"), Color(hex: "#F2C97D")])
            let sandRect = toScreenRect(CGRect(x: CityWorld.beachSandX, y: 0, width: CityWorld.oceanWaterX - CityWorld.beachSandX + 40, height: CityWorld.height))
            ctx.fill(
                Path(sandRect),
                with: .linearGradient(
                    Gradient(colors: sandColors),
                    startPoint: CGPoint(x: sandRect.minX, y: 0),
                    endPoint: CGPoint(x: sandRect.maxX, y: 0)
                )
            )

            let waveShift = sin(engine.worldTime * 2.1) * 14.0
            let waterColors: [Color] = isNight
                ? [Color(hex: "#165C7A"), Color(hex: "#0A2A43"), Color(hex: "#051121")]
                : (isSunset ? [Color(hex: "#35B8C8"), Color(hex: "#2D5F8A"), Color(hex: "#2B2654")] : [Color(hex: "#3FF2FF"), Color(hex: "#19B5C9"), Color(hex: "#0D6E8A")])
            let waterRect = toScreenRect(CGRect(x: CityWorld.oceanWaterX + waveShift, y: 0, width: 650, height: CityWorld.height))
            ctx.fill(
                Path(waterRect),
                with: .linearGradient(
                    Gradient(colors: waterColors),
                    startPoint: CGPoint(x: waterRect.minX, y: 0),
                    endPoint: CGPoint(x: waterRect.maxX, y: 0)
                )
            )

            var foamPath = Path()
            for yStep in stride(from: 0.0, through: CityWorld.height, by: 48.0) {
                let fx = CityWorld.oceanWaterX + waveShift + sin(yStep * 0.025 + engine.worldTime * 2.4) * 9.0
                let pt = toScreen(Vec2(x: fx, y: yStep))
                if yStep == 0 { foamPath.move(to: pt) } else { foamPath.addLine(to: pt) }
            }
            ctx.stroke(
                foamPath,
                with: .color(isNight ? Color(hex: "#3FF2FF").opacity(0.65) : Color.white.opacity(0.75)),
                style: StrokeStyle(lineWidth: 6 * zoom, lineCap: .round)
            )

            // 3. Asphalt Avenues & Dashed Yellow Centerlines
            let halfR = CityWorld.roadWidth * 0.5
            for rx in CityWorld.verticalRoadXs {
                let r = toScreenRect(CGRect(x: rx - halfR, y: 176, width: CityWorld.roadWidth, height: CityWorld.height - 352))
                ctx.fill(Path(r), with: .color(Color(hex: roadHex)))
                var dash = Path()
                dash.move(to: toScreen(Vec2(x: rx, y: 200)))
                dash.addLine(to: toScreen(Vec2(x: rx, y: CityWorld.height - 200)))
                ctx.stroke(dash, with: .color(Color(hex: "#FFD15C").opacity(isNight ? 0.55 : 0.75)), style: StrokeStyle(lineWidth: 2.8 * zoom, dash: [16 * zoom, 14 * zoom]))
            }
            for ry in CityWorld.horizontalRoadYs {
                let r = toScreenRect(CGRect(x: 176, y: ry - halfR, width: 1868, height: CityWorld.roadWidth))
                ctx.fill(Path(r), with: .color(Color(hex: roadHex)))
                var dash = Path()
                dash.move(to: toScreen(Vec2(x: 200, y: ry)))
                dash.addLine(to: toScreen(Vec2(x: 2020, y: ry)))
                ctx.stroke(dash, with: .color(Color(hex: "#FFD15C").opacity(isNight ? 0.55 : 0.75)), style: StrokeStyle(lineWidth: 2.8 * zoom, dash: [16 * zoom, 14 * zoom]))
            }

            for rx in CityWorld.verticalRoadXs {
                for ry in CityWorld.horizontalRoadYs {
                    let sq = toScreenRect(CGRect(x: rx - halfR, y: ry - halfR, width: CityWorld.roadWidth, height: CityWorld.roadWidth))
                    ctx.fill(Path(sq), with: .color(Color(hex: intersectionHex)))
                    for sIdx in -2...2 {
                        let off = Double(sIdx) * 18.0
                        let bar = toScreenRect(CGRect(x: rx + off - 4, y: ry - halfR - 8, width: 8, height: 14))
                        ctx.fill(Path(bar), with: .color(Color.white.opacity(isNight ? 0.28 : 0.45)))
                    }
                }
            }

            // 4. Pay 'n' Spray Garage Bay
            let sprayR = toScreenRect(CityWorld.sprayShopRect)
            ctx.fill(Path(roundedRect: sprayR, cornerRadius: 8 * zoom), with: .color(Color(hex: "#141D2E")))
            ctx.stroke(Path(roundedRect: sprayR, cornerRadius: 8 * zoom), with: .color(Color(hex: "#FFB45E")), lineWidth: (isNight ? 4.2 : 3.0) * zoom)
            ctx.draw(
                Text("PAY 'N' SPRAY").font(.system(size: max(8, 12 * zoom), weight: .black, design: .monospaced)).foregroundStyle(Color(hex: "#FFB45E")),
                at: CGPoint(x: sprayR.midX, y: sprayR.midY - 8 * zoom)
            )
            ctx.draw(
                Text("REPAIR · STARS · NITRO").font(.system(size: max(7, 8 * zoom), weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: "#3FF2FF")),
                at: CGPoint(x: sprayR.midX, y: sprayR.midY + 10 * zoom)
            )

            // 5. Speed Trap Radar Gates & Stunt Ramps
            for trap in engine.speedTraps {
                let pulse = 0.55 + 0.45 * sin(engine.worldTime * 6.0)
                let rect = trap.isVerticalRoad
                    ? toScreenRect(CGRect(x: trap.pos.x - 56, y: trap.pos.y - 6, width: 112, height: 12))
                    : toScreenRect(CGRect(x: trap.pos.x - 6, y: trap.pos.y - 56, width: 12, height: 112))
                ctx.fill(Path(rect), with: .color(Color(hex: "#FF5E9C").opacity((isNight ? 0.85 : 0.65) * pulse)))
                ctx.draw(
                    Text("⚡ \(trap.targetMPH) MPH").font(.system(size: max(8, 10 * zoom), weight: .heavy, design: .monospaced)).foregroundStyle(Color(hex: "#3FF2FF")),
                    at: toScreen(Vec2(x: trap.pos.x, y: trap.pos.y - (trap.isVerticalRoad ? 18 : 68)))
                )
            }

            for ramp in engine.stuntRamps {
                let rr = toScreenRect(ramp.rect)
                ctx.fill(Path(roundedRect: rr, cornerRadius: 5 * zoom), with: .color(Color(hex: "#FFB45E").opacity(isNight ? 0.92 : 0.88)))
                ctx.stroke(Path(roundedRect: rr, cornerRadius: 5 * zoom), with: .color(isNight ? Color(hex: "#3FF2FF") : Color(hex: "#101622")), lineWidth: 2 * zoom)
                ctx.draw(
                    Text("▲ STUNT").font(.system(size: max(7, 9.5 * zoom), weight: .black, design: .monospaced)).foregroundStyle(Color(hex: "#0D1320")),
                    at: CGPoint(x: rr.midX, y: rr.midY)
                )
            }

            // 6. Persistent Tire Skid Marks
            for skid in engine.skidMarks {
                var p = Path()
                p.move(to: toScreen(skid.from))
                p.addLine(to: toScreen(skid.to))
                ctx.stroke(p, with: .color(Color.black.opacity(skid.alpha)), lineWidth: 3.2 * zoom)
            }

            // 7. Streetlamp Ground Light Pools (Sunset & Neon Night!)
            if lightsOn {
                let poolOpacity = isNight ? 0.24 : 0.12
                for prop in engine.streetProps where prop.kind == .streetLamp && prop.intact {
                    let sp = toScreen(prop.pos)
                    guard sp.x > -120 && sp.x < w + 120 && sp.y > -120 && sp.y < h + 120 else { continue }
                    let r = 82.0 * zoom
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: sp.x - r, y: sp.y - r, width: r * 2, height: r * 2)),
                        with: .radialGradient(
                            Gradient(colors: [Color(hex: prop.colorHex).opacity(poolOpacity), .clear]),
                            center: sp,
                            startRadius: 4 * zoom,
                            endRadius: r
                        )
                    )
                }
            }

            // 8. Pulsing Active Mission Beacon
            if let mission = engine.activeMission, engine.screenState == .playing {
                let center = toScreen(mission.targetPos)
                let pulse = 0.72 + 0.28 * sin(engine.worldTime * 5.2)
                let ringR = 34.0 * zoom * pulse
                let beaconColor = mission.stage == 1 ? Color(hex: "#FFB45E") : Color(hex: "#3FF2FF")
                ctx.fill(
                    Path(ellipseIn: CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2)),
                    with: .color(beaconColor.opacity(0.26))
                )
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2)),
                    with: .color(beaconColor),
                    lineWidth: 3.0 * zoom
                )
            }

            // 9. Destructible Street Props (Hydrants, Lamps, Beach Umbrellas, Crates)
            for prop in engine.streetProps {
                let sp = toScreen(prop.pos)
                guard sp.x > -60 && sp.x < w + 60 && sp.y > -60 && sp.y < h + 60 else { continue }
                drawStreetProp(ctx: &ctx, prop: prop, at: sp, zoom: zoom, lightsOn: lightsOn, time: engine.worldTime)
            }

            // 10. Pedestrians
            for ped in engine.pedestrians {
                let sp = toScreen(ped.pos)
                guard sp.x > -40 && sp.x < w + 40 && sp.y > -40 && sp.y < h + 40 else { continue }
                drawPedestrian(ctx: &ctx, pos: sp, angle: ped.angle, stride: ped.stridePhase, shirt: Color(hex: ped.shirtHex), hair: Color(hex: ped.hairHex), zoom: zoom)
            }

            // 11. Vehicles (sorted by heightZ; includes headlights, sirens, nitro flames!)
            let sortedVehicles = engine.vehicles.sorted { $0.heightZ < $1.heightZ }
            for v in sortedVehicles {
                let sp = toScreen(v.pos)
                guard sp.x > -180 && sp.x < w + 180 && sp.y > -180 && sp.y < h + 180 else { continue }
                drawVehicle(ctx: &ctx, v: v, screenPos: sp, zoom: zoom, time: engine.worldTime, lightsOn: lightsOn, isNight: isNight)
            }

            // 12. On-Foot Player (with held weapon indicator!)
            if engine.player.vehicleID == nil && engine.screenState == .playing {
                drawPedestrian(
                    ctx: &ctx,
                    pos: toScreen(engine.player.pos),
                    angle: engine.player.angle,
                    stride: engine.player.stridePhase,
                    shirt: Color(hex: "#3FF2FF"),
                    hair: Color(hex: "#FFB45E"),
                    zoom: zoom * 1.14,
                    weaponAccent: Color(hex: engine.player.weapon.accentHex)
                )
            }

            // 13. Arcade Projectiles (Plasma Bolts, Neon Rockets, Bouncing Grenades)
            for pr in engine.projectiles {
                let sp = toScreen(pr.pos)
                switch pr.kind {
                case .blaster:
                    var pCtx = ctx
                    pCtx.translateBy(x: sp.x, y: sp.y)
                    pCtx.rotate(by: .radians(atan2(pr.vel.y, pr.vel.x)))
                    let bolt = CGRect(x: -9 * zoom, y: -2.2 * zoom, width: 18 * zoom, height: 4.4 * zoom)
                    pCtx.fill(Path(roundedRect: bolt, cornerRadius: 2 * zoom), with: .color(Color(hex: "#3FF2FF")))
                    pCtx.fill(Path(roundedRect: bolt.insetBy(dx: 3 * zoom, dy: 1 * zoom), cornerRadius: 1 * zoom), with: .color(.white))
                case .rocket:
                    var pCtx = ctx
                    pCtx.translateBy(x: sp.x, y: sp.y)
                    pCtx.rotate(by: .radians(atan2(pr.vel.y, pr.vel.x)))
                    let body = CGRect(x: -10 * zoom, y: -3.8 * zoom, width: 20 * zoom, height: 7.6 * zoom)
                    pCtx.fill(Path(roundedRect: body, cornerRadius: 3 * zoom), with: .color(Color(hex: "#FF5E9C")))
                    let tip = CGRect(x: 6 * zoom, y: -2.5 * zoom, width: 6 * zoom, height: 5 * zoom)
                    pCtx.fill(Path(ellipseIn: tip), with: .color(.white))
                case .grenade:
                    let sh = 5.0 * zoom
                    ctx.fill(Path(ellipseIn: CGRect(x: sp.x - sh + pr.heightZ * 0.3 * zoom, y: sp.y - sh + pr.heightZ * 0.3 * zoom, width: sh * 2, height: sh * 2)), with: .color(Color.black.opacity(0.32)))
                    let gr = (5.5 + pr.heightZ * 0.08) * zoom
                    ctx.fill(Path(ellipseIn: CGRect(x: sp.x - gr, y: sp.y - gr, width: gr * 2, height: gr * 2)), with: .color(Color(hex: "#FFB45E")))
                    ctx.stroke(Path(ellipseIn: CGRect(x: sp.x - gr, y: sp.y - gr, width: gr * 2, height: gr * 2)), with: .color(.white), lineWidth: 1.5 * zoom)
                }
            }

            // 14. Expanding Explosion Shockwaves
            for ex in engine.explosions {
                let sp = toScreen(ex.pos)
                let alpha = max(0, ex.life / max(0.01, ex.maxLife))
                let r = ex.radius * zoom
                ctx.fill(
                    Path(ellipseIn: CGRect(x: sp.x - r, y: sp.y - r, width: r * 2, height: r * 2)),
                    with: .radialGradient(
                        Gradient(colors: [Color.white.opacity(alpha * 0.65), Color(hex: ex.colorHex).opacity(alpha * 0.55), .clear]),
                        center: sp,
                        startRadius: 2,
                        endRadius: r
                    )
                )
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: sp.x - r, y: sp.y - r, width: r * 2, height: r * 2)),
                    with: .color(Color(hex: ex.colorHex).opacity(alpha * 0.9)),
                    lineWidth: max(1.5, 4.5 * alpha * zoom)
                )
            }

            // 15. Particles (Drift smoke, hydrant water geysers, fire, sparks, nitro flames!)
            for pt in engine.particles {
                let sp = toScreen(pt.pos)
                let alpha = max(0, pt.life / max(0.01, pt.maxLife))
                let sz = pt.size * zoom
                ctx.fill(
                    Path(ellipseIn: CGRect(x: sp.x - sz * 0.5, y: sp.y - sz * 0.5, width: sz, height: sz)),
                    with: .color(Color(hex: pt.colorHex).opacity(alpha))
                )
            }

            // 16. True GTA 2.5D Parallax Art-Deco Buildings (with blazing Neon Night trim!)
            for b in engine.world.buildings {
                drawBuilding25D(ctx: &ctx, b: b, cam: cam, size: size, zoom: zoom, tod: tod)
            }

            // 17. Swaying 16-Bit Palm Trees
            for palm in engine.world.palms {
                let sp = toScreen(palm.pos)
                guard sp.x > -80 && sp.x < w + 80 && sp.y > -80 && sp.y < h + 80 else { continue }
                drawPalmTree(ctx: &ctx, at: sp, radius: palm.radius * zoom, time: engine.worldTime, phase: palm.phase, zoom: zoom, isNight: isNight)
            }

            // 18. Overhead VCPD Police Chopper & Sweeping Searchlight (★4-5!)
            if engine.chopper.active {
                drawPoliceChopper(
                    ctx: &ctx,
                    chopper: engine.chopper,
                    pos: toScreen(engine.chopper.pos),
                    spot: toScreen(engine.chopper.spotlightPos),
                    zoom: zoom,
                    isNight: isNight
                )
            }

            // 19. Subtle Sunset / Neon Night Atmospheric Color Grade
            if isSunset {
                ctx.fill(
                    Path(CGRect(origin: .zero, size: size)),
                    with: .linearGradient(
                        Gradient(colors: [Color(hex: "#FF5E9C").opacity(0.11), Color(hex: "#FFB45E").opacity(0.09)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: w, y: h)
                    )
                )
            } else if isNight {
                ctx.fill(
                    Path(CGRect(origin: .zero, size: size)),
                    with: .radialGradient(
                        Gradient(colors: [.clear, Color(hex: "#060B18").opacity(0.32)]),
                        center: CGPoint(x: w * 0.5, y: h * 0.5),
                        startRadius: min(w, h) * 0.25,
                        endRadius: max(w, h) * 0.72
                    )
                )
            }

            // 20. Directional Mission Arrow at Screen Edge
            if let mission = engine.activeMission, engine.screenState == .playing {
                let targetScreen = toScreen(mission.targetPos)
                let margin: CGFloat = 54
                if targetScreen.x < margin || targetScreen.x > w - margin || targetScreen.y < margin || targetScreen.y > h - margin {
                    let ang = atan2(targetScreen.y - h * 0.5, targetScreen.x - w * 0.5)
                    let edgeR = min(w, h) * 0.40
                    let ax = w * 0.5 + cos(ang) * edgeR
                    let ay = h * 0.5 + sin(ang) * edgeR
                    var arrowCtx = ctx
                    arrowCtx.translateBy(x: ax, y: ay)
                    arrowCtx.rotate(by: .radians(ang))
                    var tri = Path()
                    tri.move(to: CGPoint(x: 15, y: 0))
                    tri.addLine(to: CGPoint(x: -10, y: -9))
                    tri.addLine(to: CGPoint(x: -6, y: 0))
                    tri.addLine(to: CGPoint(x: -10, y: 9))
                    tri.closeSubpath()
                    let col = mission.stage == 1 ? Color(hex: "#FFB45E") : Color(hex: "#3FF2FF")
                    arrowCtx.fill(tri, with: .color(col))
                    arrowCtx.stroke(tri, with: .color(Color(hex: "#070B12")), lineWidth: 1.5)
                }
            }

            // 21. Speed-Trap Camera Flash Overlay
            if engine.speedFlashAlpha > 0.01 {
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color.white.opacity(engine.speedFlashAlpha * 0.55)))
            }
        }
        .ignoresSafeArea()
    }

    // MARK: - Drawing Primitives

    private func drawStreetProp(ctx: inout GraphicsContext, prop: StreetProp, at p: CGPoint, zoom: Double, lightsOn: Bool, time: Double) {
        switch prop.kind {
        case .umbrella:
            let r = (prop.intact ? 18.0 : 14.0) * zoom
            let alpha = prop.intact ? 1.0 : 0.72
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - r + 4 * zoom, y: p.y - r + 5 * zoom, width: r * 2, height: r * 2)), with: .color(Color.black.opacity(0.22 * alpha)))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: prop.colorHex).opacity(alpha)))
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.45, y: p.y - r * 0.45, width: r * 0.9, height: r * 0.9)), with: .color(Color(hex: prop.stripeHex).opacity(alpha)))

        case .hydrant:
            if prop.intact {
                let r = 6.5 * zoom
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r + 2 * zoom, y: p.y - r + 2.5 * zoom, width: r * 2, height: r * 2)), with: .color(Color.black.opacity(0.28)))
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: "#FF4258")))
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.4, y: p.y - r * 0.4, width: r * 0.8, height: r * 0.8)), with: .color(Color(hex: "#FFD15C")))
            } else if prop.sprayTimer > 0 {
                let pulse = 10.0 + sin(time * 24.0) * 4.0
                let r = pulse * zoom
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: "#3FF2FF").opacity(0.55)))
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.45, y: p.y - r * 0.45, width: r * 0.9, height: r * 0.9)), with: .color(.white))
            }

        case .streetLamp:
            if prop.intact {
                let r = 5.5 * zoom
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: "#232B3B")))
                let bulbColor = lightsOn ? Color(hex: prop.colorHex) : Color(hex: "#D8E4F0")
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.65, y: p.y - r * 0.65, width: r * 1.3, height: r * 1.3)), with: .color(bulbColor))
            } else {
                var lCtx = ctx
                lCtx.translateBy(x: p.x, y: p.y)
                lCtx.rotate(by: .radians(prop.angle))
                lCtx.fill(Path(CGRect(x: -11 * zoom, y: -2 * zoom, width: 22 * zoom, height: 4 * zoom)), with: .color(Color(hex: "#58657A").opacity(0.7)))
            }

        case .neonCrate:
            if prop.intact {
                let sz = 18.0 * zoom
                let r = CGRect(x: p.x - sz * 0.5, y: p.y - sz * 0.5, width: sz, height: sz)
                ctx.fill(Path(roundedRect: r.offsetBy(dx: 3 * zoom, dy: 3 * zoom), cornerRadius: 3 * zoom), with: .color(Color.black.opacity(0.28)))
                ctx.fill(Path(roundedRect: r, cornerRadius: 3 * zoom), with: .color(Color(hex: "#26324A")))
                ctx.stroke(Path(roundedRect: r, cornerRadius: 3 * zoom), with: .color(Color(hex: prop.colorHex)), lineWidth: 1.8 * zoom)
                ctx.fill(Path(r.insetBy(dx: 5.5 * zoom, dy: 5.5 * zoom)), with: .color(Color(hex: prop.stripeHex)))
            }
        }
    }

    private func drawBuilding25D(ctx: inout GraphicsContext, b: BuildingBlock, cam: Vec2, size: CGSize, zoom: Double, tod: TimeOfDay) {
        let w = size.width
        let h = size.height
        let isNight = tod == .neonNight
        let baseRect = CGRect(
            x: (b.rect.origin.x - cam.x) * zoom + w * 0.5,
            y: (b.rect.origin.y - cam.y) * zoom + h * 0.5,
            width: b.rect.width * zoom,
            height: b.rect.height * zoom
        )
        guard baseRect.maxX > -160 && baseRect.minX < w + 160 && baseRect.maxY > -160 && baseRect.minY < h + 160 else { return }

        let centerOffsetX = (baseRect.midX - w * 0.5) / max(1, w)
        let centerOffsetY = (baseRect.midY - h * 0.5) / max(1, h)
        let parX = centerOffsetX * b.height * 0.85 * zoom
        let parY = centerOffsetY * b.height * 0.85 * zoom
        let roofScale = 1.0 + (b.height * 0.0016)
        let roofW = baseRect.width * roofScale
        let roofH = baseRect.height * roofScale
        let roofRect = CGRect(
            x: baseRect.midX - roofW * 0.5 + parX,
            y: baseRect.midY - roofH * 0.5 + parY,
            width: roofW,
            height: roofH
        )

        let shadowShift: Double = tod == .sunset ? 18.0 : 12.0
        let shadowRect = baseRect.offsetBy(dx: shadowShift * zoom, dy: (shadowShift + 2) * zoom)
        ctx.fill(Path(shadowRect), with: .color(Color.black.opacity(isNight ? 0.42 : 0.24)))

        let wallColor = isNight ? Color(hex: "#121827") : Color(hex: b.wallHex)
        let wallShade = Color.black.opacity(isNight ? 0.32 : 0.18)

        func drawQuad(_ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, _ p4: CGPoint, shaded: Bool) {
            var q = Path()
            q.move(to: p1); q.addLine(to: p2); q.addLine(to: p3); q.addLine(to: p4); q.closeSubpath()
            ctx.fill(q, with: .color(wallColor))
            if shaded { ctx.fill(q, with: .color(wallShade)) }
        }

        let bTL = CGPoint(x: baseRect.minX, y: baseRect.minY)
        let bTR = CGPoint(x: baseRect.maxX, y: baseRect.minY)
        let bBR = CGPoint(x: baseRect.maxX, y: baseRect.maxY)
        let bBL = CGPoint(x: baseRect.minX, y: baseRect.maxY)

        let rTL = CGPoint(x: roofRect.minX, y: roofRect.minY)
        let rTR = CGPoint(x: roofRect.maxX, y: roofRect.minY)
        let rBR = CGPoint(x: roofRect.maxX, y: roofRect.maxY)
        let rBL = CGPoint(x: roofRect.minX, y: roofRect.maxY)

        drawQuad(bTL, bTR, rTR, rTL, shaded: false)
        drawQuad(bTR, bBR, rBR, rTR, shaded: true)
        drawQuad(bBR, bBL, rBL, rBR, shaded: true)
        drawQuad(bBL, bTL, rTL, rBL, shaded: false)

        // Rooftop deck (dimmed at night so neon pops!)
        ctx.fill(Path(roofRect), with: .color(Color(hex: b.roofHex)))
        if isNight {
            ctx.fill(Path(roofRect), with: .color(Color(hex: "#0A1020").opacity(0.66)))
        }
        let innerRoof = roofRect.insetBy(dx: 9 * zoom, dy: 9 * zoom)
        ctx.fill(Path(innerRoof), with: .color(Color.black.opacity(0.14)))

        // Neon trim — blazing outer glow in Neon Night!
        let neonCol = Color(hex: b.neonTrimHex)
        if isNight {
            ctx.stroke(Path(roofRect), with: .color(neonCol.opacity(0.32)), lineWidth: 8.0 * zoom)
            ctx.stroke(Path(roofRect), with: .color(neonCol), lineWidth: 2.6 * zoom)
        } else {
            ctx.stroke(Path(roofRect), with: .color(neonCol.opacity(0.88)), lineWidth: 2.2 * zoom)
        }

        if b.hasPool {
            let pool = CGRect(x: roofRect.midX - 28 * zoom, y: roofRect.midY - 14 * zoom, width: 56 * zoom, height: 28 * zoom)
            if isNight {
                ctx.fill(Path(roundedRect: pool.insetBy(dx: -5 * zoom, dy: -5 * zoom), cornerRadius: 8 * zoom), with: .color(Color(hex: "#3FF2FF").opacity(0.22)))
            }
            ctx.fill(Path(roundedRect: pool, cornerRadius: 5 * zoom), with: .color(Color(hex: "#3FF2FF")))
            ctx.stroke(Path(roundedRect: pool, cornerRadius: 5 * zoom), with: .color(Color.white.opacity(0.88)), lineWidth: 2 * zoom)
        }

        if let name = b.name {
            ctx.draw(
                Text(name)
                    .font(.system(size: max(8, 11.5 * zoom), weight: .black, design: .monospaced))
                    .foregroundStyle(isNight ? neonCol : Color.white.opacity(0.92)),
                at: CGPoint(x: roofRect.midX, y: b.hasPool ? roofRect.minY + 20 * zoom : roofRect.midY)
            )
        }
    }

    private func drawVehicle(ctx: inout GraphicsContext, v: Vehicle, screenPos: CGPoint, zoom: Double, time: Double, lightsOn: Bool, isNight: Bool) {
        let airborneScale = 1.0 + (v.heightZ / 160.0)
        let z = zoom * airborneScale
        let len = v.kind.length * z
        let wid = v.kind.width * z

        // 1. Headlight Cones & VCPD Siren Ground Glow (in Sunset & Neon Night!)
        if lightsOn && !v.isWrecked {
            var lCtx = ctx
            lCtx.translateBy(x: screenPos.x, y: screenPos.y)
            lCtx.rotate(by: .radians(v.angle))
            let beamAlpha = isNight ? 0.30 : 0.14
            var cone = Path()
            cone.move(to: CGPoint(x: len * 0.45, y: -wid * 0.35))
            cone.addLine(to: CGPoint(x: len * 0.45 + 98 * z, y: -wid * 1.45))
            cone.addLine(to: CGPoint(x: len * 0.45 + 98 * z, y: wid * 1.45))
            cone.addLine(to: CGPoint(x: len * 0.45, y: wid * 0.35))
            cone.closeSubpath()
            lCtx.fill(
                cone,
                with: .linearGradient(
                    Gradient(colors: [Color(hex: "#FFF8D6").opacity(beamAlpha), .clear]),
                    startPoint: CGPoint(x: len * 0.45, y: 0),
                    endPoint: CGPoint(x: len * 0.45 + 98 * z, y: 0)
                )
            )

            // Flashing red/blue siren aura on asphalt
            if v.kind.isLawEnforcement && v.isPoliceAI {
                let flashRed = sin(time * 16.0 + v.sirenPhase) >= 0
                let glowCol = flashRed ? Color(hex: "#FF3B5C") : Color(hex: "#2B9BFF")
                let sr = 58.0 * z
                lCtx.fill(
                    Path(ellipseIn: CGRect(x: -sr, y: -sr, width: sr * 2, height: sr * 2)),
                    with: .radialGradient(
                        Gradient(colors: [glowCol.opacity(isNight ? 0.40 : 0.22), .clear]),
                        center: .zero,
                        startRadius: 4,
                        endRadius: sr
                    )
                )
            }
        }

        // 2. Ground shadow
        let shadowOffset = (4.0 + v.heightZ * 0.45) * zoom
        var sCtx = ctx
        sCtx.translateBy(x: screenPos.x + shadowOffset, y: screenPos.y + shadowOffset)
        sCtx.rotate(by: .radians(v.angle))
        sCtx.fill(
            Path(roundedRect: CGRect(x: -len * 0.5, y: -wid * 0.5, width: len, height: wid), cornerRadius: 6 * z),
            with: .color(Color.black.opacity(max(0.12, 0.34 - v.heightZ * 0.002)))
        )

        var cCtx = ctx
        cCtx.translateBy(x: screenPos.x, y: screenPos.y)
        cCtx.rotate(by: .radians(v.angle))

        // 3. Nitro Twin Afterburner Cones!
        if v.nitroActive && !v.isWrecked {
            let flicker = 16.0 + sin(time * 55.0) * 6.0
            for ySign in [-1.0, 1.0] {
                var flame = Path()
                let baseY = ySign * wid * 0.24
                flame.move(to: CGPoint(x: -len * 0.50, y: baseY - 3.5 * z))
                flame.addLine(to: CGPoint(x: -len * 0.50 - flicker * z, y: baseY))
                flame.addLine(to: CGPoint(x: -len * 0.50, y: baseY + 3.5 * z))
                flame.closeSubpath()
                cCtx.fill(flame, with: .color(Color(hex: "#3FF2FF")))
            }
        }

        // 4. Car Chassis
        let bodyRect = CGRect(x: -len * 0.5, y: -wid * 0.5, width: len, height: wid)
        cCtx.fill(Path(roundedRect: bodyRect, cornerRadius: 6 * z), with: .color(Color(hex: v.colorHex)))
        cCtx.stroke(Path(roundedRect: bodyRect, cornerRadius: 6 * z), with: .color(Color.black.opacity(0.6)), lineWidth: 1.4 * z)

        // Cabin
        let cabinRect = CGRect(x: -len * 0.24, y: -wid * 0.38, width: len * 0.46, height: wid * 0.76)
        if v.kind.isConvertible && !v.isWrecked {
            cCtx.fill(Path(roundedRect: cabinRect, cornerRadius: 4 * z), with: .color(Color(hex: "#192030")))
            let seat1 = CGRect(x: -len * 0.16, y: -wid * 0.30, width: len * 0.14, height: wid * 0.24)
            let seat2 = CGRect(x: -len * 0.16, y: wid * 0.06, width: len * 0.14, height: wid * 0.24)
            cCtx.fill(Path(roundedRect: seat1, cornerRadius: 2 * z), with: .color(Color(hex: "#F8E8D8")))
            cCtx.fill(Path(roundedRect: seat2, cornerRadius: 2 * z), with: .color(Color(hex: "#F8E8D8")))
            let wind = CGRect(x: len * 0.12, y: -wid * 0.37, width: len * 0.09, height: wid * 0.74)
            cCtx.fill(Path(roundedRect: wind, cornerRadius: 2 * z), with: .color(Color(hex: "#9BF6FF").opacity(0.85)))
        } else if v.kind == .swat {
            // Armored SWAT Enforcer box roof
            let box = CGRect(x: -len * 0.42, y: -wid * 0.40, width: len * 0.62, height: wid * 0.80)
            cCtx.fill(Path(roundedRect: box, cornerRadius: 3 * z), with: .color(Color(hex: "#121A28")))
            cCtx.stroke(Path(roundedRect: box, cornerRadius: 3 * z), with: .color(Color(hex: "#3FF2FF").opacity(0.65)), lineWidth: 1.5 * z)
            let wind = CGRect(x: len * 0.22, y: -wid * 0.36, width: len * 0.14, height: wid * 0.72)
            cCtx.fill(Path(roundedRect: wind, cornerRadius: 2 * z), with: .color(Color(hex: "#9BF6FF").opacity(0.65)))
        } else {
            cCtx.fill(Path(roundedRect: cabinRect, cornerRadius: 4 * z), with: .color(Color(hex: "#162032").opacity(0.85)))
            let roofTop = CGRect(x: -len * 0.14, y: -wid * 0.32, width: len * 0.26, height: wid * 0.64)
            cCtx.fill(Path(roundedRect: roofTop, cornerRadius: 3 * z), with: .color(Color(hex: v.colorHex).opacity(0.92)))
        }

        // Law enforcement livery + flashing red/blue lightbars
        if v.kind.isLawEnforcement && !v.isWrecked {
            if v.kind == .police {
                let stripe = CGRect(x: -len * 0.44, y: -wid * 0.12, width: len * 0.88, height: wid * 0.24)
                cCtx.fill(Path(stripe), with: .color(Color(hex: "#1B8A9C").opacity(0.75)))
            } else if v.kind == .interceptor {
                cCtx.stroke(Path(roundedRect: bodyRect, cornerRadius: 6 * z), with: .color(Color(hex: "#3FF2FF")), lineWidth: 1.8 * z)
            }
            let flashRed = sin(time * 16.0 + v.sirenPhase) >= 0
            let barX: CGFloat = v.kind == .swat ? len * 0.16 : -2 * z
            let barL = CGRect(x: barX, y: -wid * 0.34, width: 5 * z, height: wid * 0.32)
            let barR = CGRect(x: barX, y: wid * 0.02, width: 5 * z, height: wid * 0.32)
            cCtx.fill(Path(barL), with: .color(flashRed ? Color(hex: "#FF3B5C") : Color(hex: "#2B9BFF")))
            cCtx.fill(Path(barR), with: .color(flashRed ? Color(hex: "#2B9BFF") : Color(hex: "#FF3B5C")))
        }

        if v.kind == .viceCab && !v.isWrecked {
            let sign = CGRect(x: -4 * z, y: -wid * 0.22, width: 8 * z, height: wid * 0.44)
            cCtx.fill(Path(roundedRect: sign, cornerRadius: 1.5 * z), with: .color(Color.white))
        }

        if !v.isWrecked {
            let hl1 = CGRect(x: len * 0.44, y: -wid * 0.38, width: 3.5 * z, height: 6 * z)
            let hl2 = CGRect(x: len * 0.44, y: wid * 0.38 - 6 * z, width: 3.5 * z, height: 6 * z)
            cCtx.fill(Path(hl1), with: .color(Color(hex: "#FFF9D6")))
            cCtx.fill(Path(hl2), with: .color(Color(hex: "#FFF9D6")))

            let tl1 = CGRect(x: -len * 0.50, y: -wid * 0.38, width: 3 * z, height: 6 * z)
            let tl2 = CGRect(x: -len * 0.50, y: wid * 0.38 - 6 * z, width: 3 * z, height: 6 * z)
            cCtx.fill(Path(tl1), with: .color(Color(hex: "#FF3B5C")))
            cCtx.fill(Path(tl2), with: .color(Color(hex: "#FF3B5C")))
        }
    }

    private func drawPoliceChopper(ctx: inout GraphicsContext, chopper: PoliceChopper, pos: CGPoint, spot: CGPoint, zoom: Double, isNight: Bool) {
        // 1. Searchlight cone & glowing ground pool
        let spotR = 62.0 * zoom
        ctx.fill(
            Path(ellipseIn: CGRect(x: spot.x - spotR, y: spot.y - spotR, width: spotR * 2, height: spotR * 2)),
            with: .radialGradient(
                Gradient(colors: [Color(hex: "#FFFCE8").opacity(isNight ? 0.38 : 0.20), .clear]),
                center: spot,
                startRadius: 8 * zoom,
                endRadius: spotR
            )
        )
        var beam = Path()
        beam.move(to: pos)
        beam.addLine(to: CGPoint(x: spot.x - 24 * zoom, y: spot.y))
        beam.addLine(to: CGPoint(x: spot.x + 24 * zoom, y: spot.y))
        beam.closeSubpath()
        ctx.fill(beam, with: .color(Color(hex: "#FFFCE8").opacity(isNight ? 0.14 : 0.08)))

        // 2. Ground shadow offset far below chopper
        var shCtx = ctx
        shCtx.translateBy(x: pos.x + 38 * zoom, y: pos.y + 44 * zoom)
        shCtx.rotate(by: .radians(chopper.angle))
        shCtx.fill(Path(ellipseIn: CGRect(x: -22 * zoom, y: -11 * zoom, width: 44 * zoom, height: 22 * zoom)), with: .color(Color.black.opacity(0.24)))

        // 3. Chopper Fuselage & Tail Boom
        var hCtx = ctx
        hCtx.translateBy(x: pos.x, y: pos.y)
        hCtx.rotate(by: .radians(chopper.angle))
        hCtx.fill(Path(CGRect(x: -44 * zoom, y: -3 * zoom, width: 32 * zoom, height: 6 * zoom)), with: .color(Color(hex: "#182235")))
        hCtx.fill(Path(ellipseIn: CGRect(x: -18 * zoom, y: -13 * zoom, width: 42 * zoom, height: 26 * zoom)), with: .color(Color(hex: "#1A253A")))
        hCtx.stroke(Path(ellipseIn: CGRect(x: -18 * zoom, y: -13 * zoom, width: 42 * zoom, height: 26 * zoom)), with: .color(Color(hex: "#3FF2FF")), lineWidth: 1.6 * zoom)
        hCtx.fill(Path(ellipseIn: CGRect(x: 4 * zoom, y: -9 * zoom, width: 16 * zoom, height: 18 * zoom)), with: .color(Color(hex: "#9BF6FF").opacity(0.75)))

        // 4. Spinning 4-blade rotor + blur disk
        let rotorR = 46.0 * zoom
        hCtx.stroke(Path(ellipseIn: CGRect(x: -rotorR, y: -rotorR, width: rotorR * 2, height: rotorR * 2)), with: .color(Color.white.opacity(0.22)), lineWidth: 2 * zoom)
        hCtx.rotate(by: .radians(chopper.rotorAngle))
        hCtx.fill(Path(CGRect(x: -rotorR, y: -2.2 * zoom, width: rotorR * 2, height: 4.4 * zoom)), with: .color(Color.white.opacity(0.75)))
        hCtx.fill(Path(CGRect(x: -2.2 * zoom, y: -rotorR, width: 4.4 * zoom, height: rotorR * 2)), with: .color(Color.white.opacity(0.75)))
    }

    private func drawPedestrian(ctx: inout GraphicsContext, pos: CGPoint, angle: Double, stride: Double, shirt: Color, hair: Color, zoom: Double, weaponAccent: Color? = nil) {
        var pCtx = ctx
        pCtx.translateBy(x: pos.x, y: pos.y)
        pCtx.rotate(by: .radians(angle))
        let swing = sin(stride) * 3.5 * zoom

        pCtx.fill(Path(ellipseIn: CGRect(x: -6 * zoom, y: -6 * zoom, width: 14 * zoom, height: 14 * zoom)), with: .color(Color.black.opacity(0.22)))
        pCtx.fill(Path(roundedRect: CGRect(x: -4 * zoom + swing * 0.4, y: -7.5 * zoom, width: 8 * zoom, height: 15 * zoom), cornerRadius: 3.5 * zoom), with: .color(shirt))
        if let wCol = weaponAccent {
            pCtx.fill(Path(roundedRect: CGRect(x: 3 * zoom, y: 2 * zoom, width: 10 * zoom, height: 3.2 * zoom), cornerRadius: 1.5 * zoom), with: .color(wCol))
        }
        pCtx.fill(Path(ellipseIn: CGRect(x: -4.5 * zoom, y: -4.5 * zoom, width: 9 * zoom, height: 9 * zoom)), with: .color(hair))
    }

    private func drawPalmTree(ctx: inout GraphicsContext, at pos: CGPoint, radius: Double, time: Double, phase: Double, zoom: Double, isNight: Bool) {
        let sway = sin(time * 1.4 + phase) * 0.14
        ctx.fill(
            Path(ellipseIn: CGRect(x: pos.x - radius * 0.8 + 8 * zoom, y: pos.y - radius * 0.8 + 10 * zoom, width: radius * 1.6, height: radius * 1.6)),
            with: .color(Color.black.opacity(0.20))
        )
        let frondA = isNight ? Color(hex: "#186652") : Color(hex: "#2FB373")
        let frondB = isNight ? Color(hex: "#20886B") : Color(hex: "#45D48D")
        for i in 0..<7 {
            let ang = Double(i) * (2.0 * .pi / 7.0) + sway
            let tip = CGPoint(x: pos.x + cos(ang) * radius, y: pos.y + sin(ang) * radius)
            let mid = CGPoint(x: pos.x + cos(ang + 0.15) * radius * 0.55, y: pos.y + sin(ang + 0.15) * radius * 0.55)
            var frond = Path()
            frond.move(to: pos)
            frond.addQuadCurve(to: tip, control: mid)
            ctx.stroke(frond, with: .color(i % 2 == 0 ? frondA : frondB), style: StrokeStyle(lineWidth: 6.5 * zoom, lineCap: .round))
        }
        ctx.fill(Path(ellipseIn: CGRect(x: pos.x - 4 * zoom, y: pos.y - 4 * zoom, width: 8 * zoom, height: 8 * zoom)), with: .color(Color(hex: "#7A5230")))
    }
}
