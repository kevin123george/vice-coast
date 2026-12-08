import CoreGraphics
import Foundation

/// Real OpenStreetMap Bamberg Altstadt World (loaded from Little Bamberg's bamberg-map-data.json + bamberg-terrain.json):
/// - Origin (Altes Rathaus) sits at (3200, 2600) in a 5600 × 5800 world (1 Bamberg unit = 10 world units = 2.0 3D meters)
/// - Includes 8 iconic Bamberg landmarks, 260 real Altstadt building footprints, 190 real streets, 20 named bridges & the Regnitz River!
struct CityWorld: Sendable {
    static let width: Double = 5600
    static let height: Double = 5800
    static let bambergScale: Double = 10.0
    static let originX: Double = 3200.0
    static let originY: Double = 2600.0

    // Legacy compatibility constants kept for radar / bounds
    static let roadWidth: Double = 80
    static let verticalRoadXs: [Double] = [1780, 2590, 3200, 3740]
    static let horizontalRoadYs: [Double] = [1550, 1995, 2600, 3400]
    static let boardwalkX: Double = 5300
    static let beachSandX: Double = 5400
    static let oceanWaterX: Double = 5520

    // Player spawn right on Grüner Markt / Maxplatz approach looking straight at Altes Rathaus & Bamberger Dom!
    static let playerSpawnPos = Vec2(x: 3560, y: 2210)
    static let playerSpawnAngle: Double = 2.48 // facing southwest toward Altes Rathaus & Dom spires

    // Pay 'n' Spray Garage Bay right beside Maxplatz (clear open lot!)
    static let sprayShopRect = CGRect(x: 3820, y: 1840, width: 150, height: 120)

    let buildings: [BuildingBlock]
    let landmarks: [BambergLandmark]
    let roads: [BambergRoad]
    let bridges: [BambergBridge]
    let riverPolyline: [Vec2]
    let waterPolygons: [[Vec2]]
    let palms: [PalmTree] // Franconian linden & chestnut trees along the Regnitz & plazas
    let initialProps: [StreetProp]
    let initialPickups: [StreetPickup]
    let speedTraps: [SpeedTrap]
    let stuntRamps: [StuntRamp]

    static let shared = CityWorld()

    static func fromBamberg(_ bx: Double, _ bz: Double) -> Vec2 {
        Vec2(x: originX + bx * bambergScale, y: originY + bz * bambergScale)
    }

    // MARK: - JSON Decoders for Little Bamberg OSM Data

    private struct RawMapData: Decodable {
        let landmarks: [String: RawLandmark]
        let river_polyline: [[Double]]
        let scatter_buildings: [RawScatterBuilding]
        let roads: [RawRoad]
    }

    private struct RawLandmark: Decodable {
        let center: [Double]?
        let footprint: [[Double]]?
    }

    private struct RawScatterBuilding: Decodable {
        let footprint: [[Double]]
    }

    private struct RawRoad: Decodable {
        let line: [[Double]]
        let width: Double?
    }

    private struct RawTerrainData: Decodable {
        let water: [RawWater]?
        let bridges: [RawBridge]?
    }

    private struct RawWater: Decodable {
        let rings: [[[Double]]]
    }

    private struct RawBridge: Decodable {
        let line: [[Double]]
        let half_w: Double?
        let name: String?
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
        // Fallback during dev runs
        let devURL = URL(fileURLWithPath: "/Users/astra/projects/vice-coast/Sources/ViceCoast/Resources/\(filename)")
        return try? Data(contentsOf: devURL)
    }

    init() {
        let rawMap: RawMapData? = Self.loadResourceData(named: "bamberg-map-data.json")
            .flatMap { try? JSONDecoder().decode(RawMapData.self, from: $0) }
        let rawTerrain: RawTerrainData? = Self.loadResourceData(named: "bamberg-terrain.json")
            .flatMap { try? JSONDecoder().decode(RawTerrainData.self, from: $0) }

        // 1. Real Regnitz River Polyline & Water Polygons
        let riverPts: [Vec2] = (rawMap?.river_polyline ?? []).compactMap { pair in
            guard pair.count >= 2 else { return nil }
            return Self.fromBamberg(pair[0], pair[1])
        }
        self.riverPolyline = riverPts

        var waterPolys: [[Vec2]] = []
        for w in rawTerrain?.water ?? [] {
            for ring in w.rings where ring.count >= 3 {
                let pts = ring.compactMap { p -> Vec2? in
                    guard p.count >= 2 else { return nil }
                    return Self.fromBamberg(p[0], p[1])
                }
                if pts.count >= 3 { waterPolys.append(pts) }
            }
        }
        self.waterPolygons = waterPolys

        // 2. Real Bamberg Streets (190 OSM polylines!)
        var loadedRoads: [BambergRoad] = []
        for r in rawMap?.roads ?? [] {
            let pts = r.line.compactMap { p -> Vec2? in
                guard p.count >= 2 else { return nil }
                return Self.fromBamberg(p[0], p[1])
            }
            if pts.count >= 2 {
                // Generous retro arcade width so 150 MPH drifts feel great on Bamberg streets!
                let w = max(44.0, (r.width ?? 2.6) * 20.0)
                loadedRoads.append(BambergRoad(points: pts, width: w))
            }
        }
        self.roads = loadedRoads

        // 3. Real Named Bamberg Bridges (20 bridges across the Regnitz!)
        var loadedBridges: [BambergBridge] = []
        for b in rawTerrain?.bridges ?? [] {
            let pts = b.line.compactMap { p -> Vec2? in
                guard p.count >= 2 else { return nil }
                return Self.fromBamberg(p[0], p[1])
            }
            if pts.count >= 2 {
                let hw = max(24.0, (b.half_w ?? 1.5) * 18.0)
                loadedBridges.append(BambergBridge(name: b.name ?? "", points: pts, halfWidth: hw))
            }
        }
        self.bridges = loadedBridges

        // 4. All 8 Iconic Real Bamberg Landmarks
        var parsedLandmarks: [BambergLandmark] = []
        let landmarkOrder: [BambergLandmarkKind] = [
            .rathaus, .dom, .venedig, .schlenkerla, .rosengarten, .concordia, .neueResidenz, .maxplatz
        ]
        for kind in landmarkOrder {
            guard let raw = rawMap?.landmarks[kind.rawValue] else { continue }
            var cx = 0.0
            var cy = 0.0
            var sx = 180.0
            var sy = 140.0
            if let fp = raw.footprint, !fp.isEmpty {
                let xs = fp.map { $0[0] }
                let zs = fp.map { $0[1] }
                let minX = xs.min() ?? 0, maxX = xs.max() ?? 0
                let minZ = zs.min() ?? 0, maxZ = zs.max() ?? 0
                cx = (minX + maxX) * 0.5
                cy = (minZ + maxZ) * 0.5
                sx = max(110, (maxX - minX) * Self.bambergScale)
                sy = max(90, (maxZ - minZ) * Self.bambergScale)
            } else if let c = raw.center, c.count >= 2 {
                cx = c[0]
                cy = c[1]
            }
            let yaw: Double = switch kind {
            case .rathaus: -0.52
            case .dom: 0.42
            case .venedig: 0.58
            case .schlenkerla: 0.18
            case .concordia: -0.45
            case .neueResidenz: 0.35
            case .rosengarten: 0.35
            case .maxplatz: 0.0
            }
            parsedLandmarks.append(
                BambergLandmark(
                    id: "lm-\(kind.rawValue)",
                    kind: kind,
                    pos: Self.fromBamberg(cx, cy),
                    size: Vec2(x: sx, y: sy),
                    yaw: yaw
                )
            )
        }
        self.landmarks = parsedLandmarks

        // 5. Real 260 Bamberg Altstadt Houses (Franconian warm ochre, rose, cream, sandstone + terracotta/slate gabled roofs!)
        let franconianWalls = ["#F2DEC2", "#E8B99A", "#E6C7A8", "#DFC2B0", "#F3E5D0", "#D9B48F", "#D5C6B5", "#E8CFAC"]
        let franconianRoofs = ["#B54A32", "#A33E29", "#C45B3B", "#8F3828", "#4A5260", "#B85138"]
        let neonAccents = ["#FFB45E", "#3FF2FF", "#FF5E9C", "#7CF5D4", "#FFD15C"]

        var builtBlocks: [BuildingBlock] = []
        // Add collider blocks for solid landmarks (Dom, Neue Residenz, Concordia, Schlenkerla, Klein-Venedig)
        // Leave Maxplatz, Rosengarten & Rathaus bridge passage driveable!
        for lm in parsedLandmarks {
            if lm.kind == .maxplatz || lm.kind == .rosengarten || lm.kind == .rathaus { continue }
            let w = lm.size.x * 0.72
            let h = lm.size.y * 0.72
            builtBlocks.append(
                BuildingBlock(
                    id: "lm-col-\(lm.kind.rawValue)",
                    name: nil, // Rendered by bespoke 3D landmark builder!
                    rect: CGRect(x: lm.pos.x - w * 0.5, y: lm.pos.y - h * 0.5, width: w, height: h),
                    height: 0, // 0 = collision-only (bespoke 3D landmark mesh renders visually)
                    roofHex: "#A33E29",
                    wallHex: "#E8D2B5",
                    neonTrimHex: lm.kind.accentHex,
                    hasPool: false,
                    isHalfTimbered: false,
                    isGabled: true
                )
            )
        }

        // Convert real OSM scatter_buildings into clean retro 3D Franconian Altstadt houses
        for (idx, sb) in (rawMap?.scatter_buildings ?? []).enumerated() {
            guard sb.footprint.count >= 3 else { continue }
            let pts = sb.footprint.compactMap { p -> Vec2? in
                guard p.count >= 2 else { return nil }
                return Self.fromBamberg(p[0], p[1])
            }
            guard pts.count >= 3 else { continue }
            let minX = pts.map(\.x).min() ?? 0
            let maxX = pts.map(\.x).max() ?? 0
            let minY = pts.map(\.y).min() ?? 0
            let maxY = pts.map(\.y).max() ?? 0
            let bw = max(48, min(210, (maxX - minX) * 0.86))
            let bh = max(48, min(210, (maxY - minY) * 0.86))
            let cx = (minX + maxX) * 0.5
            let cy = (minY + maxY) * 0.5
            let center = Vec2(x: cx, y: cy)

            // Keep spawn, Pay 'n' Spray, and immediate landmark centers clear!
            if center.distance(to: Self.playerSpawnPos) < 135 { continue }
            if Self.sprayShopRect.insetBy(dx: -45, dy: -45).contains(CGPoint(x: cx, y: cy)) { continue }
            var overlapsLandmark = false
            for lm in parsedLandmarks {
                let clearR = lm.kind == .maxplatz ? 190.0 : (lm.kind == .dom || lm.kind == .neueResidenz ? 210.0 : 145.0)
                if center.distance(to: lm.pos) < clearR {
                    overlapsLandmark = true
                    break
                }
            }
            if overlapsLandmark { continue }

            let wallH = 26.0 + Double((idx * 13) % 24)
            let isTimber = idx % 3 == 0
            builtBlocks.append(
                BuildingBlock(
                    id: "bam-\(idx)",
                    name: nil,
                    rect: CGRect(x: cx - bw * 0.5, y: cy - bh * 0.5, width: bw, height: bh),
                    height: wallH,
                    roofHex: franconianRoofs[idx % franconianRoofs.count],
                    wallHex: franconianWalls[idx % franconianWalls.count],
                    neonTrimHex: neonAccents[idx % neonAccents.count],
                    hasPool: false,
                    isHalfTimbered: isTimber,
                    isGabled: true
                )
            )
        }
        self.buildings = builtBlocks

        // 6. Franconian Linden & Chestnut Trees lining the Regnitz Riverbanks, Rosengarten & Plazas!
        var trees: [PalmTree] = []
        var tid = 0
        for (i, pt) in riverPts.enumerated() where i % 2 == 0 {
            let offsetA = Vec2(x: pt.x + 145, y: pt.y - 35)
            let offsetB = Vec2(x: pt.x - 145, y: pt.y + 35)
            for candidate in [offsetA, offsetB] {
                if candidate.distance(to: Self.playerSpawnPos) > 120 {
                    trees.append(PalmTree(id: tid, pos: candidate, radius: 22, phase: Double(tid) * 0.8))
                    tid += 1
                }
            }
        }
        // Scenic trees around Maxplatz, Domberg & Concordia
        let parkTrees: [(Double, Double)] = [
            (3630, 1890), (3860, 2060), (3640, 2110),
            (1960, 2860), (1680, 2780), (1440, 2190), (1590, 2190),
            (3560, 4220), (3820, 4260), (2420, 1680), (2080, 1660)
        ]
        for (tx, ty) in parkTrees {
            trees.append(PalmTree(id: tid, pos: Vec2(x: tx, y: ty), radius: 20, phase: Double(tid) * 1.1))
            tid += 1
        }
        self.palms = trees

        // 7. Destructible Bamberg Street Props (Hydrants, Glowing Altstadt Streetlamps, Market Stalls & Cargo Crates!)
        var props: [StreetProp] = []
        var pid = 0
        let lampColors = ["#FFB45E", "#3FF2FF", "#FF5E9C"]

        // Streetlamps & Hydrants lining the main avenues from Maxplatz → Altes Rathaus → Dom → Concordia → Klein-Venedig!
        let lampCoords: [(Double, Double)] = [
            (3510, 2290), (3410, 2370), (3310, 2450), (3130, 2550), (2940, 2540), (2740, 2520),
            (2510, 2550), (2320, 2660), (2120, 2790), (1950, 2900),
            (3660, 2110), (3760, 1940), (3640, 1860), (3840, 2040),
            (3460, 2660), (3380, 2860), (3440, 3120), (3530, 3420), (3620, 3850),
            (2960, 2180), (2740, 1950), (2490, 1750), (2310, 1620)
        ]
        for (i, (lx, ly)) in lampCoords.enumerated() {
            props.append(StreetProp(id: pid, kind: .streetLamp, pos: Vec2(x: lx, y: ly), colorHex: lampColors[i % lampColors.count]))
            pid += 1
            if i % 2 == 0 {
                props.append(StreetProp(id: pid, kind: .hydrant, pos: Vec2(x: lx + 34, y: ly - 26), colorHex: "#FF4258"))
                pid += 1
            }
        }

        // Colorful Market Umbrellas on Maxplatz & Grüner Markt!
        let marketPalette: [(String, String)] = [("#FF5E9C", "#FFF5FA"), ("#3FF2FF", "#FFFFFF"), ("#FFB45E", "#FFF8EE"), ("#A78BFA", "#FFFFFF")]
        let marketSpots: [(Double, Double)] = [
            (3675, 2030), (3735, 2060), (3795, 2020), (3685, 1950), (3790, 1945),
            (3595, 2150), (3540, 2115), (3485, 2175)
        ]
        for (i, (mx, my)) in marketSpots.enumerated() {
            let p = marketPalette[i % marketPalette.count]
            props.append(StreetProp(id: pid, kind: .umbrella, pos: Vec2(x: mx, y: my), colorHex: p.0, stripeHex: p.1))
            pid += 1
        }

        // Bonus Stash Crates near Schlenkerla, Concordia, Domberg & Klein-Venedig!
        let crateSpots: [(Double, Double)] = [
            (3505, 2325), (3485, 2345), (2665, 2480), (2685, 2460),
            (2260, 1620), (2290, 1635), (3665, 4260), (3690, 4240),
            (1890, 2940), (1910, 2960), (1560, 2360), (3360, 2940)
        ]
        for (cx, cy) in crateSpots {
            props.append(StreetProp(id: pid, kind: .neonCrate, pos: Vec2(x: cx, y: cy), colorHex: "#FFB45E", stripeHex: "#3FF2FF"))
            pid += 1
        }
        self.initialProps = props

        // 8. 4 Bamberg Speed Trap Radar Gates
        self.speedTraps = [
            SpeedTrap(id: "st-rathaus", name: "UNTERE BRÜCKE RADAR", pos: Vec2(x: 3340, y: 2390), isVerticalRoad: false, targetMPH: 95),
            SpeedTrap(id: "st-dom", name: "DOMBERG SPRINT", pos: Vec2(x: 2220, y: 2740), isVerticalRoad: false, targetMPH: 100),
            SpeedTrap(id: "st-venedig", name: "KLEIN-VENEDIG STRIP", pos: Vec2(x: 2560, y: 1840), isVerticalRoad: true, targetMPH: 100),
            SpeedTrap(id: "st-concordia", name: "REGNITZ BOULEVARD", pos: Vec2(x: 3560, y: 3540), isVerticalRoad: true, targetMPH: 105)
        ]

        // 9. 4 Launchable Bamberg Stunt Ramps (including a Regnitz River Jump beside Altes Rathaus!)
        self.stuntRamps = [
            StuntRamp(id: "ramp-regnitz", name: "REGNITZ RIVER JUMP", rect: CGRect(x: 3355, y: 2455, width: 76, height: 64), launchAngle: 2.55),
            StuntRamp(id: "ramp-maxplatz", name: "MAXPLATZ LAUNCH", rect: CGRect(x: 3690, y: 2070, width: 76, height: 64), launchAngle: 2.45),
            StuntRamp(id: "ramp-domberg", name: "DOMBERG SKY JUMP", rect: CGRect(x: 2040, y: 2820, width: 76, height: 64), launchAngle: -0.4),
            StuntRamp(id: "ramp-concordia", name: "CONCORDIA PIER LAUNCH", rect: CGRect(x: 3580, y: 4040, width: 64, height: 76), launchAngle: -.pi / 2)
        ]

        // 10. 24 Spinning 3D Street Pickups (including 1 Golden Atelier Astra Trophy at EVERY Bamberg Landmark!)
        var pickups: [StreetPickup] = []
        var pkid = 0
        for lm in parsedLandmarks {
            // Place trophy slightly offset from solid center so you can always drive right through it!
            let offset = (lm.kind == .maxplatz || lm.kind == .rosengarten) ? Vec2.zero : Vec2(x: 115, y: -65)
            pickups.append(StreetPickup(id: pkid, kind: .astraTrophy, pos: lm.pos + offset))
            pkid += 1
        }
        let cashSpots: [(Double, Double)] = [
            (3455, 2295), (2890, 2530), (2390, 2650), (3520, 3180), (2420, 1740), (1680, 2380)
        ]
        for (x, y) in cashSpots {
            pickups.append(StreetPickup(id: pkid, kind: .cash, pos: Vec2(x: x, y: y)))
            pkid += 1
        }
        let nitroSpots: [(Double, Double)] = [
            (3505, 2255), (3260, 2450), (2640, 2520), (2080, 2810), (3620, 3780), (2750, 1980)
        ]
        for (x, y) in nitroSpots {
            pickups.append(StreetPickup(id: pkid, kind: .nitro, pos: Vec2(x: x, y: y)))
            pkid += 1
        }
        let repairSpots: [(Double, Double)] = [
            (3740, 1995), (2540, 2560), (3480, 2940), (1920, 2880)
        ]
        for (x, y) in repairSpots {
            pickups.append(StreetPickup(id: pkid, kind: .repair, pos: Vec2(x: x, y: y)))
            pkid += 1
        }
        self.initialPickups = pickups
    }

    func landmark(_ kind: BambergLandmarkKind) -> BambergLandmark? {
        landmarks.first(where: { $0.kind == kind })
    }

    func collidesWithBuilding(pos: Vec2, radius: Double) -> BuildingBlock? {
        for b in buildings {
            // Slightly inset collision boxes so tight Bamberg Altstadt streets feel forgiving & fun at 120 MPH!
            let expanded = b.rect.insetBy(dx: -(radius * 0.55), dy: -(radius * 0.55))
            if expanded.contains(CGPoint(x: pos.x, y: pos.y)) {
                return b
            }
        }
        return nil
    }
}
