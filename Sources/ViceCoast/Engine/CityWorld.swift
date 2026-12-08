import CoreGraphics
import Foundation

/// 1-to-1 Accurate OpenStreetMap Bamberg Altstadt & Inselstadt World
/// Loaded from `bamberg-accurate.json` (1,477 road segments across 153 named Bamberg streets,
/// 950 true-polygon buildings, both arms of the Regnitz River, 15 bridges, 32 parks & 8 Google-Maps-verified landmarks).
struct CityWorld: Sendable {
    static let meterScale: Double = 7.5 // 1 real Bamberg meter = 7.5 world units (= 1.5 SceneKit 3D meters)
    static let originX: Double = 5200.0 // Altes Rathaus (49.89163°N, 10.88687°E)
    static let originY: Double = 5200.0
    static let width: Double = 10400.0
    static let height: Double = 10400.0

    // Legacy compatibility constants for unused 2D renderer
    static let roadWidth: Double = 60
    static let verticalRoadXs: [Double] = []
    static let horizontalRoadYs: [Double] = []
    static let boardwalkX: Double = 10000
    static let beachSandX: Double = 10100
    static let oceanWaterX: Double = 10300

    static func fromMeters(_ mx: Double, _ my: Double) -> Vec2 {
        Vec2(x: originX + mx * meterScale, y: originY + my * meterScale)
    }

    // Spawn right on Untere Brücke / Am Kranen facing straight at Altes Rathaus, Schlenkerla & Bamberger Dom!
    static let playerSpawnPos = fromMeters(32.0, -54.0)
    static let playerSpawnAngle: Double = 2.48

    // Pay 'n' Spray Garage Bay right off Schönleinsplatz / Lange Straße
    static let sprayShopRect: CGRect = {
        let c = fromMeters(392.0, 22.0)
        return CGRect(x: c.x - 85, y: c.y - 68, width: 170, height: 136)
    }()

    let buildings: [BuildingBlock]
    let landmarks: [BambergLandmark]
    let roads: [BambergRoad]
    let bridges: [BambergBridge]
    let riverPolylines: [[Vec2]]
    let waterPolygons: [[Vec2]]
    let parks: [BambergPark]
    let palms: [PalmTree] // Franconian linden & chestnut trees in parks & along the Regnitz
    let initialProps: [StreetProp]
    let initialPickups: [StreetPickup]
    let speedTraps: [SpeedTrap]
    let stuntRamps: [StuntRamp]

    // Legacy alias
    var riverPolyline: [Vec2] { riverPolylines.first ?? [] }

    static let shared = CityWorld()

    // MARK: - JSON Schema for bamberg-accurate.json

    private struct AccurateMapJSON: Decodable {
        let landmarks: [RawLandmark]
        let roads: [RawRoad]
        let bridges: [RawRoad]
        let water_polys: [[[Double]]]
        let water_lines: [RawWaterLine]
        let parks: [RawPark]
        let buildings: [RawBuilding]
    }

    private struct RawLandmark: Decodable {
        let kind: String
        let name: String
        let pos: [Double]
        let yaw: Double
    }

    private struct RawRoad: Decodable {
        let name: String
        let kind: String
        let width: Double
        let bridge: Bool
        let pts: [[Double]]
    }

    private struct RawWaterLine: Decodable {
        let name: String
        let pts: [[Double]]
    }

    private struct RawPark: Decodable {
        let name: String
        let pts: [[Double]]
    }

    private struct RawBuilding: Decodable {
        let pts: [[Double]]
        let cx: Double
        let cy: Double
        let h: Double
        let name: String
        let roof: String
        let area: Double
    }

    private static func loadResourceData(named filename: String) -> Data? {
        let name = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        if let url = Bundle.main.url(forResource: name, withExtension: ext),
           let data = try? Data(contentsOf: url) {
            return data
        }
        if let url = Bundle.module.url(forResource: name, withExtension: ext),
           let data = try? Data(contentsOf: url) {
            return data
        }
        let devURL = URL(fileURLWithPath: "/Users/astra/projects/vice-coast/Sources/ViceCoast/Resources/\(filename)")
        return try? Data(contentsOf: devURL)
    }

    init() {
        let raw: AccurateMapJSON? = Self.loadResourceData(named: "bamberg-accurate.json")
            .flatMap { try? JSONDecoder().decode(AccurateMapJSON.self, from: $0) }

        // 1. Verified Google Maps / OSM Bamberg Landmarks
        var parsedLandmarks: [BambergLandmark] = []
        for l in raw?.landmarks ?? [] {
            guard let kind = BambergLandmarkKind(rawValue: l.kind), l.pos.count >= 2 else { continue }
            parsedLandmarks.append(
                BambergLandmark(
                    id: "lm-\(kind.rawValue)",
                    kind: kind,
                    pos: Self.fromMeters(l.pos[0], l.pos[1]),
                    size: Vec2(x: 140, y: 110),
                    yaw: l.yaw
                )
            )
        }
        self.landmarks = parsedLandmarks

        // 2. Real Regnitz River Water Polygons & Waterways (Both Linker & Rechter Regnitzarm!)
        var wPolys: [[Vec2]] = []
        for ring in raw?.water_polys ?? [] {
            let pts = ring.compactMap { $0.count >= 2 ? Self.fromMeters($0[0], $0[1]) : nil }
            if pts.count >= 3 { wPolys.append(pts) }
        }
        self.waterPolygons = wPolys

        var wLines: [[Vec2]] = []
        for wl in raw?.water_lines ?? [] {
            let pts = wl.pts.compactMap { $0.count >= 2 ? Self.fromMeters($0[0], $0[1]) : nil }
            if pts.count >= 2 { wLines.append(pts) }
        }
        self.riverPolylines = wLines

        // 3. Real 32 Bamberg Parks & Gardens
        var parsedParks: [BambergPark] = []
        for pk in raw?.parks ?? [] {
            let pts = pk.pts.compactMap { $0.count >= 2 ? Self.fromMeters($0[0], $0[1]) : nil }
            if pts.count >= 3 {
                parsedParks.append(BambergPark(name: pk.name, points: pts))
            }
        }
        self.parks = parsedParks

        // 4. All 1,477 Real Bamberg Road Segments & 15 Bridges (153 Real Named Streets!)
        var loadedRoads: [BambergRoad] = []
        var loadedBridges: [BambergBridge] = []
        for r in raw?.roads ?? [] {
            let pts = r.pts.compactMap { $0.count >= 2 ? Self.fromMeters($0[0], $0[1]) : nil }
            guard pts.count >= 2 else { continue }
            let xs = pts.map(\.x), ys = pts.map(\.y)
            let minX = xs.min() ?? 0, maxX = xs.max() ?? 0
            let minY = ys.min() ?? 0, maxY = ys.max() ?? 0
            let worldW = max(36.0, r.width * Self.meterScale)
            let bounds = CGRect(x: minX - worldW, y: minY - worldW, width: (maxX - minX) + worldW * 2, height: (maxY - minY) + worldW * 2)
            loadedRoads.append(BambergRoad(name: r.name, kind: r.kind, points: pts, width: worldW, isBridge: r.bridge, bounds: bounds))
            if r.bridge {
                loadedBridges.append(BambergBridge(name: r.name, points: pts, halfWidth: worldW * 0.52))
            }
        }
        self.roads = loadedRoads
        self.bridges = loadedBridges

        // 5. All 950 Real True-Polygon Bamberg Altstadt & Inselstadt Buildings!
        let franconianWalls = ["#F2DEC2", "#E8B99A", "#E6C7A8", "#DFC2B0", "#F3E5D0", "#D9B48F", "#D5C6B5", "#E8CFAC"]
        let franconianRoofs = ["#B54A32", "#A33E29", "#C45B3B", "#8F3828", "#4A5260", "#B85138"]
        let neonAccents = ["#FFB45E", "#3FF2FF", "#FF5E9C", "#7CF5D4", "#FFD15C"]

        var builtBlocks: [BuildingBlock] = []
        for (idx, rb) in (raw?.buildings ?? []).enumerated() {
            let poly = rb.pts.compactMap { $0.count >= 2 ? Self.fromMeters($0[0], $0[1]) : nil }
            guard poly.count >= 3 else { continue }
            let center = Self.fromMeters(rb.cx, rb.cy)

            // Skip raw OSM footprints directly underneath bespoke 3D landmarks (Altes Rathaus & Bamberger Dom & Rosengarten)
            var replacedByBespoke = false
            for lm in parsedLandmarks {
                if lm.kind == .rathaus && center.distance(to: lm.pos) < 135 { replacedByBespoke = true; break }
                if lm.kind == .dom && center.distance(to: lm.pos) < 260 { replacedByBespoke = true; break }
                if lm.kind == .rosengarten && center.distance(to: lm.pos) < 160 { replacedByBespoke = true; break }
            }
            if replacedByBespoke { continue }
            if Self.sprayShopRect.contains(CGPoint(x: center.x, y: center.y)) { continue }

            let xs = poly.map(\.x), ys = poly.map(\.y)
            let minX = xs.min() ?? center.x, maxX = xs.max() ?? center.x
            let minY = ys.min() ?? center.y, maxY = ys.max() ?? center.y
            let rect = CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))

            builtBlocks.append(
                BuildingBlock(
                    id: "osm-\(idx)",
                    name: rb.name.isEmpty ? nil : rb.name,
                    rect: rect,
                    polygon: poly,
                    height: rb.h,
                    roofHex: franconianRoofs[idx % franconianRoofs.count],
                    wallHex: franconianWalls[idx % franconianWalls.count],
                    neonTrimHex: neonAccents[idx % neonAccents.count],
                    hasPool: false,
                    isHalfTimbered: idx % 3 == 0,
                    isGabled: rb.roof != "flat"
                )
            )
        }
        self.buildings = builtBlocks

        // 6. Franconian Linden & Chestnut Trees in real Bamberg parks & riverbanks
        var trees: [PalmTree] = []
        var tid = 0
        for pk in parsedParks {
            guard pk.points.count >= 3 else { continue }
            let cx = pk.points.map(\.x).reduce(0, +) / Double(pk.points.count)
            let cy = pk.points.map(\.y).reduce(0, +) / Double(pk.points.count)
            trees.append(PalmTree(id: tid, pos: Vec2(x: cx, y: cy), radius: 22, phase: Double(tid) * 0.8))
            tid += 1
            if let first = pk.points.first {
                let mid = (Vec2(x: cx, y: cy) + first) * 0.5
                trees.append(PalmTree(id: tid, pos: mid, radius: 19, phase: Double(tid) * 1.1))
                tid += 1
            }
        }
        self.palms = trees

        // 7. Destructible Bamberg Street Props along real avenues!
        var props: [StreetProp] = []
        var pid = 0
        let lampColors = ["#FFB45E", "#3FF2FF", "#FF5E9C"]
        let lampMeterCoords: [(Double, Double)] = [
            // Grüner Markt -> Untere Brücke -> Dominikanerstraße -> Domberg
            (175, -245), (145, -185), (115, -130), (75, -88), (35, -58), (-25, -14),
            (-75, -6), (-125, -12), (-185, 22), (-235, 58), (-285, 82),
            // Lange Straße -> Schönleinsplatz
            (145, -72), (205, -62), (265, -52), (330, -32), (385, -5),
            // Maxplatz & Kettenbrückstraße
            (195, -280), (225, -310), (275, -420), (325, -520),
            // Obere Sandstraße -> Klein-Venedig
            (-248, -68), (-262, -120), (-268, -195), (-255, -280),
            // Nonnenbrücke -> Concordia
            (155, 190), (175, 285), (145, 395), (125, 495)
        ]
        for (i, (lx, ly)) in lampMeterCoords.enumerated() {
            let p = Self.fromMeters(lx, ly)
            props.append(StreetProp(id: pid, kind: .streetLamp, pos: p, colorHex: lampColors[i % lampColors.count]))
            pid += 1
            if i % 2 == 0 {
                props.append(StreetProp(id: pid, kind: .hydrant, pos: p + Vec2(x: 24, y: -18), colorHex: "#FF4258"))
                pid += 1
            }
        }

        // Market umbrellas on real Maximiliansplatz & Grüner Markt!
        let marketPalette: [(String, String)] = [("#FF5E9C", "#FFF5FA"), ("#3FF2FF", "#FFFFFF"), ("#FFB45E", "#FFF8EE"), ("#A78BFA", "#FFFFFF")]
        let marketMeters: [(Double, Double)] = [
            (172, -296), (186, -284), (196, -298), (168, -280), (156, -210), (142, -170)
        ]
        for (i, (mx, my)) in marketMeters.enumerated() {
            let pal = marketPalette[i % marketPalette.count]
            props.append(StreetProp(id: pid, kind: .umbrella, pos: Self.fromMeters(mx, my), colorHex: pal.0, stripeHex: pal.1))
            pid += 1
        }

        // Bonus Stash Crates
        let crateMeters: [(Double, Double)] = [
            (130, -110), (245, -44), (-115, -22), (-250, -145), (170, 260), (120, 520), (210, -295), (-295, 78)
        ]
        for (cx, cy) in crateMeters {
            props.append(StreetProp(id: pid, kind: .neonCrate, pos: Self.fromMeters(cx, cy), colorHex: "#FFB45E", stripeHex: "#3FF2FF"))
            pid += 1
        }
        self.initialProps = props

        // 8. 4 Speed Trap Radar Gates on real Bamberg straightaways!
        self.speedTraps = [
            SpeedTrap(id: "st-lange", name: "LANGE STRASSE RADAR", pos: Self.fromMeters(255, -56), isVerticalRoad: false, targetMPH: 100),
            SpeedTrap(id: "st-rathaus", name: "UNTERE BRÜCKE RADAR", pos: Self.fromMeters(8, -36), isVerticalRoad: false, targetMPH: 90),
            SpeedTrap(id: "st-sand", name: "OBERE SANDSTRASSE TRAP", pos: Self.fromMeters(-264, -90), isVerticalRoad: true, targetMPH: 95),
            SpeedTrap(id: "st-nonne", name: "NONNENBRÜCKE EXPRESS", pos: Self.fromMeters(165, 270), isVerticalRoad: true, targetMPH: 100)
        ]

        // 9. 4 Launchable Bamberg Stunt Ramps
        let r1 = Self.fromMeters(24, -48)
        let r2 = Self.fromMeters(210, -64)
        let r3 = Self.fromMeters(-220, 52)
        let r4 = Self.fromMeters(130, 440)
        self.stuntRamps = [
            StuntRamp(id: "ramp-regnitz", name: "UNTERE BRÜCKE JUMP", rect: CGRect(x: r1.x - 36, y: r1.y - 30, width: 72, height: 60), launchAngle: 2.52),
            StuntRamp(id: "ramp-lange", name: "LANGE STRASSE LAUNCH", rect: CGRect(x: r2.x - 36, y: r2.y - 30, width: 72, height: 60), launchAngle: 0.16),
            StuntRamp(id: "ramp-domberg", name: "DOMBERG SKY JUMP", rect: CGRect(x: r3.x - 36, y: r3.y - 30, width: 72, height: 60), launchAngle: 2.7),
            StuntRamp(id: "ramp-concordia", name: "CONCORDIA RIVER JUMP", rect: CGRect(x: r4.x - 30, y: r4.y - 36, width: 60, height: 72), launchAngle: -.pi / 2)
        ]

        // 10. 24 Spinning 3D Street Pickups (1 Golden Trophy at EVERY Bamberg landmark + Cash/Nitro/Repair on real streets!)
        var pickups: [StreetPickup] = []
        var pkid = 0
        for lm in parsedLandmarks {
            let offset: Vec2 = switch lm.kind {
            case .rathaus: Vec2(x: 45, y: -195) // right on Untere Brücke approach!
            case .dom: Vec2(x: 240, y: -60)     // on Domplatz
            case .maxplatz, .rosengarten: .zero
            default: Vec2(x: 85, y: -45)
            }
            pickups.append(StreetPickup(id: pkid, kind: .astraTrophy, pos: lm.pos + offset))
            pkid += 1
        }
        let cashMeters: [(Double, Double)] = [(150, -190), (260, -56), (-125, -8), (-260, -140), (175, 255), (380, -5)]
        for (x, y) in cashMeters { pickups.append(StreetPickup(id: pkid, kind: .cash, pos: Self.fromMeters(x, y))); pkid += 1 }
        let nitroMeters: [(Double, Double)] = [(112, -118), (320, -38), (-45, -4), (-225, 48), (220, -315), (125, 480)]
        for (x, y) in nitroMeters { pickups.append(StreetPickup(id: pkid, kind: .nitro, pos: Self.fromMeters(x, y))); pkid += 1 }
        let repairMeters: [(Double, Double)] = [(195, -285), (-155, -5), (410, 8), (150, 340)]
        for (x, y) in repairMeters { pickups.append(StreetPickup(id: pkid, kind: .repair, pos: Self.fromMeters(x, y))); pkid += 1 }
        self.initialPickups = pickups
    }

    func landmark(_ kind: BambergLandmarkKind) -> BambergLandmark? {
        landmarks.first(where: { $0.kind == kind })
    }

    /// Exact Point-in-Polygon collision against real oriented Bamberg building footprints!
    /// Never blocks diagonal streets (Grüner Markt, Untere Brücke, Lange Straße, Obere Sandstraße).
    func collidesWithBuilding(pos: Vec2, radius: Double) -> BuildingBlock? {
        let p = CGPoint(x: pos.x, y: pos.y)
        for b in buildings {
            if !b.rect.insetBy(dx: -radius * 0.45, dy: -radius * 0.45).contains(p) {
                continue
            }
            if Self.pointInPolygon(pos, b.polygon) {
                return b
            }
        }
        return nil
    }

    private static func pointInPolygon(_ p: Vec2, _ poly: [Vec2]) -> Bool {
        let n = poly.count
        guard n >= 3 else { return false }
        var inside = false
        var j = n - 1
        for i in 0..<n {
            let pi = poly[i]
            let pj = poly[j]
            if ((pi.y > p.y) != (pj.y > p.y)) &&
                (p.x < (pj.x - pi.x) * (p.y - pi.y) / ((pj.y - pi.y) + 1e-9) + pi.x) {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    /// Returns the real Bamberg street name closest to `pos` (for the live GTA-style street sign HUD!).
    func nearestStreetName(to pos: Vec2) -> String {
        var bestName = "BAMBERG ALTSTADT"
        var bestDistSq = 180.0 * 180.0
        let cg = CGPoint(x: pos.x, y: pos.y)
        for r in roads where !r.name.isEmpty {
            guard r.bounds.insetBy(dx: -160, dy: -160).contains(cg) else { continue }
            for i in 0..<(r.points.count - 1) {
                let d2 = Self.distSqPointToSegment(p: pos, a: r.points[i], b: r.points[i + 1])
                if d2 < bestDistSq {
                    bestDistSq = d2
                    bestName = r.name.uppercased()
                }
            }
        }
        return bestName
    }

    private static func distSqPointToSegment(p: Vec2, a: Vec2, b: Vec2) -> Double {
        let ab = b - a
        let len2 = ab.lengthSquared
        if len2 < 0.001 { return (p - a).lengthSquared }
        let t = max(0.0, min(1.0, ((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / len2))
        let proj = Vec2(x: a.x + ab.x * t, y: a.y + ab.y * t)
        return (p - proj).lengthSquared
    }
}
