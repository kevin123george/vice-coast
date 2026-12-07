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

enum VehicleKind: String, CaseIterable, Sendable {
    case cheetah      // 80s wedge supercar
    case palmSpider   // open-top convertible
    case starlightGT  // Atelier Astra cyan/violet coupe
    case viceCab      // sunny yellow taxi
    case muscle       // classic amber cruiser
    case police       // VCPD patrol cruiser

    var displayName: String {
        switch self {
        case .cheetah: "CHEETAH '86"
        case .palmSpider: "PALM SPIDER"
        case .starlightGT: "STARLIGHT GT"
        case .viceCab: "VICE CAB"
        case .muscle: "SUNSET GT"
        case .police: "VCPD CRUISER"
        }
    }

    var width: Double {
        switch self {
        case .cheetah: 28
        case .palmSpider: 26
        case .starlightGT: 27
        case .viceCab: 28
        case .muscle: 30
        case .police: 28
        }
    }

    var length: Double {
        switch self {
        case .cheetah: 54
        case .palmSpider: 50
        case .starlightGT: 52
        case .viceCab: 52
        case .muscle: 56
        case .police: 54
        }
    }

    var maxSpeed: Double {
        switch self {
        case .cheetah: 560
        case .palmSpider: 500
        case .starlightGT: 535
        case .viceCab: 430
        case .muscle: 485
        case .police: 525
        }
    }

    var acceleration: Double {
        switch self {
        case .cheetah: 460
        case .palmSpider: 430
        case .starlightGT: 450
        case .viceCab: 340
        case .muscle: 400
        case .police: 440
        }
    }

    var turnRate: Double {
        switch self {
        case .cheetah: 3.1
        case .palmSpider: 3.45
        case .starlightGT: 3.25
        case .viceCab: 2.85
        case .muscle: 2.75
        case .police: 3.2
        }
    }

    var isConvertible: Bool {
        self == .palmSpider
    }

    var defaultColorHex: String {
        switch self {
        case .cheetah: "#FF5E9C"     // flamingo pink
        case .palmSpider: "#3FF2FF"  // holo turquoise
        case .starlightGT: "#A78BFA" // sunset violet
        case .viceCab: "#FFD15C"     // taxi yellow
        case .muscle: "#FFB45E"      // studio lamp amber
        case .police: "#F2FAFF"      // VCPD white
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
    let height: Double // 2.5D parallax extrusion height
    let roofHex: String
    let wallHex: String
    let neonTrimHex: String
    let hasPool: Bool
}

struct PalmTree: Identifiable, Sendable {
    let id: Int
    let pos: Vec2
    let radius: Double
    let phase: Double
}

struct BeachUmbrella: Identifiable, Sendable {
    let id: Int
    let pos: Vec2
    let colorHex: String
    let stripeHex: String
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
    var cash: Int = 500
    var score: Int = 0
    var highScore: Int = 0
    var wantedLevel: Int = 0 // 0...5
    var wantedHeat: Double = 0 // 0...500
    var wantedCooldown: Double = 0
    var missionsCompleted: Int = 0
    var stuntsLanded: Int = 0
    var speedTrapsBeaten: Int = 0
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
