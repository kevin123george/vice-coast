import SwiftUI

/// 60fps 16-Bit Sunny Vice Beach Top-Down 2.5D Canvas Renderer
struct ViceWorldCanvasView: View {
    let engine: ViceGameEngine

    var body: some View {
        let _ = engine.frameTick
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let zoom = engine.cameraZoom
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

            // 1. Base tropical turf / sunlit city ground
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: "#2C5E54")))

            // City concrete sidewalk base
            let cityBase = toScreenRect(CGRect(x: 110, y: 110, width: CityWorld.boardwalkX - 110, height: CityWorld.height - 220))
            ctx.fill(Path(cityBase), with: .color(Color(hex: "#D4C6B2")))

            // 2. Golden Vice Beach, Wooden Boardwalk & Animated Turquoise Atlantic Ocean
            let boardwalkRect = toScreenRect(CGRect(x: CityWorld.boardwalkX, y: 0, width: CityWorld.beachSandX - CityWorld.boardwalkX, height: CityWorld.height))
            ctx.fill(Path(boardwalkRect), with: .color(Color(hex: "#C89D70")))

            let sandRect = toScreenRect(CGRect(x: CityWorld.beachSandX, y: 0, width: CityWorld.oceanWaterX - CityWorld.beachSandX + 40, height: CityWorld.height))
            ctx.fill(
                Path(sandRect),
                with: .linearGradient(
                    Gradient(colors: [Color(hex: "#F8DFA6"), Color(hex: "#F2C97D")]),
                    startPoint: CGPoint(x: sandRect.minX, y: 0),
                    endPoint: CGPoint(x: sandRect.maxX, y: 0)
                )
            )

            // Animated lapping ocean surf
            let waveShift = sin(engine.worldTime * 2.1) * 14.0
            let waterRect = toScreenRect(CGRect(x: CityWorld.oceanWaterX + waveShift, y: 0, width: 650, height: CityWorld.height))
            ctx.fill(
                Path(waterRect),
                with: .linearGradient(
                    Gradient(colors: [Color(hex: "#3FF2FF"), Color(hex: "#19B5C9"), Color(hex: "#0D6E8A")]),
                    startPoint: CGPoint(x: waterRect.minX, y: 0),
                    endPoint: CGPoint(x: waterRect.maxX, y: 0)
                )
            )
            // Crisp foam shoreline ribbon
            var foamPath = Path()
            for yStep in stride(from: 0.0, through: CityWorld.height, by: 48.0) {
                let fx = CityWorld.oceanWaterX + waveShift + sin(yStep * 0.025 + engine.worldTime * 2.4) * 9.0
                let pt = toScreen(Vec2(x: fx, y: yStep))
                if yStep == 0 { foamPath.move(to: pt) } else { foamPath.addLine(to: pt) }
            }
            ctx.stroke(foamPath, with: .color(Color.white.opacity(0.75)), style: StrokeStyle(lineWidth: 6 * zoom, lineCap: .round))

            // 3. Sunlit Asphalt Avenues & Dashed Yellow Centerlines
            let halfR = CityWorld.roadWidth * 0.5
            for rx in CityWorld.verticalRoadXs {
                let r = toScreenRect(CGRect(x: rx - halfR, y: 176, width: CityWorld.roadWidth, height: CityWorld.height - 352))
                ctx.fill(Path(r), with: .color(Color(hex: "#2B303E")))
                // Dashed centerline
                var dash = Path()
                dash.move(to: toScreen(Vec2(x: rx, y: 200)))
                dash.addLine(to: toScreen(Vec2(x: rx, y: CityWorld.height - 200)))
                ctx.stroke(dash, with: .color(Color(hex: "#FFD15C").opacity(0.75)), style: StrokeStyle(lineWidth: 2.8 * zoom, dash: [16 * zoom, 14 * zoom]))
            }
            for ry in CityWorld.horizontalRoadYs {
                let r = toScreenRect(CGRect(x: 176, y: ry - halfR, width: 1868, height: CityWorld.roadWidth))
                ctx.fill(Path(r), with: .color(Color(hex: "#2B303E")))
                var dash = Path()
                dash.move(to: toScreen(Vec2(x: 200, y: ry)))
                dash.addLine(to: toScreen(Vec2(x: 2020, y: ry)))
                ctx.stroke(dash, with: .color(Color(hex: "#FFD15C").opacity(0.75)), style: StrokeStyle(lineWidth: 2.8 * zoom, dash: [16 * zoom, 14 * zoom]))
            }

            // Intersection asphalt squares & retro white crosswalk stripes
            for rx in CityWorld.verticalRoadXs {
                for ry in CityWorld.horizontalRoadYs {
                    let sq = toScreenRect(CGRect(x: rx - halfR, y: ry - halfR, width: CityWorld.roadWidth, height: CityWorld.roadWidth))
                    ctx.fill(Path(sq), with: .color(Color(hex: "#313747")))
                    for sIdx in -2...2 {
                        let off = Double(sIdx) * 18.0
                        let bar = toScreenRect(CGRect(x: rx + off - 4, y: ry - halfR - 8, width: 8, height: 14))
                        ctx.fill(Path(bar), with: .color(Color.white.opacity(0.45)))
                    }
                }
            }

            // 4. Pay 'n' Spray Garage Bay
            let sprayR = toScreenRect(CityWorld.sprayShopRect)
            ctx.fill(Path(roundedRect: sprayR, cornerRadius: 8 * zoom), with: .color(Color(hex: "#182234")))
            ctx.stroke(Path(roundedRect: sprayR, cornerRadius: 8 * zoom), with: .color(Color(hex: "#FFB45E")), lineWidth: 3 * zoom)
            ctx.draw(
                Text("PAY 'N' SPRAY").font(.system(size: max(8, 12 * zoom), weight: .black, design: .monospaced)).foregroundStyle(Color(hex: "#FFB45E")),
                at: CGPoint(x: sprayR.midX, y: sprayR.midY - 8 * zoom)
            )
            ctx.draw(
                Text("CLEAR STARS · $250").font(.system(size: max(7, 8.5 * zoom), weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: "#3FF2FF")),
                at: CGPoint(x: sprayR.midX, y: sprayR.midY + 10 * zoom)
            )

            // 5. Speed Trap Radar Gates & Stunt Ramps
            for trap in engine.speedTraps {
                let pulse = 0.55 + 0.45 * sin(engine.worldTime * 6.0)
                let rect = trap.isVerticalRoad
                    ? toScreenRect(CGRect(x: trap.pos.x - 56, y: trap.pos.y - 6, width: 112, height: 12))
                    : toScreenRect(CGRect(x: trap.pos.x - 6, y: trap.pos.y - 56, width: 12, height: 112))
                ctx.fill(Path(rect), with: .color(Color(hex: "#FF5E9C").opacity(0.65 * pulse)))
                ctx.draw(
                    Text("⚡ \(trap.targetMPH) MPH").font(.system(size: max(8, 10 * zoom), weight: .heavy, design: .monospaced)).foregroundStyle(Color(hex: "#3FF2FF")),
                    at: toScreen(Vec2(x: trap.pos.x, y: trap.pos.y - (trap.isVerticalRoad ? 18 : 68)))
                )
            }

            for ramp in engine.stuntRamps {
                let rr = toScreenRect(ramp.rect)
                ctx.fill(Path(roundedRect: rr, cornerRadius: 5 * zoom), with: .color(Color(hex: "#FFB45E").opacity(0.88)))
                ctx.stroke(Path(roundedRect: rr, cornerRadius: 5 * zoom), with: .color(Color(hex: "#101622")), lineWidth: 2 * zoom)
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

            // 7. Pulsing Active Mission Beacon
            if let mission = engine.activeMission, engine.screenState == .playing {
                let center = toScreen(mission.targetPos)
                let pulse = 0.72 + 0.28 * sin(engine.worldTime * 5.2)
                let ringR = 34.0 * zoom * pulse
                let beaconColor = mission.stage == 1 ? Color(hex: "#FFB45E") : Color(hex: "#3FF2FF")
                ctx.fill(
                    Path(ellipseIn: CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2)),
                    with: .color(beaconColor.opacity(0.24))
                )
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: center.x - ringR, y: center.y - ringR, width: ringR * 2, height: ringR * 2)),
                    with: .color(beaconColor),
                    lineWidth: 3.0 * zoom
                )
            }

            // 8. Beach Umbrellas
            for umb in engine.world.umbrellas {
                let p = toScreen(umb.pos)
                let r = 18.0 * zoom
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r + 4 * zoom, y: p.y - r + 5 * zoom, width: r * 2, height: r * 2)), with: .color(Color.black.opacity(0.22)))
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(Color(hex: umb.colorHex)))
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.45, y: p.y - r * 0.45, width: r * 0.9, height: r * 0.9)), with: .color(Color(hex: umb.stripeHex)))
            }

            // 9. Pedestrians
            for ped in engine.pedestrians {
                drawPedestrian(ctx: &ctx, pos: toScreen(ped.pos), angle: ped.angle, stride: ped.stridePhase, shirt: Color(hex: ped.shirtHex), hair: Color(hex: ped.hairHex), zoom: zoom)
            }

            // 10. Vehicles (sorted by heightZ so jumping cars fly OVER other cars!)
            let sortedVehicles = engine.vehicles.sorted { $0.heightZ < $1.heightZ }
            for v in sortedVehicles {
                drawVehicle(ctx: &ctx, v: v, screenPos: toScreen(v.pos), zoom: zoom, time: engine.worldTime)
            }

            // 11. On-Foot Player
            if engine.player.vehicleID == nil && engine.screenState == .playing {
                drawPedestrian(
                    ctx: &ctx,
                    pos: toScreen(engine.player.pos),
                    angle: engine.player.angle,
                    stride: engine.player.stridePhase,
                    shirt: Color(hex: "#3FF2FF"),
                    hair: Color(hex: "#FFB45E"),
                    zoom: zoom * 1.12
                )
            }

            // 12. Particles
            for pt in engine.particles {
                let sp = toScreen(pt.pos)
                let alpha = max(0, pt.life / max(0.01, pt.maxLife))
                let sz = pt.size * zoom
                ctx.fill(
                    Path(ellipseIn: CGRect(x: sp.x - sz * 0.5, y: sp.y - sz * 0.5, width: sz, height: sz)),
                    with: .color(Color(hex: pt.colorHex).opacity(alpha))
                )
            }

            // 13. True GTA 1/2 2.5D Parallax Art-Deco Buildings!
            for b in engine.world.buildings {
                drawBuilding25D(ctx: &ctx, b: b, cam: cam, size: size, zoom: zoom)
            }

            // 14. Swaying 16-Bit Palm Trees (drawn above ground & low roofs!)
            for palm in engine.world.palms {
                let sp = toScreen(palm.pos)
                guard sp.x > -80 && sp.x < w + 80 && sp.y > -80 && sp.y < h + 80 else { continue }
                drawPalmTree(ctx: &ctx, at: sp, radius: palm.radius * zoom, time: engine.worldTime, phase: palm.phase, zoom: zoom)
            }

            // 15. Directional Objective Arrow at Screen Edge when Mission Beacon is Off-Screen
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

            // 16. Speed-Trap Camera Flash Overlay
            if engine.speedFlashAlpha > 0.01 {
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color.white.opacity(engine.speedFlashAlpha * 0.55)))
            }
        }
        .ignoresSafeArea()
    }

    // MARK: - Drawing Primitives

    private func drawBuilding25D(ctx: inout GraphicsContext, b: BuildingBlock, cam: Vec2, size: CGSize, zoom: Double) {
        let w = size.width
        let h = size.height
        let baseRect = CGRect(
            x: (b.rect.origin.x - cam.x) * zoom + w * 0.5,
            y: (b.rect.origin.y - cam.y) * zoom + h * 0.5,
            width: b.rect.width * zoom,
            height: b.rect.height * zoom
        )
        // Quick viewport cull
        guard baseRect.maxX > -160 && baseRect.minX < w + 160 && baseRect.maxY > -160 && baseRect.minY < h + 160 else { return }

        // True GTA top-down perspective extrusion: rooftops shift outward from screen center!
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

        // Drop shadow on ground
        let shadowRect = baseRect.offsetBy(dx: 12 * zoom, dy: 14 * zoom)
        ctx.fill(Path(shadowRect), with: .color(Color.black.opacity(0.24)))

        // Draw 4 side walls connecting base corners to roof corners
        let wallColor = Color(hex: b.wallHex)
        let wallShade = Color.black.opacity(0.18)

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

        // Rooftop deck
        ctx.fill(Path(roofRect), with: .color(Color(hex: b.roofHex)))
        // Art-Deco recessed rooftop ledge
        let innerRoof = roofRect.insetBy(dx: 9 * zoom, dy: 9 * zoom)
        ctx.fill(Path(innerRoof), with: .color(Color.black.opacity(0.12)))
        ctx.stroke(Path(roofRect), with: .color(Color(hex: b.neonTrimHex).opacity(0.88)), lineWidth: 2.2 * zoom)

        // Optional turquoise rooftop pool!
        if b.hasPool {
            let pool = CGRect(
                x: roofRect.midX - 28 * zoom,
                y: roofRect.midY - 14 * zoom,
                width: 56 * zoom,
                height: 28 * zoom
            )
            ctx.fill(Path(roundedRect: pool, cornerRadius: 5 * zoom), with: .color(Color(hex: "#3FF2FF")))
            ctx.stroke(Path(roundedRect: pool, cornerRadius: 5 * zoom), with: .color(Color.white.opacity(0.85)), lineWidth: 2 * zoom)
        }

        // Neon rooftop sign
        if let name = b.name {
            ctx.draw(
                Text(name)
                    .font(.system(size: max(8, 11.5 * zoom), weight: .black, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.92)),
                at: CGPoint(x: roofRect.midX, y: b.hasPool ? roofRect.minY + 20 * zoom : roofRect.midY)
            )
        }
    }

    private func drawVehicle(ctx: inout GraphicsContext, v: Vehicle, screenPos: CGPoint, zoom: Double, time: Double) {
        let airborneScale = 1.0 + (v.heightZ / 160.0)
        let z = zoom * airborneScale
        let len = v.kind.length * z
        let wid = v.kind.width * z

        // Ground shadow separates vertically as the car flies off a stunt ramp!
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

        let bodyRect = CGRect(x: -len * 0.5, y: -wid * 0.5, width: len, height: wid)
        cCtx.fill(Path(roundedRect: bodyRect, cornerRadius: 6 * z), with: .color(Color(hex: v.colorHex)))
        cCtx.stroke(Path(roundedRect: bodyRect, cornerRadius: 6 * z), with: .color(Color.black.opacity(0.55)), lineWidth: 1.4 * z)

        // Windshield & Cabin
        let cabinRect = CGRect(x: -len * 0.24, y: -wid * 0.38, width: len * 0.46, height: wid * 0.76)
        if v.kind.isConvertible {
            // Open-top Vice convertible: dark interior + pastel leather seats + windshield frame!
            cCtx.fill(Path(roundedRect: cabinRect, cornerRadius: 4 * z), with: .color(Color(hex: "#192030")))
            let seat1 = CGRect(x: -len * 0.16, y: -wid * 0.30, width: len * 0.14, height: wid * 0.24)
            let seat2 = CGRect(x: -len * 0.16, y: wid * 0.06, width: len * 0.14, height: wid * 0.24)
            cCtx.fill(Path(roundedRect: seat1, cornerRadius: 2 * z), with: .color(Color(hex: "#F8E8D8")))
            cCtx.fill(Path(roundedRect: seat2, cornerRadius: 2 * z), with: .color(Color(hex: "#F8E8D8")))
            // Windshield strip
            let wind = CGRect(x: len * 0.12, y: -wid * 0.37, width: len * 0.09, height: wid * 0.74)
            cCtx.fill(Path(roundedRect: wind, cornerRadius: 2 * z), with: .color(Color(hex: "#9BF6FF").opacity(0.85)))
        } else {
            // Coupe / Sedan / Police roof + front & rear glass
            cCtx.fill(Path(roundedRect: cabinRect, cornerRadius: 4 * z), with: .color(Color(hex: "#162032").opacity(0.82)))
            let roofTop = CGRect(x: -len * 0.14, y: -wid * 0.32, width: len * 0.26, height: wid * 0.64)
            cCtx.fill(Path(roundedRect: roofTop, cornerRadius: 3 * z), with: .color(Color(hex: v.colorHex).opacity(0.92)))
        }

        // VCPD Teal stripe + flashing Red/Blue strobe lightbar!
        if v.kind == .police {
            let stripe = CGRect(x: -len * 0.44, y: -wid * 0.12, width: len * 0.88, height: wid * 0.24)
            cCtx.fill(Path(stripe), with: .color(Color(hex: "#1B8A9C").opacity(0.75)))
            let flashRed = sin(time * 16.0 + v.sirenPhase) >= 0
            let barL = CGRect(x: -2 * z, y: -wid * 0.34, width: 5 * z, height: wid * 0.32)
            let barR = CGRect(x: -2 * z, y: wid * 0.02, width: 5 * z, height: wid * 0.32)
            cCtx.fill(Path(barL), with: .color(flashRed ? Color(hex: "#FF3B5C") : Color(hex: "#2B9BFF")))
            cCtx.fill(Path(barR), with: .color(flashRed ? Color(hex: "#2B9BFF") : Color(hex: "#FF3B5C")))
        }

        // Vice Cab roof sign
        if v.kind == .viceCab {
            let sign = CGRect(x: -4 * z, y: -wid * 0.22, width: 8 * z, height: wid * 0.44)
            cCtx.fill(Path(roundedRect: sign, cornerRadius: 1.5 * z), with: .color(Color.white))
        }

        // Headlights (+X front) & taillights (-X rear)
        let hl1 = CGRect(x: len * 0.44, y: -wid * 0.38, width: 3.5 * z, height: 6 * z)
        let hl2 = CGRect(x: len * 0.44, y: wid * 0.38 - 6 * z, width: 3.5 * z, height: 6 * z)
        cCtx.fill(Path(hl1), with: .color(Color(hex: "#FFF9D6")))
        cCtx.fill(Path(hl2), with: .color(Color(hex: "#FFF9D6")))

        let tl1 = CGRect(x: -len * 0.50, y: -wid * 0.38, width: 3 * z, height: 6 * z)
        let tl2 = CGRect(x: -len * 0.50, y: wid * 0.38 - 6 * z, width: 3 * z, height: 6 * z)
        cCtx.fill(Path(tl1), with: .color(Color(hex: "#FF3B5C")))
        cCtx.fill(Path(tl2), with: .color(Color(hex: "#FF3B5C")))
    }

    private func drawPedestrian(ctx: inout GraphicsContext, pos: CGPoint, angle: Double, stride: Double, shirt: Color, hair: Color, zoom: Double) {
        var pCtx = ctx
        pCtx.translateBy(x: pos.x, y: pos.y)
        pCtx.rotate(by: .radians(angle))
        let swing = sin(stride) * 3.5 * zoom

        // Shadow
        pCtx.fill(Path(ellipseIn: CGRect(x: -6 * zoom, y: -6 * zoom, width: 14 * zoom, height: 14 * zoom)), with: .color(Color.black.opacity(0.22)))
        // Swinging arms / shoulders
        pCtx.fill(Path(roundedRect: CGRect(x: -4 * zoom + swing * 0.4, y: -7.5 * zoom, width: 8 * zoom, height: 15 * zoom), cornerRadius: 3.5 * zoom), with: .color(shirt))
        // Head
        pCtx.fill(Path(ellipseIn: CGRect(x: -4.5 * zoom, y: -4.5 * zoom, width: 9 * zoom, height: 9 * zoom)), with: .color(hair))
    }

    private func drawPalmTree(ctx: inout GraphicsContext, at pos: CGPoint, radius: Double, time: Double, phase: Double, zoom: Double) {
        let sway = sin(time * 1.4 + phase) * 0.14
        // Shadow
        ctx.fill(
            Path(ellipseIn: CGRect(x: pos.x - radius * 0.8 + 8 * zoom, y: pos.y - radius * 0.8 + 10 * zoom, width: radius * 1.6, height: radius * 1.6)),
            with: .color(Color.black.opacity(0.18))
        )
        // 7 swaying tropical fronds
        for i in 0..<7 {
            let ang = Double(i) * (2.0 * .pi / 7.0) + sway
            let tip = CGPoint(x: pos.x + cos(ang) * radius, y: pos.y + sin(ang) * radius)
            let mid = CGPoint(x: pos.x + cos(ang + 0.15) * radius * 0.55, y: pos.y + sin(ang + 0.15) * radius * 0.55)
            var frond = Path()
            frond.move(to: pos)
            frond.addQuadCurve(to: tip, control: mid)
            ctx.stroke(
                frond,
                with: .color(i % 2 == 0 ? Color(hex: "#2FB373") : Color(hex: "#45D48D")),
                style: StrokeStyle(lineWidth: 6.5 * zoom, lineCap: .round)
            )
        }
        // Center trunk crown
        ctx.fill(Path(ellipseIn: CGRect(x: pos.x - 4 * zoom, y: pos.y - 4 * zoom, width: 8 * zoom, height: 8 * zoom)), with: .color(Color(hex: "#7A5230")))
    }
}
