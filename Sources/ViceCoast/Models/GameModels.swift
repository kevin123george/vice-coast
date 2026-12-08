import Foundation
import SwiftUI

struct Vec2: Equatable, Sendable {
    var x: Double
    var y: Double

    static let zero = Vec2(x: 0, y: 0)

    var length: Double { sqrt(x * x + y * y) }
    var lengthSquared: Double { x * x + y * y }

    func normalized() -> Vec2 {
        let len = length
        guard len > 0.0001 else { return .zero }
        return Vec2(x: x / len, y: y / len)
    }

    func distance(to other: Vec2) -> Double {
        hypot(x - other.x, y - other.y)
    }

    static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: Vec2, s: Double) -> Vec2 { Vec2(x: a.x * s, y: a.y * s) }
}

enum TimeOfDay: Int, CaseIterable, Sendable {
    case sunny = 0
    case sunset = 1
    case neonNight = 2

    var label: String {
        switch self {
        case .sunny: "SUNNY"
        case .sunset: "SUNSET"
        case .neonNight: "NEON NIGHT"
        }
    }

    var icon: String {
        switch self {
        case .sunny: "sun.max.fill"
        case .sunset: "sunset.fill"
        case .neonNight: "moon.stars.fill"
        }
    }

    var tintHex: String {
        switch self {
        case .sunny: "#FFB45E"
        case .sunset: "#FF5E9C"
        case .neonNight: "#3FF2FF"
        }
    }

    func next() -> TimeOfDay {
        TimeOfDay(rawValue: (rawValue + 1) % Self.allCases.count) ?? .sunny
    }
}

enum CameraMode: Int, CaseIterable, Sendable {
    case chase3D = 0
    case hood3D = 1
    case wideChase3D = 2

    var label: String {
        switch self {
        case .chase3D: "3D CHASE"
        case .hood3D: "3D HOOD"
        case .wideChase3D: "3D WIDE"
        }
    }

    var icon: String {
        switch self {
        case .chase3D: "car.rear.waves.up"
        case .hood3D: "gauge.with.needle.fill"
        case .wideChase3D: "video.fill"
        }
    }

    func next() -> CameraMode {
        CameraMode(rawValue: (rawValue + 1) % Self.allCases.count) ?? .chase3D
    }
}

enum RadioStation: Int, CaseIterable, Sendable {
    case viceFM = 1
    case palmGroove = 2
    case nightdrive = 3
    case off = 0

    var label: String {
        switch self {
        case .viceFM: "VICE FM 86.4"
        case .palmGroove: "PALM GROOVE 98.1"
        case .nightdrive: "NIGHTDRIVE 104.7"
        case .off: "RADIO OFF"
        }
    }

    var genreTag: String {
        switch self {
        case .viceFM: "80s OUTRUN SYNTHWAVE · 112 BPM"
        case .palmGroove: "MIAMI BEACH DISCO-FUNK · 104 BPM"
        case .nightdrive: "TURBO NEON DARKSYNTH · 126 BPM"
        case .off: "ENGINE & CITY AUDIO ONLY"
        }
    }

    var tintHex: String {
        switch self {
        case .viceFM: "#FF5E9C"
        case .palmGroove: "#FFB45E"
        case .nightdrive: "#A78BFA"
        case .off: "#8899AA"
        }
    }

    func next() -> RadioStation {
        switch self {
        case .viceFM: .palmGroove
        case .palmGroove: .nightdrive
        case .nightdrive: .off
        case .off: .viceFM
        }
    }
}

enum WeaponKind: Int, CaseIterable, Sendable {
    case blaster = 1
    case rocket = 2
    case grenade = 3

    var label: String {
        switch self {
        case .blaster: "PLASMA SMG"
        case .rocket: "NEON ROCKET"
        case .grenade: "PULSE GRENADE"
        }
    }

    var shortKey: String { "\(rawValue)" }

    var accentHex: String {
        switch self {
        case .blaster: "#3FF2FF"
        case .rocket: "#FF5E9C"
        case .grenade: "#FFB45E"
        }
    }

    var cooldown: Double {
        switch self {
        case .blaster: 0.14
        case .rocket: 0.62
        case .grenade: 0.55
        }
    }

    func next() -> WeaponKind {
        switch self {
        case .blaster: .rocket
        case .rocket: .grenade
        case .grenade: .blaster
        }
    }
}

enum VehicleKind: String, CaseIterable, Sendable {
    case cheetah      // 80s wedge supercar
    case palmSpider   // open-top convertible
    case starlightGT  // Atelier Astra cyan/violet coupe
    case viceCab      // sunny yellow taxi
    case muscle       // classic amber cruiser
    case police       // VCPD patrol cruiser
    case interceptor  // ★3+ high-speed VCPD pursuit supercar
    case swat         // ★4+ armored VCPD Enforcer van

    var displayName: String {
        switch self {
        case .cheetah: "CHEETAH '86"
        case .palmSpider: "PALM SPIDER"
        case .starlightGT: "STARLIGHT GT"
        case .viceCab: "VICE CAB"
        case .muscle: "SUNSET GT"
        case .police: "VCPD CRUISER"
        case .interceptor: "VCPD TURBO"
        case .swat: "VCPD ENFORCER"
        }
    }

    var width: Double {
        switch self {
        case .cheetah: 15
        case .palmSpider: 14
        case .starlightGT: 15
        case .viceCab: 15
        case .muscle: 16
        case .police: 15
        case .interceptor: 15
        case .swat: 18
        }
    }

    var length: Double {
        switch self {
        case .cheetah: 29
        case .palmSpider: 27
        case .starlightGT: 28
        case .viceCab: 28
        case .muscle: 30
        case .police: 29
        case .interceptor: 29
        case .swat: 34
        }
    }

    var maxSpeed: Double {
        switch self {
        case .cheetah: 310
        case .palmSpider: 280
        case .starlightGT: 295
        case .viceCab: 245
        case .muscle: 270
        case .police: 290
        case .interceptor: 315
        case .swat: 250
        }
    }

    var acceleration: Double {
        switch self {
        case .cheetah: 290
        case .palmSpider: 270
        case .starlightGT: 280
        case .viceCab: 225
        case .muscle: 255
        case .police: 275
        case .interceptor: 300
        case .swat: 230
        }
    }

    var turnRate: Double {
        switch self {
        case .cheetah: 3.25
        case .palmSpider: 3.65
        case .starlightGT: 3.45
        case .viceCab: 3.05
        case .muscle: 3.0
        case .police: 3.35
        case .interceptor: 3.45
        case .swat: 2.55
        }
    }

    var baseHealth: Double {
        switch self {
        case .swat: 185
        case .muscle, .police, .interceptor: 120
        default: 100
        }
    }

    var isConvertible: Bool {
        self == .palmSpider
    }

    var isLawEnforcement: Bool {
        self == .police || self == .interceptor || self == .swat
    }

    var defaultColorHex: String {
        switch self {
        case .cheetah: "#FF5E9C"
        case .palmSpider: "#3FF2FF"
        case .starlightGT: "#A78BFA"
        case .viceCab: "#FFD15C"
        case .muscle: "#FFB45E"
        case .police: "#F2FAFF"
        case .interceptor: "#182235"
        case .swat: "#1D2A3F"
        }
    }
}

struct Vehicle: Identifiable, Sendable {
    let id: UUID
    var kind: VehicleKind
    var pos: Vec2
    var vel: Vec2 = .zero
    var angle: Double // radians, 0 = +X
    var speed: Double = 0
    var steerVisual: Double = 0
    var colorHex: String
    var health: Double = 100
    var heightZ: Double = 0 // airborne height from stunt jumps!
    var velZ: Double = 0
    var isPlayerOwned: Bool = false
    var isTrafficAI: Bool = false
    var isPoliceAI: Bool = false
    var aiTargetSpeed: Double = 155
    var aiTurnCooldown: Double = 0
    var sirenPhase: Double = 0
    var drifting: Bool = false
    var braking: Bool = false
    var nitroActive: Bool = false
    var isBurning: Bool = false
    var burnTimer: Double = 0
    var isWrecked: Bool = false
    var wreckTimer: Double = 0
}

enum PickupKind: Sendable {
    case cash
    case nitro
    case repair
    case astraTrophy
}

struct StreetPickup: Identifiable, Sendable {
    let id: Int
    let kind: PickupKind
    let pos: Vec2
    var respawnTimer: Double = 0 // 0 = available; >0 = respawning (trophies stay collected once!)
    var collectedForever: Bool = false

    var accentHex: String {
        switch kind {
        case .cash: "#2FD38F"
        case .nitro: "#3FF2FF"
        case .repair: "#FF5E9C"
        case .astraTrophy: "#FFB45E"
        }
    }
}

struct Pedestrian: Identifiable, Sendable {
    let id: UUID
    var pos: Vec2
    var angle: Double
    var walkSpeed: Double
    var shirtHex: String
    var hairHex: String
    var stridePhase: Double
    var fleeTimer: Double = 0
}

enum StreetPropKind: Sendable {
    case hydrant
    case streetLamp
    case umbrella
    case neonCrate
}

struct StreetProp: Identifiable, Sendable {
    let id: Int
    let kind: StreetPropKind
    var pos: Vec2
    var vel: Vec2 = .zero
    var angle: Double = 0
    var spin: Double = 0
    var intact: Bool = true
    var sprayTimer: Double = 0 // hydrant water geyser duration
    var colorHex: String
    var stripeHex: String = "#FFFFFF"
}

struct Projectile: Identifiable, Sendable {
    let id = UUID()
    let kind: WeaponKind
    var pos: Vec2
    var vel: Vec2
    var heightZ: Double = 8
    var velZ: Double = 0
    var life: Double
    let fromPlayer: Bool
    let colorHex: String
}

struct ExplosionRing: Identifiable, Sendable {
    let id = UUID()
    let pos: Vec2
    var radius: Double
    let maxRadius: Double
    var life: Double
    let maxLife: Double
    let colorHex: String
}

struct PoliceChopper: Sendable {
    var active: Bool = false
    var pos: Vec2 = Vec2(x: 1980, y: 1100)
    var angle: Double = 0
    var rotorAngle: Double = 0
    var spotlightPos: Vec2 = Vec2(x: 1980, y: 1100)
}

struct SkidMark: Sendable {
    let from: Vec2
    let to: Vec2
    let alpha: Double
}

struct Particle: Sendable {
    var pos: Vec2
    var vel: Vec2
    var colorHex: String
    var size: Double
    var life: Double
    var maxLife: Double
}

struct FloatingBanner: Identifiable, Sendable {
    let id = UUID()
    let title: String
    let subtitle: String
    let accentHex: String
    var remaining: Double
}

struct BuildingBlock: Identifiable, Sendable {
    let id: String
    let name: String?
    let rect: CGRect
    let polygon: [Vec2] // Exact real OSM oriented polygon footprint!
    let height: Double // building height in real meters
    let roofHex: String
    let wallHex: String
    let neonTrimHex: String
    let hasPool: Bool
    var isHalfTimbered: Bool = false
    var isGabled: Bool = true
}

struct BambergPark: Sendable {
    let name: String
    let points: [Vec2]
}

enum BambergLandmarkKind: String, CaseIterable, Sendable {
    case rathaus
    case dom
    case venedig
    case schlenkerla
    case rosengarten
    case concordia
    case neueResidenz = "neue_residenz"
    case maxplatz

    var displayName: String {
        switch self {
        case .rathaus: "ALTES RATHAUS"
        case .dom: "BAMBERGER DOM"
        case .venedig: "KLEIN-VENEDIG"
        case .schlenkerla: "SCHLENKERLA"
        case .rosengarten: "ROSENGARTEN"
        case .concordia: "CONCORDIA"
        case .neueResidenz: "NEUE RESIDENZ"
        case .maxplatz: "MAXPLATZ"
        }
    }

    var accentHex: String {
        switch self {
        case .rathaus: "#FFB45E"
        case .dom: "#3FF2FF"
        case .venedig: "#FF5E9C"
        case .schlenkerla: "#FFB45E"
        case .rosengarten: "#7CF5D4"
        case .concordia: "#FFD15C"
        case .neueResidenz: "#A78BFA"
        case .maxplatz: "#3FF2FF"
        }
    }
}

struct BambergLandmark: Identifiable, Sendable {
    let id: String
    let kind: BambergLandmarkKind
    let pos: Vec2
    let size: Vec2
    let yaw: Double
}

struct BambergRoad: Sendable {
    let name: String
    let kind: String // primary, secondary, tertiary, residential, pedestrian, etc.
    let points: [Vec2]
    let width: Double
    let isBridge: Bool
    let bounds: CGRect
}

struct BambergBridge: Sendable {
    let name: String
    let points: [Vec2]
    let halfWidth: Double
}

struct PalmTree: Identifiable, Sendable {
    let id: Int
    let pos: Vec2
    let radius: Double
    let phase: Double
}

struct SpeedTrap: Identifiable, Sendable {
    let id: String
    let name: String
    let pos: Vec2
    let isVerticalRoad: Bool
    let targetMPH: Int
    var cooldown: Double = 0
}

struct StuntRamp: Identifiable, Sendable {
    let id: String
    let name: String
    let rect: CGRect
    let launchAngle: Double
    var cooldown: Double = 0
}

enum MissionKind: Sendable {
    case heistEscape
    case hotDelivery
    case speedBlitz
    case stuntRun
    case vipTaxi
    case chaosRampage
}

struct ActiveMission: Sendable {
    let kind: MissionKind
    let title: String
    let objective: String
    let targetPos: Vec2
    let rewardCash: Int
    var timeRemaining: Double
    var stage: Int // 0 = pickup/trigger, 1 = dropoff/escape
    var secondaryTarget: Vec2?
    var progressCount: Int = 0
    var requiredCount: Int = 1
}

struct PlayerState: Sendable {
    var pos: Vec2
    var angle: Double = 0
    var stridePhase: Double = 0
    var vehicleID: UUID?
    var health: Double = 100
    var nitro: Double = 100 // 0...100 rechargeable turbo!
    var weapon: WeaponKind = .blaster
    var fireCooldown: Double = 0
    var cash: Int = 500
    var score: Int = 0
    var highScore: Int = 0
    var wantedLevel: Int = 0 // 0...5
    var wantedHeat: Double = 0 // 0...500
    var wantedCooldown: Double = 0
    var comboMultiplier: Int = 1
    var comboTimer: Double = 0
    var activeDriftScore: Double = 0
    var trophiesFound: Int = 0
    var missionsCompleted: Int = 0
    var stuntsLanded: Int = 0
    var speedTrapsBeaten: Int = 0
    var chaosCount: Int = 0
}

struct ViceSaveData: Codable, Sendable {
    var highScore: Int = 0
    var bestCash: Int = 500
    var missionsCompleted: Int = 0
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        } else {
            r = 0.25; g = 0.95; b = 1.0
        }
        self.init(red: r, green: g, blue: b)
    }
}
