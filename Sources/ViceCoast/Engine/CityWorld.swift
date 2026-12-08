import CoreGraphics
import Foundation

/// Procedural 16-Bit Sunny & Neon Vice Beach City (2800 x 2200 world):
/// - West: Downtown Plaza, Vice Vault, Pay 'n' Spray Garage, Neon Marina
/// - Center: Art Deco Hotel Row (Coral Palms, Flamingo Plaza, Starlight Club, Sunset Towers)
/// - East: Ocean Drive, Palm-Lined Boardwalk, Golden Beach, and Turquoise Atlantic Surf
struct CityWorld: Sendable {
    static let width: Double = 2800
    static let height: Double = 2200

    // Road centerlines (each road is 128px wide -> 2 lanes + sidewalks)
    static let roadWidth: Double = 128
    static let verticalRoadXs: [Double] = [240, 820, 1400, 1980]
    static let horizontalRoadYs: [Double] = [240, 800, 1360, 1920]

    // Coastal geography (East side)
    static let boardwalkX: Double = 2110
    static let beachSandX: Double = 2180
    static let oceanWaterX: Double = 2500

    // Pay 'n' Spray Garage zone
    static let sprayShopRect = CGRect(x: 340, y: 1470, width: 140, height: 110)

    let buildings: [BuildingBlock]
    let palms: [PalmTree]
    let initialProps: [StreetProp]
    let initialPickups: [StreetPickup]
    let speedTraps: [SpeedTrap]
    let stuntRamps: [StuntRamp]

    static let shared = CityWorld()

    init() {
        self.buildings = [
            // Row 0 — North Vice
            BuildingBlock(id: "b-bank", name: "VICE VAULT", rect: CGRect(x: 355, y: 355, width: 170, height: 150), height: 46, roofHex: "#2A344B", wallHex: "#1E2638", neonTrimHex: "#3FF2FF", hasPool: false),
            BuildingBlock(id: "b-tower1", name: nil, rect: CGRect(x: 550, y: 355, width: 155, height: 325), height: 58, roofHex: "#F5C4A8", wallHex: "#C98D72", neonTrimHex: "#FF6EA8", hasPool: false),
            BuildingBlock(id: "b-plaza", name: "FLAMINGO PLAZA", rect: CGRect(x: 940, y: 355, width: 340, height: 170), height: 42, roofHex: "#FF9EC4", wallHex: "#D16995", neonTrimHex: "#3FF2FF", hasPool: true),
            BuildingBlock(id: "b-condo1", name: nil, rect: CGRect(x: 940, y: 550, width: 155, height: 135), height: 34, roofHex: "#B8F2E6", wallHex: "#77BFA3", neonTrimHex: "#FFB45E", hasPool: false),
            BuildingBlock(id: "b-condo2", name: nil, rect: CGRect(x: 1120, y: 550, width: 160, height: 135), height: 38, roofHex: "#FFE1A8", wallHex: "#C9A165", neonTrimHex: "#FF5E9C", hasPool: false),
            BuildingBlock(id: "b-coral", name: "CORAL PALMS", rect: CGRect(x: 1520, y: 355, width: 340, height: 325), height: 52, roofHex: "#FFB5A7", wallHex: "#D97B6C", neonTrimHex: "#3FF2FF", hasPool: true),

            // Row 1 — Midtown & Neon Strip
            BuildingBlock(id: "b-studio", name: "ATELIER CLUB", rect: CGRect(x: 355, y: 915, width: 345, height: 160), height: 44, roofHex: "#202A42", wallHex: "#151D30", neonTrimHex: "#3FF2FF", hasPool: false),
            BuildingBlock(id: "b-arcade", name: "ARCADE 86", rect: CGRect(x: 355, y: 1100, width: 160, height: 145), height: 30, roofHex: "#CDB4DB", wallHex: "#8E73A3", neonTrimHex: "#FFB45E", hasPool: false),
            BuildingBlock(id: "b-motel", name: nil, rect: CGRect(x: 540, y: 1100, width: 160, height: 145), height: 28, roofHex: "#9BF6FF", wallHex: "#5BAEC2", neonTrimHex: "#FF5E9C", hasPool: false),
            BuildingBlock(id: "b-mid1", name: "STARLIGHT", rect: CGRect(x: 940, y: 915, width: 170, height: 330), height: 64, roofHex: "#FFD6A5", wallHex: "#CC9764", neonTrimHex: "#3FF2FF", hasPool: false),
            BuildingBlock(id: "b-mid2", name: "PALM COURT", rect: CGRect(x: 1135, y: 915, width: 145, height: 330), height: 40, roofHex: "#A0E7E5", wallHex: "#5BA8A6", neonTrimHex: "#FF6EA8", hasPool: true),
            BuildingBlock(id: "b-ocean1", name: "OCEAN VIEW", rect: CGRect(x: 1520, y: 915, width: 340, height: 160), height: 48, roofHex: "#FFCAD4", wallHex: "#CE8A98", neonTrimHex: "#FFB45E", hasPool: false),
            BuildingBlock(id: "b-ocean2", name: "MALIBU SUITE", rect: CGRect(x: 1520, y: 1100, width: 340, height: 145), height: 44, roofHex: "#B5E2FA", wallHex: "#6DA7C7", neonTrimHex: "#3FF2FF", hasPool: true),

            // Row 2 — South Harbor & Spray District
            BuildingBlock(id: "b-garage-wing", name: "AUTO LAB", rect: CGRect(x: 515, y: 1475, width: 185, height: 325), height: 32, roofHex: "#33415C", wallHex: "#202A3D", neonTrimHex: "#FFB45E", hasPool: false),
            BuildingBlock(id: "b-south-pad", name: nil, rect: CGRect(x: 355, y: 1630, width: 135, height: 170), height: 28, roofHex: "#FDE2E4", wallHex: "#C99CA1", neonTrimHex: "#3FF2FF", hasPool: false),
            BuildingBlock(id: "b-marina", name: "NEON MARINA", rect: CGRect(x: 940, y: 1475, width: 340, height: 165), height: 40, roofHex: "#90DBF4", wallHex: "#529CB5", neonTrimHex: "#FF5E9C", hasPool: true),
            BuildingBlock(id: "b-docks", name: nil, rect: CGRect(x: 940, y: 1665, width: 340, height: 135), height: 34, roofHex: "#FBF8CC", wallHex: "#C4BF7A", neonTrimHex: "#3FF2FF", hasPool: false),
            BuildingBlock(id: "b-sunset", name: "SUNSET TOWER", rect: CGRect(x: 1520, y: 1475, width: 340, height: 325), height: 56, roofHex: "#FFAFCC", wallHex: "#C77193", neonTrimHex: "#FFB45E", hasPool: true)
        ]

        // Swaying palm trees along Ocean Drive boardwalk, median strips & beach edge
        var treeList: [PalmTree] = []
        var tid = 0
        for y in stride(from: 170.0, through: 2040.0, by: 130.0) {
            treeList.append(PalmTree(id: tid, pos: Vec2(x: 2078, y: y), radius: 22, phase: Double(tid) * 0.7))
            tid += 1
            treeList.append(PalmTree(id: tid, pos: Vec2(x: 2215, y: y + 55), radius: 24, phase: Double(tid) * 1.1))
            tid += 1
        }
        let cornerPalms: [(Double, Double)] = [
            (325, 325), (725, 325), (905, 325), (1305, 325), (1485, 325), (1885, 325),
            (325, 885), (725, 885), (905, 885), (1305, 885), (1485, 885), (1885, 885),
            (325, 1445), (725, 1445), (905, 1445), (1305, 1445), (1485, 1445), (1885, 1445)
        ]
        for (px, py) in cornerPalms {
            treeList.append(PalmTree(id: tid, pos: Vec2(x: px, y: py), radius: 18, phase: Double(tid) * 0.9))
            tid += 1
        }
        self.palms = treeList

        // Destructible Street Props: Beach Umbrellas, Fire Hydrants, Street Lamps, Neon Crates!
        var propList: [StreetProp] = []
        var pid = 0

        // 1. Striped Beach Umbrellas along Golden Beach (can be blasted & scattered!)
        let umbPalette: [(String, String)] = [
            ("#FF5E9C", "#FFF5FA"),
            ("#3FF2FF", "#FFFFFF"),
            ("#FFB45E", "#FFF8EE"),
            ("#A78BFA", "#FFFFFF")
        ]
        for idx in 0..<14 {
            let y = 260.0 + Double(idx) * 128.0
            let x = 2310.0 + ((idx % 2 == 0) ? 18.0 : 72.0)
            let p = umbPalette[idx % umbPalette.count]
            propList.append(StreetProp(id: pid, kind: .umbrella, pos: Vec2(x: x, y: y), colorHex: p.0, stripeHex: p.1))
            pid += 1
        }

        // 2. Fire Hydrants along sidewalks (smash for sparkling water geyser + chaos bonus!)
        let hydrantCoords: [(Double, Double)] = [
            (1902, 420), (1902, 710), (1902, 1020), (1902, 1255), (1902, 1580), (1902, 1820),
            (1322, 440), (1322, 1000), (1322, 1560),
            (742, 440), (742, 1000), (742, 1560),
            (902, 725), (1482, 725), (902, 1285), (1482, 1285), (510, 1445), (1120, 1445)
        ]
        for (hx, hy) in hydrantCoords {
            propList.append(StreetProp(id: pid, kind: .hydrant, pos: Vec2(x: hx, y: hy), colorHex: "#FF4258"))
            pid += 1
        }

        // 3. Glowing Art-Deco Street Lamps (cast light pools in Sunset & Neon Night, smashable!)
        let lampColors = ["#FFB45E", "#3FF2FF", "#FF5E9C"]
        for (idx, y) in stride(from: 360.0, through: 1840.0, by: 240.0).enumerated() {
            propList.append(StreetProp(id: pid, kind: .streetLamp, pos: Vec2(x: 1906, y: y), colorHex: lampColors[idx % lampColors.count]))
            pid += 1
            propList.append(StreetProp(id: pid, kind: .streetLamp, pos: Vec2(x: 2054, y: y + 110), colorHex: lampColors[(idx + 1) % lampColors.count]))
            pid += 1
            propList.append(StreetProp(id: pid, kind: .streetLamp, pos: Vec2(x: 1326, y: y + 60), colorHex: lampColors[(idx + 2) % lampColors.count]))
            pid += 1
            propList.append(StreetProp(id: pid, kind: .streetLamp, pos: Vec2(x: 746, y: y + 60), colorHex: lampColors[idx % lampColors.count]))
            pid += 1
        }

        // 4. Bonus Neon Cargo Crates near Marina, Arcade 86 & Ocean Pier (smash for $75 cash!)
        let crateCoords: [(Double, Double)] = [
            (922, 1650), (922, 1685), (1298, 1660),
            (338, 1220), (338, 1255),
            (1898, 1815), (1898, 1850),
            (522, 338), (558, 338),
            (1505, 895), (2135, 1080), (2135, 1115)
        ]
        for (cx, cy) in crateCoords {
            propList.append(StreetProp(id: pid, kind: .neonCrate, pos: Vec2(x: cx, y: cy), colorHex: "#FFB45E", stripeHex: "#3FF2FF"))
            pid += 1
        }

        self.initialProps = propList

        // 24 Spinning 3D Street Pickups: Cash, Nitro Canisters, Repair Wrenches & 8 Golden Atelier Astra Trophies!
        var pickups: [StreetPickup] = []
        var pkid = 0
        let cashSpots: [(Double, Double)] = [
            (1980, 920), (1980, 1520), (1400, 560), (820, 1080), (1110, 800), (540, 1920)
        ]
        for (x, y) in cashSpots {
            pickups.append(StreetPickup(id: pkid, kind: .cash, pos: Vec2(x: x, y: y)))
            pkid += 1
        }
        let nitroSpots: [(Double, Double)] = [
            (1980, 1290), (1980, 620), (1400, 960), (1110, 240), (820, 1480), (540, 800)
        ]
        for (x, y) in nitroSpots {
            pickups.append(StreetPickup(id: pkid, kind: .nitro, pos: Vec2(x: x, y: y)))
            pkid += 1
        }
        let repairSpots: [(Double, Double)] = [
            (1980, 1740), (820, 520), (1400, 1620), (240, 1120)
        ]
        for (x, y) in repairSpots {
            pickups.append(StreetPickup(id: pkid, kind: .repair, pos: Vec2(x: x, y: y)))
            pkid += 1
        }
        let trophySpots: [(Double, Double)] = [
            (2150, 420), (2150, 1860), (440, 290), (1110, 540),
            (1900, 1040), (335, 1140), (1110, 1650), (2360, 1080)
        ]
        for (x, y) in trophySpots {
            pickups.append(StreetPickup(id: pkid, kind: .astraTrophy, pos: Vec2(x: x, y: y)))
            pkid += 1
        }
        self.initialPickups = pickups

        // 4 Radar Speed Trap Gates along main avenues
        self.speedTraps = [
            SpeedTrap(id: "st-ocean", name: "OCEAN DRIVE RADAR", pos: Vec2(x: 1980, y: 1080), isVerticalRoad: true, targetMPH: 105),
            SpeedTrap(id: "st-north", name: "SUNSET BLVD TRAP", pos: Vec2(x: 1110, y: 240), isVerticalRoad: false, targetMPH: 110),
            SpeedTrap(id: "st-mid", name: "FLAMINGO STRAIGHT", pos: Vec2(x: 1110, y: 1360), isVerticalRoad: false, targetMPH: 105),
            SpeedTrap(id: "st-west", name: "DOWNTOWN EXPRESS", pos: Vec2(x: 820, y: 1640), isVerticalRoad: true, targetMPH: 110)
        ]

        // 4 Launchable Stunt Ramps
        self.stuntRamps = [
            StuntRamp(id: "ramp-beach", name: "OCEAN PIER LAUNCH", rect: CGRect(x: 1948, y: 520, width: 64, height: 84), launchAngle: -.pi / 2),
            StuntRamp(id: "ramp-mid", name: "MIDTOWN FLYOVER", rect: CGRect(x: 1368, y: 1050, width: 64, height: 84), launchAngle: .pi / 2),
            StuntRamp(id: "ramp-south", name: "HARBOR JUMP", rect: CGRect(x: 1080, y: 1888, width: 84, height: 64), launchAngle: 0),
            StuntRamp(id: "ramp-north", name: "PALM BOULEVARD", rect: CGRect(x: 500, y: 768, width: 84, height: 64), launchAngle: 0)
        ]
    }

    func isOnRoad(_ pos: Vec2) -> Bool {
        let half = Self.roadWidth / 2.0
        for rx in Self.verticalRoadXs where abs(pos.x - rx) <= half {
            if pos.y >= 160 && pos.y <= Self.height - 160 { return true }
        }
        for ry in Self.horizontalRoadYs where abs(pos.y - ry) <= half {
            if pos.x >= 160 && pos.x <= 2050 { return true }
        }
        return false
    }

    func collidesWithBuilding(pos: Vec2, radius: Double) -> BuildingBlock? {
        for b in buildings {
            let expanded = b.rect.insetBy(dx: -radius, dy: -radius)
            if expanded.contains(CGPoint(x: pos.x, y: pos.y)) {
                return b
            }
        }
        return nil
    }
}
