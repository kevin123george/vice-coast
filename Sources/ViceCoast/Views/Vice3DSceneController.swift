import AppKit
import CoreGraphics
import SceneKit
import SwiftUI

/// Metal-backed Procedural PS1/PS2 Low-Poly 3D Retro Vice Coast World & 60fps Entity Controller
@MainActor
final class Vice3DSceneController {
    static let worldScale: CGFloat = 0.2 // 2800x2200 world -> 560x440 3D meters

    let scene = SCNScene()
    let cameraNode = SCNNode()

    private let sunLightNode = SCNNode()
    private let ambientLightNode = SCNNode()
    private let outrunSunNode = SCNNode()
    private let oceanNode = SCNNode()
    private let missionBeaconNode = SCNNode()
    private let missionBeaconMat = SCNMaterial()

    // Cached materials / textures
    private var buildingTrimMaterials: [(SCNMaterial, NSColor)] = []
    private var buildingWallMaterials: [(SCNMaterial, NSImage, NSImage)] = [] // mat, dayTex, nightEmissiveTex
    private var lampGlowNodes: [SCNNode] = []
    private var palmCrownNodes: [(SCNNode, Double)] = []

    // Dynamic entities
    private struct VehicleRig {
        let root: SCNNode
        let bodyNodes: [SCNNode]
        let headlightNode: SCNNode
        let nitroNode: SCNNode
        let sirenLeft: SCNNode?
        let sirenRight: SCNNode?
        let fireNode: SCNNode
        var lastColorHex: String
        var wasWrecked: Bool = false
    }

    private var vehicleRigs: [UUID: VehicleRig] = [:]
    private var pedNodes: [UUID: (root: SCNNode, leftLeg: SCNNode, rightLeg: SCNNode)] = [:]
    private var propNodes: [Int: (root: SCNNode, glow: SCNNode?)] = [:]
    private var playerFootRig: (root: SCNNode, leftLeg: SCNNode, rightLeg: SCNNode, weaponBar: SCNNode)?

    // Overhead VCPD Chopper
    private let chopperRoot = SCNNode()
    private let chopperRotor = SCNNode()
    private let chopperBeam = SCNNode()

    // Pooled nodes for zero-allocation 60fps projectiles, explosions & particles
    private var projectilePool: [SCNNode] = []
    private var explosionPool: [(sphere: SCNNode, ring: SCNNode)] = []
    private var particlePool: [SCNNode] = []

    private var currentTimeOfDay: TimeOfDay?

    init() {
        setupCameraAndLights()
        buildStaticCity()
        buildChopper()
        buildMissionBeacon()
        buildPools()
        applyTimeOfDay(.sunny, force: true)
    }

    // MARK: - Coordinate Conversion

    private func pos3D(_ v: Vec2, y: Double = 0) -> SCNVector3 {
        SCNVector3(CGFloat(v.x) * Self.worldScale, CGFloat(y) * Self.worldScale, CGFloat(v.y) * Self.worldScale)
    }

    private func nsColor(_ hex: String, alpha: CGFloat = 1.0) -> NSColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    // MARK: - Camera & Lighting

    private func setupCameraAndLights() {
        let cam = SCNCamera()
        cam.zNear = 0.8
        cam.zFar = 780
        cam.fieldOfView = 58
        cameraNode.camera = cam
        cameraNode.position = SCNVector3(393, 18, 265)
        scene.rootNode.addChildNode(cameraNode)

        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = 1250
        sun.castsShadow = false
        sunLightNode.light = sun
        sunLightNode.eulerAngles = SCNVector3(-0.72, 0.55, 0)
        scene.rootNode.addChildNode(sunLightNode)

        let amb = SCNLight()
        amb.type = .ambient
        amb.intensity = 520
        ambientLightNode.light = amb
        scene.rootNode.addChildNode(ambientLightNode)

        // Giant Retro Outrun Striped Sun on the Eastern Atlantic Horizon!
        let sunGeo = SCNPlane(width: 240, height: 240)
        let sunMat = SCNMaterial()
        sunMat.diffuse.contents = Self.makeOutrunSunTexture()
        sunMat.emission.contents = Self.makeOutrunSunTexture()
        sunMat.lightingModel = .constant
        sunMat.isDoubleSided = true
        sunMat.writesToDepthBuffer = false
        sunGeo.materials = [sunMat]
        outrunSunNode.geometry = sunGeo
        outrunSunNode.position = SCNVector3(820, 115, 220)
        outrunSunNode.eulerAngles = SCNVector3(0, -CGFloat.pi / 2, 0)
        scene.rootNode.addChildNode(outrunSunNode)
    }

    // MARK: - Static 3D Vice Beach City

    private func buildStaticCity() {
        let s = Self.worldScale
        let world = CityWorld.shared

        // 1. Base tropical turf ground
        let turfGeo = SCNPlane(width: CGFloat(CityWorld.width) * s + 320, height: CGFloat(CityWorld.height) * s + 320)
        turfGeo.firstMaterial?.diffuse.contents = nsColor("#295A4F")
        turfGeo.firstMaterial?.roughness.contents = 1.0
        let turfNode = SCNNode(geometry: turfGeo)
        turfNode.eulerAngles.x = -.pi / 2
        turfNode.position = SCNVector3(CGFloat(CityWorld.width) * s * 0.5, -0.18, CGFloat(CityWorld.height) * s * 0.5)
        scene.rootNode.addChildNode(turfNode)

        // 2. City concrete sidewalk deck (slightly raised above roads for true curb depth!)
        let sidewalkW = CGFloat(CityWorld.boardwalkX - 110) * s
        let sidewalkH = CGFloat(CityWorld.height - 220) * s
        let sidewalkGeo = SCNPlane(width: sidewalkW, height: sidewalkH)
        let swMat = SCNMaterial()
        swMat.diffuse.contents = Self.makeGridTileTexture(base: nsColor("#D6C8B4"), line: nsColor("#BDAE98"))
        swMat.diffuse.contentsTransform = SCNMatrix4MakeScale(46, 46, 1)
        swMat.diffuse.wrapS = .repeat
        swMat.diffuse.wrapT = .repeat
        swMat.diffuse.magnificationFilter = .nearest
        sidewalkGeo.materials = [swMat]
        let sidewalkNode = SCNNode(geometry: sidewalkGeo)
        sidewalkNode.eulerAngles.x = -.pi / 2
        sidewalkNode.position = SCNVector3(CGFloat(110 + (CityWorld.boardwalkX - 110) * 0.5) * s, -0.08, CGFloat(CityWorld.height * 0.5) * s)
        scene.rootNode.addChildNode(sidewalkNode)

        // 3. Wooden Boardwalk & Golden Sand Beach
        let bwGeo = SCNPlane(width: CGFloat(CityWorld.beachSandX - CityWorld.boardwalkX) * s, height: CGFloat(CityWorld.height) * s)
        let bwMat = SCNMaterial()
        bwMat.diffuse.contents = Self.makeGridTileTexture(base: nsColor("#C89B6E"), line: nsColor("#9E744C"))
        bwMat.diffuse.contentsTransform = SCNMatrix4MakeScale(4, 90, 1)
        bwMat.diffuse.wrapS = .repeat
        bwMat.diffuse.wrapT = .repeat
        bwMat.diffuse.magnificationFilter = .nearest
        bwGeo.materials = [bwMat]
        let bwNode = SCNNode(geometry: bwGeo)
        bwNode.eulerAngles.x = -.pi / 2
        bwNode.position = SCNVector3(CGFloat((CityWorld.boardwalkX + CityWorld.beachSandX) * 0.5) * s, -0.02, CGFloat(CityWorld.height * 0.5) * s)
        scene.rootNode.addChildNode(bwNode)

        let sandGeo = SCNPlane(width: CGFloat(CityWorld.oceanWaterX - CityWorld.beachSandX + 70) * s, height: CGFloat(CityWorld.height + 240) * s)
        let sandMat = SCNMaterial()
        sandMat.diffuse.contents = nsColor("#F3CE84")
        sandGeo.materials = [sandMat]
        let sandNode = SCNNode(geometry: sandGeo)
        sandNode.eulerAngles.x = -.pi / 2
        sandNode.position = SCNVector3(CGFloat((CityWorld.beachSandX + CityWorld.oceanWaterX + 35) * 0.5) * s, -0.10, CGFloat(CityWorld.height * 0.5) * s)
        scene.rootNode.addChildNode(sandNode)

        // 4. Shimmering Turquoise Atlantic Ocean Plane (extends to horizon!)
        let oceanGeo = SCNPlane(width: 480, height: CGFloat(CityWorld.height + 600) * s)
        let oceanMat = SCNMaterial()
        oceanMat.diffuse.contents = Self.makeOceanTexture()
        oceanMat.diffuse.contentsTransform = SCNMatrix4MakeScale(24, 34, 1)
        oceanMat.diffuse.wrapS = .repeat
        oceanMat.diffuse.wrapT = .repeat
        oceanMat.diffuse.magnificationFilter = .nearest
        oceanMat.specular.contents = NSColor.white.withAlphaComponent(0.35)
        oceanGeo.materials = [oceanMat]
        oceanNode.geometry = oceanGeo
        oceanNode.eulerAngles.x = -.pi / 2
        oceanNode.position = SCNVector3(CGFloat(CityWorld.oceanWaterX) * s + 240, -0.14, CGFloat(CityWorld.height * 0.5) * s)
        scene.rootNode.addChildNode(oceanNode)

        // Shoreline white foam strip
        let foamGeo = SCNPlane(width: 2.2, height: CGFloat(CityWorld.height) * s)
        foamGeo.firstMaterial?.diffuse.contents = NSColor.white.withAlphaComponent(0.85)
        foamGeo.firstMaterial?.emission.contents = nsColor("#3FF2FF", alpha: 0.35)
        let foamNode = SCNNode(geometry: foamGeo)
        foamNode.eulerAngles.x = -.pi / 2
        foamNode.position = SCNVector3(CGFloat(CityWorld.oceanWaterX) * s + 1.2, -0.07, CGFloat(CityWorld.height * 0.5) * s)
        scene.rootNode.addChildNode(foamNode)

        // 5. Asphalt Avenues & Dashed Yellow Centerlines
        let vRoadTex = Self.makeRoadTexture(vertical: true)
        let hRoadTex = Self.makeRoadTexture(vertical: false)

        for rx in CityWorld.verticalRoadXs {
            let len = CGFloat(CityWorld.height - 352) * s
            let rGeo = SCNPlane(width: CGFloat(CityWorld.roadWidth) * s, height: len)
            let rMat = SCNMaterial()
            rMat.diffuse.contents = vRoadTex
            rMat.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 32, 1)
            rMat.diffuse.wrapS = .repeat
            rMat.diffuse.wrapT = .repeat
            rMat.diffuse.magnificationFilter = .nearest
            rGeo.materials = [rMat]
            let rNode = SCNNode(geometry: rGeo)
            rNode.eulerAngles.x = -.pi / 2
            rNode.position = SCNVector3(CGFloat(rx) * s, 0.0, CGFloat(CityWorld.height * 0.5) * s)
            scene.rootNode.addChildNode(rNode)
        }

        for ry in CityWorld.horizontalRoadYs {
            let len = CGFloat(1868) * s
            let rGeo = SCNPlane(width: len, height: CGFloat(CityWorld.roadWidth) * s)
            let rMat = SCNMaterial()
            rMat.diffuse.contents = hRoadTex
            rMat.diffuse.contentsTransform = SCNMatrix4MakeScale(32, 1, 1)
            rMat.diffuse.wrapS = .repeat
            rMat.diffuse.wrapT = .repeat
            rMat.diffuse.magnificationFilter = .nearest
            rGeo.materials = [rMat]
            let rNode = SCNNode(geometry: rGeo)
            rNode.eulerAngles.x = -.pi / 2
            rNode.position = SCNVector3(CGFloat(176 + 1868 * 0.5) * s, 0.01, CGFloat(ry) * s)
            scene.rootNode.addChildNode(rNode)
        }

        // Intersection asphalt patches (cleanly cover crossing dashes)
        for rx in CityWorld.verticalRoadXs {
            for ry in CityWorld.horizontalRoadYs {
                let sq = SCNPlane(width: CGFloat(CityWorld.roadWidth) * s, height: CGFloat(CityWorld.roadWidth) * s)
                sq.firstMaterial?.diffuse.contents = nsColor("#292E3C")
                let sqNode = SCNNode(geometry: sq)
                sqNode.eulerAngles.x = -.pi / 2
                sqNode.position = SCNVector3(CGFloat(rx) * s, 0.02, CGFloat(ry) * s)
                scene.rootNode.addChildNode(sqNode)
            }
        }

        // 6. 3D Art-Deco Skyscrapers with Retro Pixel Window Facades & Neon Trims!
        for b in world.buildings {
            build3DBuilding(b)
        }

        // 7. 3D Swaying Tropical Palm Trees
        for palm in world.palms {
            build3DPalmTree(palm)
        }

        // 8. 3D Wedge Stunt Ramps
        for ramp in world.stuntRamps {
            build3DStuntRamp(ramp)
        }

        // 9. 3D Speed Trap Neon Radar Arches
        for trap in world.speedTraps {
            build3DSpeedTrapArch(trap)
        }

        // 10. 3D Pay 'n' Spray Drive-In Garage Bay
        buildPayNSprayBay()
    }

    private func build3DBuilding(_ b: BuildingBlock) {
        let s = Self.worldScale
        let bw = CGFloat(b.rect.width) * s
        let bd = CGFloat(b.rect.height) * s
        let bh = CGFloat(b.height) * 0.88 // Towering 3D pastel Miami hotels!

        let dayTex = Self.makeBuildingFacadeTexture(wallColor: nsColor(b.wallHex), accentColor: nsColor(b.neonTrimHex), night: false)
        let nightEmissive = Self.makeBuildingFacadeTexture(wallColor: .black, accentColor: nsColor(b.neonTrimHex), night: true)

        let wallMat = SCNMaterial()
        wallMat.diffuse.contents = dayTex
        wallMat.diffuse.wrapS = .repeat
        wallMat.diffuse.wrapT = .repeat
        wallMat.diffuse.magnificationFilter = .nearest
        wallMat.diffuse.contentsTransform = SCNMatrix4MakeScale(max(1, round(bw / 14)), max(1, round(bh / 14)), 1)
        wallMat.emission.wrapS = .repeat
        wallMat.emission.wrapT = .repeat
        wallMat.emission.magnificationFilter = .nearest
        wallMat.emission.contentsTransform = wallMat.diffuse.contentsTransform
        buildingWallMaterials.append((wallMat, dayTex, nightEmissive))

        let roofMat = SCNMaterial()
        roofMat.diffuse.contents = nsColor(b.roofHex)

        let box = SCNBox(width: bw, height: bh, length: bd, chamferRadius: 0.3)
        box.materials = [wallMat, wallMat, wallMat, wallMat, roofMat, roofMat]

        let node = SCNNode(geometry: box)
        node.position = SCNVector3(CGFloat(b.rect.midX) * s, bh * 0.5, CGFloat(b.rect.midY) * s)
        scene.rootNode.addChildNode(node)

        // Glowing 3D Art-Deco Neon Roof Collar!
        let trimColor = nsColor(b.neonTrimHex)
        let trimMat = SCNMaterial()
        trimMat.diffuse.contents = trimColor
        trimMat.emission.contents = trimColor
        buildingTrimMaterials.append((trimMat, trimColor))

        let collar = SCNBox(width: bw + 0.8, height: 1.0, length: bd + 0.8, chamferRadius: 0.15)
        collar.materials = [trimMat]
        let collarNode = SCNNode(geometry: collar)
        collarNode.position = SCNVector3(0, bh * 0.5 - 0.6, 0)
        node.addChildNode(collarNode)

        // Mid-tower neon accent band on tall skyscrapers
        if b.height >= 44 {
            let midBand = SCNBox(width: bw + 0.5, height: 0.6, length: bd + 0.5, chamferRadius: 0.1)
            midBand.materials = [trimMat]
            let midNode = SCNNode(geometry: midBand)
            midNode.position = SCNVector3(0, 0, 0)
            node.addChildNode(midNode)
        }

        // Optional glowing turquoise rooftop pool!
        if b.hasPool {
            let pool = SCNBox(width: min(bw * 0.48, 12), height: 0.4, length: min(bd * 0.36, 7), chamferRadius: 0.1)
            let poolMat = SCNMaterial()
            poolMat.diffuse.contents = nsColor("#3FF2FF")
            poolMat.emission.contents = nsColor("#3FF2FF", alpha: 0.55)
            pool.materials = [poolMat]
            let poolNode = SCNNode(geometry: pool)
            poolNode.position = SCNVector3(0, bh * 0.5 + 0.25, 0)
            node.addChildNode(poolNode)
        }

        // Rooftop Neon Sign Board (visible from Ocean Drive!)
        if let name = b.name {
            let signTex = Self.makeNeonSignTexture(text: name, color: trimColor)
            let signGeo = SCNPlane(width: min(bw * 0.86, 28), height: 4.8)
            let signMat = SCNMaterial()
            signMat.diffuse.contents = signTex
            signMat.emission.contents = signTex
            signMat.isDoubleSided = true
            signMat.lightingModel = .constant
            signGeo.materials = [signMat]
            let signNode = SCNNode(geometry: signGeo)
            signNode.position = SCNVector3(0, bh * 0.5 + 3.2, 0)
            // Face Ocean Drive (+X) so cruising players read the glowing rooftop signs!
            signNode.eulerAngles.y = .pi / 2
            node.addChildNode(signNode)
        }
    }

    private func build3DPalmTree(_ palm: PalmTree) {
        let s = Self.worldScale
        let root = SCNNode()
        root.position = SCNVector3(CGFloat(palm.pos.x) * s, 0, CGFloat(palm.pos.y) * s)

        // Slightly curved low-poly palm trunk
        let trunkH: CGFloat = 13.5 + CGFloat(palm.id % 4) * 1.4
        let trunk = SCNCylinder(radius: 0.55, height: trunkH)
        trunk.radialSegmentCount = 6
        trunk.firstMaterial?.diffuse.contents = nsColor("#7D5636")
        let trunkNode = SCNNode(geometry: trunk)
        trunkNode.position = SCNVector3(0, trunkH * 0.5, 0)
        trunkNode.eulerAngles.z = CGFloat(sin(palm.phase) * 0.08)
        root.addChildNode(trunkNode)

        // Crown with 7 arched low-poly emerald fronds
        let crown = SCNNode()
        crown.position = SCNVector3(CGFloat(-sin(palm.phase) * 0.8), trunkH, 0)
        let frondMatA = SCNMaterial(); frondMatA.diffuse.contents = nsColor("#2FB373"); frondMatA.isDoubleSided = true
        let frondMatB = SCNMaterial(); frondMatB.diffuse.contents = nsColor("#45D48D"); frondMatB.isDoubleSided = true

        for i in 0..<7 {
            let frondGeo = SCNBox(width: 5.4, height: 0.22, length: 1.5, chamferRadius: 0.08)
            frondGeo.materials = [i % 2 == 0 ? frondMatA : frondMatB]
            let pivot = SCNNode()
            pivot.eulerAngles.y = CGFloat(i) * (2.0 * .pi / 7.0)
            let leaf = SCNNode(geometry: frondGeo)
            leaf.position = SCNVector3(2.8, -0.35, 0)
            leaf.eulerAngles.z = -0.32
            pivot.addChildNode(leaf)
            crown.addChildNode(pivot)
        }
        root.addChildNode(crown)
        palmCrownNodes.append((crown, palm.phase))
        scene.rootNode.addChildNode(root)
    }

    private func build3DStuntRamp(_ ramp: StuntRamp) {
        let s = Self.worldScale
        let root = SCNNode()
        root.position = SCNVector3(CGFloat(ramp.rect.midX) * s, 0, CGFloat(ramp.rect.midY) * s)
        root.eulerAngles.y = CGFloat(-ramp.launchAngle)

        let rampLen = CGFloat(max(ramp.rect.width, ramp.rect.height)) * s
        let rampWid = CGFloat(min(ramp.rect.width, ramp.rect.height)) * s

        // Sloped wedge deck
        let deck = SCNBox(width: rampLen, height: 0.6, length: rampWid, chamferRadius: 0.05)
        let mat = SCNMaterial()
        mat.diffuse.contents = nsColor("#FFB45E")
        mat.emission.contents = nsColor("#FFB45E", alpha: 0.25)
        deck.materials = [mat]
        let deckNode = SCNNode(geometry: deck)
        deckNode.position = SCNVector3(0, 1.9, 0)
        deckNode.eulerAngles.z = 0.26
        root.addChildNode(deckNode)

        // Glowing cyan side rails
        let railMat = SCNMaterial()
        railMat.diffuse.contents = nsColor("#3FF2FF")
        railMat.emission.contents = nsColor("#3FF2FF")
        for side in [-1.0, 1.0] {
            let rail = SCNBox(width: rampLen, height: 0.55, length: 0.45, chamferRadius: 0.05)
            rail.materials = [railMat]
            let rn = SCNNode(geometry: rail)
            rn.position = SCNVector3(0, 2.25, CGFloat(side) * (rampWid * 0.5))
            rn.eulerAngles.z = 0.26
            root.addChildNode(rn)
        }

        scene.rootNode.addChildNode(root)
    }

    private func build3DSpeedTrapArch(_ trap: SpeedTrap) {
        let s = Self.worldScale
        let root = SCNNode()
        root.position = SCNVector3(CGFloat(trap.pos.x) * s, 0, CGFloat(trap.pos.y) * s)
        if !trap.isVerticalRoad { root.eulerAngles.y = .pi / 2 }

        let pillarMat = SCNMaterial()
        pillarMat.diffuse.contents = nsColor("#1A2338")
        let neonMat = SCNMaterial()
        neonMat.diffuse.contents = nsColor("#FF5E9C")
        neonMat.emission.contents = nsColor("#FF5E9C")

        let span = CGFloat(CityWorld.roadWidth) * s + 1.8
        for side in [-1.0, 1.0] {
            let post = SCNBox(width: 1.0, height: 11.5, length: 1.0, chamferRadius: 0.1)
            post.materials = [pillarMat]
            let pn = SCNNode(geometry: post)
            pn.position = SCNVector3(CGFloat(side) * span * 0.5, 5.75, 0)
            root.addChildNode(pn)
        }
        let bar = SCNBox(width: span + 1.0, height: 1.2, length: 1.2, chamferRadius: 0.1)
        bar.materials = [neonMat]
        let bn = SCNNode(geometry: bar)
        bn.position = SCNVector3(0, 11.5, 0)
        root.addChildNode(bn)

        // Glowing radar line across road
        let strip = SCNPlane(width: span - 1.5, height: 1.4)
        strip.firstMaterial?.diffuse.contents = nsColor("#3FF2FF", alpha: 0.75)
        strip.firstMaterial?.emission.contents = nsColor("#3FF2FF", alpha: 0.85)
        let sn = SCNNode(geometry: strip)
        sn.eulerAngles.x = -.pi / 2
        sn.position = SCNVector3(0, 0.06, 0)
        root.addChildNode(sn)

        scene.rootNode.addChildNode(root)
    }

    private func buildPayNSprayBay() {
        let s = Self.worldScale
        let rect = CityWorld.sprayShopRect
        let root = SCNNode()
        root.position = SCNVector3(CGFloat(rect.midX) * s, 0, CGFloat(rect.midY) * s)

        let w = CGFloat(rect.width) * s
        let d = CGFloat(rect.height) * s

        // Glowing amber garage pad
        let pad = SCNPlane(width: w, height: d)
        pad.firstMaterial?.diffuse.contents = nsColor("#141E30")
        pad.firstMaterial?.emission.contents = nsColor("#FFB45E", alpha: 0.22)
        let padNode = SCNNode(geometry: pad)
        padNode.eulerAngles.x = -.pi / 2
        padNode.position = SCNVector3(0, 0.05, 0)
        root.addChildNode(padNode)

        // Open canopy posts + neon roof sign
        let canopy = SCNBox(width: w, height: 1.4, length: d, chamferRadius: 0.2)
        let mat = SCNMaterial()
        mat.diffuse.contents = nsColor("#1A2438")
        canopy.materials = [mat]
        let canopyNode = SCNNode(geometry: canopy)
        canopyNode.position = SCNVector3(0, 9.5, 0)
        root.addChildNode(canopyNode)

        let signTex = Self.makeNeonSignTexture(text: "PAY 'N' SPRAY", color: nsColor("#FFB45E"))
        let sign = SCNPlane(width: w * 0.9, height: 3.4)
        let sm = SCNMaterial()
        sm.diffuse.contents = signTex
        sm.emission.contents = signTex
        sm.isDoubleSided = true
        sm.lightingModel = .constant
        sign.materials = [sm]
        let sn = SCNNode(geometry: sign)
        sn.position = SCNVector3(0, 12.2, 0)
        root.addChildNode(sn)

        scene.rootNode.addChildNode(root)
    }

    private func buildMissionBeacon() {
        let cyl = SCNCylinder(radius: 4.5, height: 65)
        cyl.radialSegmentCount = 14
        missionBeaconMat.diffuse.contents = nsColor("#3FF2FF", alpha: 0.24)
        missionBeaconMat.emission.contents = nsColor("#3FF2FF", alpha: 0.55)
        missionBeaconMat.isDoubleSided = true
        missionBeaconMat.writesToDepthBuffer = false
        cyl.materials = [missionBeaconMat]
        missionBeaconNode.geometry = cyl
        missionBeaconNode.isHidden = true
        scene.rootNode.addChildNode(missionBeaconNode)
    }

    private func buildChopper() {
        // Fuselage
        let body = SCNBox(width: 9.5, height: 3.2, length: 4.2, chamferRadius: 1.0)
        body.firstMaterial?.diffuse.contents = nsColor("#172236")
        let bodyNode = SCNNode(geometry: body)
        chopperRoot.addChildNode(bodyNode)

        // Cyan cockpit canopy
        let glass = SCNBox(width: 3.8, height: 2.2, length: 3.6, chamferRadius: 0.8)
        glass.firstMaterial?.diffuse.contents = nsColor("#3FF2FF")
        glass.firstMaterial?.emission.contents = nsColor("#3FF2FF", alpha: 0.45)
        let glassNode = SCNNode(geometry: glass)
        glassNode.position = SCNVector3(3.2, 0.2, 0)
        chopperRoot.addChildNode(glassNode)

        // Tail boom
        let tail = SCNBox(width: 8.5, height: 1.0, length: 1.0, chamferRadius: 0.2)
        tail.firstMaterial?.diffuse.contents = nsColor("#1C2940")
        let tailNode = SCNNode(geometry: tail)
        tailNode.position = SCNVector3(-8.0, 0.5, 0)
        chopperRoot.addChildNode(tailNode)

        // Spinning 4-blade rotor
        let bladeMat = SCNMaterial()
        bladeMat.diffuse.contents = NSColor.white.withAlphaComponent(0.82)
        bladeMat.emission.contents = nsColor("#3FF2FF", alpha: 0.35)
        let b1 = SCNBox(width: 20, height: 0.16, length: 0.85, chamferRadius: 0.05)
        b1.materials = [bladeMat]
        let b2 = SCNBox(width: 0.85, height: 0.16, length: 20, chamferRadius: 0.05)
        b2.materials = [bladeMat]
        chopperRotor.addChildNode(SCNNode(geometry: b1))
        chopperRotor.addChildNode(SCNNode(geometry: b2))
        chopperRotor.position = SCNVector3(0, 2.3, 0)
        chopperRoot.addChildNode(chopperRotor)

        // Volumetric translucent searchlight cone!
        let cone = SCNCone(topRadius: 0.9, bottomRadius: 11.5, height: 42)
        cone.radialSegmentCount = 16
        let coneMat = SCNMaterial()
        coneMat.diffuse.contents = nsColor("#FFFCE0", alpha: 0.16)
        coneMat.emission.contents = nsColor("#FFFCE0", alpha: 0.24)
        coneMat.isDoubleSided = true
        coneMat.writesToDepthBuffer = false
        cone.materials = [coneMat]
        chopperBeam.geometry = cone
        chopperBeam.position = SCNVector3(3.5, -21, 0)
        chopperRoot.addChildNode(chopperBeam)

        chopperRoot.isHidden = true
        scene.rootNode.addChildNode(chopperRoot)
    }

    private func buildPools() {
        for _ in 0..<48 {
            let n = SCNNode(geometry: SCNSphere(radius: 0.7))
            n.isHidden = true
            scene.rootNode.addChildNode(n)
            projectilePool.append(n)
        }
        for _ in 0..<10 {
            let sph = SCNNode(geometry: SCNSphere(radius: 1.0))
            let sm = SCNMaterial()
            sm.lightingModel = .constant
            sm.writesToDepthBuffer = false
            sph.geometry?.materials = [sm]
            sph.isHidden = true
            scene.rootNode.addChildNode(sph)

            let ring = SCNNode(geometry: SCNTorus(ringRadius: 1.0, pipeRadius: 0.16))
            let rm = SCNMaterial()
            rm.lightingModel = .constant
            rm.writesToDepthBuffer = false
            ring.geometry?.materials = [rm]
            ring.isHidden = true
            scene.rootNode.addChildNode(ring)
            explosionPool.append((sph, ring))
        }
        for _ in 0..<140 {
            let n = SCNNode(geometry: SCNBox(width: 0.9, height: 0.9, length: 0.9, chamferRadius: 0.15))
            let pm = SCNMaterial()
            pm.lightingModel = .constant
            n.geometry?.materials = [pm]
            n.isHidden = true
            scene.rootNode.addChildNode(n)
            particlePool.append(n)
        }
    }

    // MARK: - Low-Poly 3D Entity Builders

    private func makeVehicleRig(_ v: Vehicle) -> VehicleRig {
        let s = Self.worldScale
        let len = CGFloat(v.kind.length) * s
        let wid = CGFloat(v.kind.width) * s
        let root = SCNNode()

        let paintMat = SCNMaterial()
        paintMat.diffuse.contents = nsColor(v.colorHex)
        paintMat.specular.contents = NSColor.white.withAlphaComponent(0.55)
        paintMat.shininess = 0.7

        // Lower body chassis
        let chassisH: CGFloat = v.kind == .swat ? 2.4 : 1.55
        let chassisGeo = SCNBox(width: len, height: chassisH, length: wid, chamferRadius: 0.35)
        chassisGeo.materials = [paintMat]
        let chassisNode = SCNNode(geometry: chassisGeo)
        chassisNode.position = SCNVector3(0, chassisH * 0.5 + 0.65, 0)
        root.addChildNode(chassisNode)

        var paintableNodes: [SCNNode] = [chassisNode]

        // Cabin / Convertible Interior / SWAT Box
        let glassMat = SCNMaterial()
        glassMat.diffuse.contents = nsColor("#162438")
        glassMat.specular.contents = nsColor("#9BF6FF", alpha: 0.85)
        glassMat.shininess = 0.9

        if v.kind.isConvertible {
            // Open-top Palm Spider convertible: dark cabin tub + cream seats + cyan windshield + driver!
            let tub = SCNBox(width: len * 0.44, height: 0.45, length: wid * 0.78, chamferRadius: 0.1)
            tub.firstMaterial?.diffuse.contents = nsColor("#1A2233")
            let tubN = SCNNode(geometry: tub)
            tubN.position = SCNVector3(-len * 0.04, chassisH + 0.68, 0)
            root.addChildNode(tubN)

            let seatMat = SCNMaterial(); seatMat.diffuse.contents = nsColor("#F7E6D4")
            for sz in [-wid * 0.22, wid * 0.22] {
                let seat = SCNBox(width: len * 0.14, height: 0.95, length: wid * 0.28, chamferRadius: 0.12)
                seat.materials = [seatMat]
                let sn = SCNNode(geometry: seat)
                sn.position = SCNVector3(-len * 0.14, chassisH + 1.0, sz)
                root.addChildNode(sn)
            }
            // Angled windshield
            let wind = SCNBox(width: 0.35, height: 1.25, length: wid * 0.82, chamferRadius: 0.08)
            wind.materials = [glassMat]
            let wn = SCNNode(geometry: wind)
            wn.position = SCNVector3(len * 0.17, chassisH + 1.15, 0)
            wn.eulerAngles.z = 0.45
            root.addChildNode(wn)
            // Driver head & sunglasses silhouette
            let drv = SCNBox(width: 0.85, height: 0.95, length: 0.85, chamferRadius: 0.2)
            drv.firstMaterial?.diffuse.contents = nsColor("#FFB45E")
            let dn = SCNNode(geometry: drv)
            dn.position = SCNVector3(-len * 0.04, chassisH + 1.35, -wid * 0.20)
            root.addChildNode(dn)
        } else if v.kind == .swat {
            let box = SCNBox(width: len * 0.74, height: 2.2, length: wid * 0.92, chamferRadius: 0.2)
            box.materials = [paintMat]
            let bn = SCNNode(geometry: box)
            bn.position = SCNVector3(-len * 0.10, chassisH + 1.65, 0)
            root.addChildNode(bn)
            paintableNodes.append(bn)
        } else {
            let cabin = SCNBox(width: len * 0.48, height: 1.35, length: wid * 0.82, chamferRadius: 0.3)
            cabin.materials = [glassMat, glassMat, glassMat, glassMat, paintMat, paintMat]
            let cn = SCNNode(geometry: cabin)
            cn.position = SCNVector3(-len * 0.03, chassisH + 1.2, 0)
            root.addChildNode(cn)
            paintableNodes.append(cn)
        }

        // Iconic 80s Rear Spoiler for Cheetah & Interceptor!
        if v.kind == .cheetah || v.kind == .interceptor {
            let wing = SCNBox(width: 1.1, height: 0.28, length: wid * 0.98, chamferRadius: 0.08)
            wing.materials = [paintMat]
            let wn = SCNNode(geometry: wing)
            wn.position = SCNVector3(-len * 0.44, chassisH + 1.45, 0)
            root.addChildNode(wn)
            paintableNodes.append(wn)
        }

        // Vice Cab glowing roof sign
        if v.kind == .viceCab {
            let sign = SCNBox(width: 1.2, height: 0.65, length: 2.2, chamferRadius: 0.1)
            sign.firstMaterial?.diffuse.contents = NSColor.white
            sign.firstMaterial?.emission.contents = nsColor("#FFD15C")
            let sn = SCNNode(geometry: sign)
            sn.position = SCNVector3(0, chassisH + 2.15, 0)
            root.addChildNode(sn)
        }

        // 4 Low-Poly Wheels
        let wheelMat = SCNMaterial(); wheelMat.diffuse.contents = nsColor("#14171F")
        for wx in [-len * 0.30, len * 0.30] {
            for wz in [-wid * 0.48, wid * 0.48] {
                let wheel = SCNCylinder(radius: 0.78, height: 0.55)
                wheel.radialSegmentCount = 8
                wheel.materials = [wheelMat]
                let wn = SCNNode(geometry: wheel)
                wn.eulerAngles.x = .pi / 2
                wn.position = SCNVector3(wx, 0.78, wz)
                root.addChildNode(wn)
            }
        }

        // Headlights (+X) & Taillights (-X)
        let hlMat = SCNMaterial(); hlMat.diffuse.contents = nsColor("#FFF9D6"); hlMat.emission.contents = nsColor("#FFF9D6")
        let tlMat = SCNMaterial(); tlMat.diffuse.contents = nsColor("#FF3B5C"); tlMat.emission.contents = nsColor("#FF3B5C")
        for sz in [-wid * 0.32, wid * 0.32] {
            let hl = SCNNode(geometry: SCNBox(width: 0.25, height: 0.52, length: 1.0, chamferRadius: 0.05))
            hl.geometry?.materials = [hlMat]
            hl.position = SCNVector3(len * 0.50, chassisH * 0.5 + 0.65, sz)
            root.addChildNode(hl)

            let tl = SCNNode(geometry: SCNBox(width: 0.25, height: 0.48, length: 1.0, chamferRadius: 0.05))
            tl.geometry?.materials = [tlMat]
            tl.position = SCNVector3(-len * 0.50, chassisH * 0.5 + 0.65, sz)
            root.addChildNode(tl)
        }

        // 3D Headlight Beams (shown in Sunset & Neon Night!)
        let headlightNode = SCNNode()
        let beamMat = SCNMaterial()
        beamMat.diffuse.contents = nsColor("#FFF8D2", alpha: 0.22)
        beamMat.emission.contents = nsColor("#FFF8D2", alpha: 0.26)
        beamMat.writesToDepthBuffer = false
        beamMat.isDoubleSided = true
        for sz in [-wid * 0.28, wid * 0.28] {
            let beam = SCNCone(topRadius: 0.35, bottomRadius: 3.4, height: 22)
            beam.radialSegmentCount = 10
            beam.materials = [beamMat]
            let bn = SCNNode(geometry: beam)
            bn.eulerAngles.z = .pi / 2
            bn.position = SCNVector3(len * 0.5 + 11, 1.05, sz)
            headlightNode.addChildNode(bn)
        }
        headlightNode.isHidden = true
        root.addChildNode(headlightNode)

        // Twin 3D Nitro Afterburner Flame Cones!
        let nitroNode = SCNNode()
        let flameMat = SCNMaterial()
        flameMat.diffuse.contents = nsColor("#3FF2FF")
        flameMat.emission.contents = nsColor("#3FF2FF")
        flameMat.lightingModel = .constant
        for sz in [-wid * 0.24, wid * 0.24] {
            let cone = SCNCone(topRadius: 0.05, bottomRadius: 0.68, height: 4.4)
            cone.radialSegmentCount = 8
            cone.materials = [flameMat]
            let fn = SCNNode(geometry: cone)
            fn.eulerAngles.z = .pi / 2
            fn.position = SCNVector3(-len * 0.5 - 2.2, 0.95, sz)
            nitroNode.addChildNode(fn)
        }
        nitroNode.isHidden = true
        root.addChildNode(nitroNode)

        // Law Enforcement Flashing Red/Blue 3D Lightbars!
        var sirenL: SCNNode?
        var sirenR: SCNNode?
        if v.kind.isLawEnforcement {
            let barY: CGFloat = v.kind == .swat ? (chassisH + 2.95) : (chassisH + 2.05)
            let barX: CGFloat = v.kind == .swat ? (len * 0.18) : 0
            let lGeo = SCNBox(width: 0.95, height: 0.55, length: wid * 0.34, chamferRadius: 0.1)
            let rGeo = SCNBox(width: 0.95, height: 0.55, length: wid * 0.34, chamferRadius: 0.1)
            let sl = SCNNode(geometry: lGeo); sl.position = SCNVector3(barX, barY, -wid * 0.20)
            let sr = SCNNode(geometry: rGeo); sr.position = SCNVector3(barX, barY, wid * 0.20)
            root.addChildNode(sl)
            root.addChildNode(sr)
            sirenL = sl
            sirenR = sr
        }

        // Engine Fire Glow Orb (shown when burning!)
        let fireGeo = SCNSphere(radius: 1.8)
        let fMat = SCNMaterial()
        fMat.diffuse.contents = nsColor("#FFB45E", alpha: 0.85)
        fMat.emission.contents = nsColor("#FF5A64")
        fMat.lightingModel = .constant
        fireGeo.materials = [fMat]
        let fireNode = SCNNode(geometry: fireGeo)
        fireNode.position = SCNVector3(len * 0.28, chassisH + 1.2, 0)
        fireNode.isHidden = true
        root.addChildNode(fireNode)

        scene.rootNode.addChildNode(root)
        return VehicleRig(
            root: root,
            bodyNodes: paintableNodes,
            headlightNode: headlightNode,
            nitroNode: nitroNode,
            sirenLeft: sirenL,
            sirenRight: sirenR,
            fireNode: fireNode,
            lastColorHex: v.colorHex
        )
    }

    private func makePedRig(shirtHex: String, hairHex: String, isPlayer: Bool) -> (root: SCNNode, leftLeg: SCNNode, rightLeg: SCNNode, weaponBar: SCNNode) {
        let root = SCNNode()
        let scale: CGFloat = isPlayer ? 1.15 : 1.0

        let torso = SCNBox(width: 1.1 * scale, height: 1.55 * scale, length: 1.65 * scale, chamferRadius: 0.2)
        torso.firstMaterial?.diffuse.contents = nsColor(shirtHex)
        let torsoNode = SCNNode(geometry: torso)
        torsoNode.position = SCNVector3(0, 2.25 * scale, 0)
        root.addChildNode(torsoNode)

        let head = SCNBox(width: 1.05 * scale, height: 1.05 * scale, length: 1.05 * scale, chamferRadius: 0.25)
        head.firstMaterial?.diffuse.contents = nsColor(hairHex)
        let headNode = SCNNode(geometry: head)
        headNode.position = SCNVector3(0, 3.55 * scale, 0)
        root.addChildNode(headNode)

        let legMat = SCNMaterial(); legMat.diffuse.contents = nsColor("#1E283B")
        let legGeo = SCNBox(width: 0.65 * scale, height: 1.45 * scale, length: 0.65 * scale, chamferRadius: 0.1)
        legGeo.materials = [legMat]
        let leftLeg = SCNNode(geometry: legGeo); leftLeg.position = SCNVector3(0, 0.75 * scale, -0.45 * scale)
        let rightLeg = SCNNode(geometry: legGeo); rightLeg.position = SCNVector3(0, 0.75 * scale, 0.45 * scale)
        root.addChildNode(leftLeg)
        root.addChildNode(rightLeg)

        let weaponGeo = SCNBox(width: 2.2 * scale, height: 0.4 * scale, length: 0.4 * scale, chamferRadius: 0.08)
        weaponGeo.firstMaterial?.diffuse.contents = nsColor("#3FF2FF")
        weaponGeo.firstMaterial?.emission.contents = nsColor("#3FF2FF")
        let weaponBar = SCNNode(geometry: weaponGeo)
        weaponBar.position = SCNVector3(1.3 * scale, 2.3 * scale, 0.55 * scale)
        weaponBar.isHidden = !isPlayer
        root.addChildNode(weaponBar)

        scene.rootNode.addChildNode(root)
        return (root, leftLeg, rightLeg, weaponBar)
    }

    private func makePropNode(_ prop: StreetProp) -> (root: SCNNode, glow: SCNNode?) {
        let root = SCNNode()
        var glowNode: SCNNode?

        switch prop.kind {
        case .hydrant:
            let cyl = SCNCylinder(radius: 0.75, height: 2.2)
            cyl.radialSegmentCount = 8
            cyl.firstMaterial?.diffuse.contents = nsColor("#FF4258")
            let cn = SCNNode(geometry: cyl); cn.position = SCNVector3(0, 1.1, 0)
            root.addChildNode(cn)
            let cap = SCNSphere(radius: 0.78)
            cap.firstMaterial?.diffuse.contents = nsColor("#FFD15C")
            let capN = SCNNode(geometry: cap); capN.position = SCNVector3(0, 2.2, 0)
            root.addChildNode(capN)

        case .streetLamp:
            let pole = SCNCylinder(radius: 0.28, height: 11.5)
            pole.radialSegmentCount = 6
            pole.firstMaterial?.diffuse.contents = nsColor("#242D40")
            let pn = SCNNode(geometry: pole); pn.position = SCNVector3(0, 5.75, 0)
            root.addChildNode(pn)

            let bulb = SCNSphere(radius: 0.85)
            let bm = SCNMaterial()
            bm.diffuse.contents = nsColor(prop.colorHex)
            bm.emission.contents = nsColor(prop.colorHex)
            bulb.materials = [bm]
            let bn = SCNNode(geometry: bulb); bn.position = SCNVector3(0, 11.7, 0)
            root.addChildNode(bn)

            // Ground light halo disc for Sunset & Neon Night
            let halo = SCNPlane(width: 24, height: 24)
            let hm = SCNMaterial()
            hm.diffuse.contents = Self.makeRadialGlowTexture(color: nsColor(prop.colorHex))
            hm.emission.contents = Self.makeRadialGlowTexture(color: nsColor(prop.colorHex))
            hm.lightingModel = .constant
            hm.writesToDepthBuffer = false
            halo.materials = [hm]
            let hn = SCNNode(geometry: halo)
            hn.eulerAngles.x = -.pi / 2
            hn.position = SCNVector3(0, 0.08, 0)
            hn.isHidden = true
            root.addChildNode(hn)
            glowNode = hn
            lampGlowNodes.append(hn)

        case .umbrella:
            let pole = SCNCylinder(radius: 0.22, height: 4.8)
            pole.firstMaterial?.diffuse.contents = NSColor.white
            let pn = SCNNode(geometry: pole); pn.position = SCNVector3(0, 2.4, 0)
            root.addChildNode(pn)

            let canopy = SCNCone(topRadius: 0.1, bottomRadius: 3.6, height: 1.6)
            canopy.radialSegmentCount = 8
            canopy.firstMaterial?.diffuse.contents = nsColor(prop.colorHex)
            canopy.firstMaterial?.isDoubleSided = true
            let cn = SCNNode(geometry: canopy); cn.position = SCNVector3(0, 4.9, 0)
            root.addChildNode(cn)

        case .neonCrate:
            let box = SCNBox(width: 3.2, height: 3.2, length: 3.2, chamferRadius: 0.15)
            box.firstMaterial?.diffuse.contents = nsColor("#243049")
            box.firstMaterial?.emission.contents = nsColor(prop.colorHex, alpha: 0.45)
            let bn = SCNNode(geometry: box); bn.position = SCNVector3(0, 1.6, 0)
            root.addChildNode(bn)
        }

        scene.rootNode.addChildNode(root)
        return (root, glowNode)
    }

    // MARK: - Sunny / Sunset / Neon Night Atmosphere

    func applyTimeOfDay(_ tod: TimeOfDay, force: Bool = false) {
        guard force || currentTimeOfDay != tod else { return }
        currentTimeOfDay = tod

        let isNight = tod == .neonNight
        let isSunset = tod == .sunset
        let lightsOn = isNight || isSunset

        switch tod {
        case .sunny:
            scene.background.contents = Self.makeSkyGradientTexture(top: nsColor("#1A9CE0"), mid: nsColor("#6AD9F5"), bottom: nsColor("#C8F4FF"))
            scene.fogColor = nsColor("#8BE2F5")
            scene.fogStartDistance = 230
            scene.fogEndDistance = 640
            sunLightNode.light?.color = nsColor("#FFF8E6")
            sunLightNode.light?.intensity = 1320
            sunLightNode.eulerAngles = SCNVector3(-0.78, 0.52, 0)
            ambientLightNode.light?.color = nsColor("#D8F0FF")
            ambientLightNode.light?.intensity = 560
            outrunSunNode.opacity = 0.72
            outrunSunNode.position = SCNVector3(820, 165, 220)

        case .sunset:
            scene.background.contents = Self.makeSkyGradientTexture(top: nsColor("#27164D"), mid: nsColor("#D94E88"), bottom: nsColor("#FFB45E"))
            scene.fogColor = nsColor("#D46B82")
            scene.fogStartDistance = 190
            scene.fogEndDistance = 560
            sunLightNode.light?.color = nsColor("#FFB070")
            sunLightNode.light?.intensity = 1050
            sunLightNode.eulerAngles = SCNVector3(-0.36, 1.35, 0)
            ambientLightNode.light?.color = nsColor("#995880")
            ambientLightNode.light?.intensity = 420
            outrunSunNode.opacity = 1.0
            outrunSunNode.position = SCNVector3(800, 92, 220)

        case .neonNight:
            scene.background.contents = Self.makeSkyGradientTexture(top: nsColor("#040814"), mid: nsColor("#0E1230"), bottom: nsColor("#26133D"))
            scene.fogColor = nsColor("#0B0F26")
            scene.fogStartDistance = 165
            scene.fogEndDistance = 520
            sunLightNode.light?.color = nsColor("#5C78C4")
            sunLightNode.light?.intensity = 340
            sunLightNode.eulerAngles = SCNVector3(-0.62, 0.8, 0)
            ambientLightNode.light?.color = nsColor("#2B3560")
            ambientLightNode.light?.intensity = 280
            outrunSunNode.opacity = 0.85
            outrunSunNode.position = SCNVector3(800, 74, 220)
        }

        // Update emissive neon building windows & trims!
        for (mat, _, nightEmissive) in buildingWallMaterials {
            mat.emission.contents = isNight ? nightEmissive : (isSunset ? nightEmissive : NSColor.black)
            mat.emission.intensity = isNight ? 1.15 : (isSunset ? 0.42 : 0.0)
        }
        for (trimMat, col) in buildingTrimMaterials {
            trimMat.emission.contents = col
            trimMat.emission.intensity = isNight ? 1.6 : (isSunset ? 0.85 : 0.30)
        }
        for glow in lampGlowNodes {
            glow.isHidden = !lightsOn
            glow.opacity = isNight ? 0.72 : 0.35
        }
    }

    // MARK: - 60fps Sync with ViceGameEngine

    func sync(engine: ViceGameEngine) {
        applyTimeOfDay(engine.timeOfDay)
        let lightsOn = engine.timeOfDay != .sunny

        // 1. Animate shimmering ocean UV drift & gentle palm breeze
        oceanNode.geometry?.firstMaterial?.diffuse.contentsTransform = SCNMatrix4Mult(
            SCNMatrix4MakeScale(24, 34, 1),
            SCNMatrix4MakeTranslation(CGFloat(sin(engine.worldTime * 0.9) * 0.35), CGFloat(engine.worldTime * 0.14), 0)
        )
        for (crown, phase) in palmCrownNodes {
            crown.eulerAngles.z = CGFloat(sin(engine.worldTime * 1.4 + phase) * 0.09)
            crown.eulerAngles.x = CGFloat(cos(engine.worldTime * 1.1 + phase) * 0.06)
        }

        // 2. Sync Vehicles
        var activeVehicleIDs = Set<UUID>()
        for v in engine.vehicles {
            activeVehicleIDs.insert(v.id)
            var rig: VehicleRig
            if let existing = vehicleRigs[v.id] {
                rig = existing
            } else {
                rig = makeVehicleRig(v)
            }

            if rig.lastColorHex != v.colorHex {
                let col = nsColor(v.colorHex)
                for bn in rig.bodyNodes {
                    bn.geometry?.firstMaterial?.diffuse.contents = col
                }
                rig.lastColorHex = v.colorHex
            }

            rig.root.position = pos3D(v.pos, y: v.heightZ)
            rig.root.eulerAngles.y = CGFloat(-v.angle)
            // Nose pitch up while airborne off a Stunt Ramp!
            rig.root.eulerAngles.z = v.heightZ > 1.0 ? CGFloat(max(-0.35, min(0.42, v.velZ * 0.0022))) : 0

            rig.headlightNode.isHidden = !lightsOn || v.isWrecked
            rig.nitroNode.isHidden = !v.nitroActive || v.isWrecked
            if v.nitroActive {
                let pulse = CGFloat(0.85 + 0.35 * sin(engine.worldTime * 55.0))
                rig.nitroNode.scale = SCNVector3(pulse, 1, 1)
            }
            rig.fireNode.isHidden = !v.isBurning || v.isWrecked
            if v.isBurning {
                let fScale = CGFloat(0.85 + 0.35 * sin(engine.worldTime * 30.0))
                rig.fireNode.scale = SCNVector3(fScale, fScale * 1.2, fScale)
            }

            if let sl = rig.sirenLeft, let sr = rig.sirenRight {
                let flashRed = sin(engine.worldTime * 16.0 + v.sirenPhase) >= 0
                let redCol = nsColor("#FF3B5C")
                let blueCol = nsColor("#2B9BFF")
                sl.geometry?.firstMaterial?.diffuse.contents = flashRed ? redCol : blueCol
                sl.geometry?.firstMaterial?.emission.contents = v.isWrecked ? NSColor.black : (flashRed ? redCol : blueCol)
                sr.geometry?.firstMaterial?.diffuse.contents = flashRed ? blueCol : redCol
                sr.geometry?.firstMaterial?.emission.contents = v.isWrecked ? NSColor.black : (flashRed ? blueCol : redCol)
            }

            vehicleRigs[v.id] = rig
        }
        for (id, rig) in vehicleRigs where !activeVehicleIDs.contains(id) {
            rig.root.removeFromParentNode()
            vehicleRigs.removeValue(forKey: id)
        }

        // 3. Sync Pedestrians
        var activePeds = Set<UUID>()
        for p in engine.pedestrians {
            activePeds.insert(p.id)
            let rig: (root: SCNNode, leftLeg: SCNNode, rightLeg: SCNNode)
            if let existing = pedNodes[p.id] {
                rig = existing
            } else {
                let created = makePedRig(shirtHex: p.shirtHex, hairHex: p.hairHex, isPlayer: false)
                rig = (created.root, created.leftLeg, created.rightLeg)
                pedNodes[p.id] = rig
            }
            rig.root.position = pos3D(p.pos)
            rig.root.eulerAngles.y = CGFloat(-p.angle)
            let swing = CGFloat(sin(p.stridePhase) * 0.45)
            rig.leftLeg.eulerAngles.z = swing
            rig.rightLeg.eulerAngles.z = -swing
        }
        for (id, rig) in pedNodes where !activePeds.contains(id) {
            rig.root.removeFromParentNode()
            pedNodes.removeValue(forKey: id)
        }

        // 4. Sync On-Foot Player
        if engine.player.vehicleID == nil && engine.screenState == .playing {
            if playerFootRig == nil {
                playerFootRig = makePedRig(shirtHex: "#3FF2FF", hairHex: "#FFB45E", isPlayer: true)
            }
            if let pr = playerFootRig {
                pr.root.isHidden = false
                pr.root.position = pos3D(engine.player.pos)
                pr.root.eulerAngles.y = CGFloat(-engine.player.angle)
                let swing = CGFloat(sin(engine.player.stridePhase) * 0.5)
                pr.leftLeg.eulerAngles.z = swing
                pr.rightLeg.eulerAngles.z = -swing
                pr.weaponBar.geometry?.firstMaterial?.diffuse.contents = nsColor(engine.player.weapon.accentHex)
                pr.weaponBar.geometry?.firstMaterial?.emission.contents = nsColor(engine.player.weapon.accentHex)
            }
        } else {
            playerFootRig?.root.isHidden = true
        }

        // 5. Sync Destructible Street Props
        for prop in engine.streetProps {
            let entry: (root: SCNNode, glow: SCNNode?)
            if let existing = propNodes[prop.id] {
                entry = existing
            } else {
                entry = makePropNode(prop)
                propNodes[prop.id] = entry
            }
            entry.root.position = pos3D(prop.pos)
            if !prop.intact {
                if prop.kind == .neonCrate {
                    entry.root.isHidden = true
                } else {
                    entry.root.isHidden = false
                    entry.root.eulerAngles = SCNVector3(CGFloat.pi * 0.45, CGFloat(prop.angle), 0.35)
                    entry.glow?.isHidden = true
                }
            } else {
                entry.root.isHidden = false
                entry.root.eulerAngles = SCNVector3(0, 0, 0)
            }
        }

        // 6. Sync Mission Light Pillar Beacon
        if let m = engine.activeMission, engine.screenState == .playing {
            missionBeaconNode.isHidden = false
            missionBeaconNode.position = pos3D(m.targetPos, y: 162)
            let col = nsColor(m.stage == 1 ? "#FFB45E" : "#3FF2FF")
            missionBeaconMat.diffuse.contents = col.withAlphaComponent(0.22)
            missionBeaconMat.emission.contents = col.withAlphaComponent(0.55)
            let pulse = CGFloat(0.88 + 0.16 * sin(engine.worldTime * 5.0))
            missionBeaconNode.scale = SCNVector3(pulse, 1, pulse)
        } else {
            missionBeaconNode.isHidden = true
        }

        // 7. Sync Overhead VCPD Chopper
        chopperRoot.isHidden = !engine.chopper.active
        if engine.chopper.active {
            chopperRoot.position = pos3D(engine.chopper.pos, y: 210)
            chopperRoot.eulerAngles.y = CGFloat(-engine.chopper.angle)
            chopperRotor.eulerAngles.y = CGFloat(engine.chopper.rotorAngle)
            chopperBeam.opacity = lightsOn ? 0.95 : 0.45
        }

        // 8. Sync Projectiles Pool
        for (i, node) in projectilePool.enumerated() {
            if i < engine.projectiles.count {
                let pr = engine.projectiles[i]
                node.isHidden = false
                node.position = pos3D(pr.pos, y: max(6, pr.heightZ))
                let col = nsColor(pr.colorHex)
                node.geometry?.firstMaterial?.diffuse.contents = col
                node.geometry?.firstMaterial?.emission.contents = col
                let sz: CGFloat = pr.kind == .rocket ? 1.5 : (pr.kind == .grenade ? 1.2 : 0.85)
                node.scale = SCNVector3(sz, sz, sz)
            } else {
                node.isHidden = true
            }
        }

        // 9. Sync 3D Explosion Fireballs & Shockwave Rings
        for (i, pair) in explosionPool.enumerated() {
            if i < engine.explosions.count {
                let ex = engine.explosions[i]
                let alpha = CGFloat(max(0, ex.life / max(0.01, ex.maxLife)))
                let r = CGFloat(ex.radius) * Self.worldScale
                let col = nsColor(ex.colorHex)

                pair.sphere.isHidden = false
                pair.sphere.position = pos3D(ex.pos, y: 12)
                pair.sphere.scale = SCNVector3(r * 0.65, r * 0.55, r * 0.65)
                pair.sphere.opacity = alpha * 0.72
                pair.sphere.geometry?.firstMaterial?.diffuse.contents = col
                pair.sphere.geometry?.firstMaterial?.emission.contents = col

                pair.ring.isHidden = false
                pair.ring.position = pos3D(ex.pos, y: 3)
                pair.ring.scale = SCNVector3(r, 1.0, r)
                pair.ring.opacity = alpha * 0.90
                pair.ring.geometry?.firstMaterial?.diffuse.contents = col
                pair.ring.geometry?.firstMaterial?.emission.contents = col
            } else {
                pair.sphere.isHidden = true
                pair.ring.isHidden = true
            }
        }

        // 10. Sync 3D Particles Pool (Nitro flames, hydrant water geyser, drift smoke, sparks!)
        let count = min(particlePool.count, engine.particles.count)
        for i in 0..<particlePool.count {
            let node = particlePool[i]
            if i < count {
                let pt = engine.particles[i]
                let alpha = CGFloat(max(0, pt.life / max(0.01, pt.maxLife)))
                let sz = CGFloat(pt.size) * 0.16
                node.isHidden = false
                // Lift smoke/fire/water particles nicely in 3D Y!
                let liftY = (1.0 - Double(alpha)) * 22.0 + 4.0
                node.position = pos3D(pt.pos, y: liftY)
                node.scale = SCNVector3(sz, sz, sz)
                node.opacity = alpha * 0.85
                let col = nsColor(pt.colorHex)
                node.geometry?.firstMaterial?.diffuse.contents = col
                node.geometry?.firstMaterial?.emission.contents = col
            } else {
                node.isHidden = true
            }
        }

        // 11. Update 3D Camera Position & Orientation
        update3DCamera(engine: engine)

        // Keep celestial Outrun Sun anchored on the coastal sky horizon!
        let sunY: CGFloat = switch engine.timeOfDay {
        case .sunny: 135
        case .sunset: 68
        case .neonNight: 56
        }
        outrunSunNode.position = SCNVector3(cameraNode.position.x + 115, sunY, cameraNode.position.z - 390)
        outrunSunNode.look(at: cameraNode.position)
    }

    private func update3DCamera(engine: ViceGameEngine) {
        let s = Self.worldScale
        let shakeX = engine.screenShake > 0.1 ? CGFloat(Double.random(in: -engine.screenShake...engine.screenShake)) * 0.08 : 0
        let shakeY = engine.screenShake > 0.1 ? CGFloat(Double.random(in: -engine.screenShake...engine.screenShake)) * 0.08 : 0

        if engine.screenState == .title {
            // Sweeping street-level coastal cruise down Ocean Drive between skyscrapers, palms & Outrun sun!
            let zPos = CGFloat(1320.0 + sin(engine.worldTime * 0.18) * 320.0) * s
            cameraNode.position = SCNVector3(CGFloat(2015.0) * s, 9.5, zPos)
            cameraNode.look(at: SCNVector3(CGFloat(1970.0) * s, 6.0, zPos - 75.0))
            cameraNode.camera?.fieldOfView = 62
            return
        }

        let targetHeight = CGFloat(engine.currentVehicle?.heightZ ?? 0) * s
        let px = CGFloat(engine.player.pos.x) * s
        let pz = CGFloat(engine.player.pos.y) * s
        let yaw = engine.cameraYaw
        let fwdX = CGFloat(cos(yaw))
        let fwdZ = CGFloat(sin(yaw))
        let nitroBoost: CGFloat = (engine.currentVehicle?.nitroActive == true) ? 1.0 : 0.0

        switch engine.cameraMode {
        case .chase3D:
            // True GTA Vice City Street-Level Behind-the-Car 3D Chase Camera!
            let dist: CGFloat = (engine.player.vehicleID != nil ? 17.5 : 12.5) + nitroBoost * 3.2
            let height: CGFloat = (engine.player.vehicleID != nil ? 5.8 : 4.6) + targetHeight * 0.55
            cameraNode.position = SCNVector3(px - fwdX * dist + shakeX, height + shakeY, pz - fwdZ * dist)
            cameraNode.look(at: SCNVector3(px + fwdX * 32.0, 3.6 + targetHeight * 0.65, pz + fwdZ * 32.0))
            cameraNode.camera?.fieldOfView = 64 + nitroBoost * 8.0

        case .hood3D:
            // First-Person Windshield / Hood Street-Level 3D Camera!
            let fwdOff: CGFloat = engine.player.vehicleID != nil ? 1.8 : 0.8
            let eyeY: CGFloat = (engine.player.vehicleID != nil ? 3.5 : 3.9) + targetHeight
            let carFwdX = CGFloat(cos(engine.player.angle))
            let carFwdZ = CGFloat(sin(engine.player.angle))
            cameraNode.position = SCNVector3(px + carFwdX * fwdOff + shakeX * 0.4, eyeY + shakeY * 0.4, pz + carFwdZ * fwdOff)
            cameraNode.look(at: SCNVector3(px + carFwdX * 55.0, eyeY - 0.5, pz + carFwdZ * 55.0))
            cameraNode.camera?.fieldOfView = 72 + nitroBoost * 9.0

        case .wideChase3D:
            // Cinematic Wide Third-Person 3D Chase Camera!
            let dist: CGFloat = 24.5 + nitroBoost * 4.0
            let height: CGFloat = 8.4 + targetHeight * 0.55
            cameraNode.position = SCNVector3(px - fwdX * dist + shakeX, height + shakeY, pz - fwdZ * dist)
            cameraNode.look(at: SCNVector3(px + fwdX * 28.0, 3.4 + targetHeight * 0.65, pz + fwdZ * 28.0))
            cameraNode.camera?.fieldOfView = 62 + nitroBoost * 7.0
        }
    }

    // MARK: - Procedural Retro Pixel-Art Texture Generators

    private static func makeRoadTexture(vertical: Bool) -> NSImage {
        let sz = NSSize(width: 64, height: 64)
        let img = NSImage(size: sz)
        img.lockFocus()
        NSColor(srgbRed: 0.16, green: 0.18, blue: 0.24, alpha: 1).setFill()
        NSRect(origin: .zero, size: sz).fill()
        // Curb edge lines
        NSColor(srgbRed: 0.78, green: 0.78, blue: 0.82, alpha: 0.35).setFill()
        if vertical {
            NSRect(x: 2, y: 0, width: 2, height: 64).fill()
            NSRect(x: 60, y: 0, width: 2, height: 64).fill()
            NSColor(srgbRed: 1.0, green: 0.82, blue: 0.36, alpha: 0.92).setFill()
            NSRect(x: 30, y: 12, width: 4, height: 34).fill()
        } else {
            NSRect(x: 0, y: 2, width: 64, height: 2).fill()
            NSRect(x: 0, y: 60, width: 64, height: 2).fill()
            NSColor(srgbRed: 1.0, green: 0.82, blue: 0.36, alpha: 0.92).setFill()
            NSRect(x: 12, y: 30, width: 34, height: 4).fill()
        }
        img.unlockFocus()
        return img
    }

    private static func makeGridTileTexture(base: NSColor, line: NSColor) -> NSImage {
        let sz = NSSize(width: 32, height: 32)
        let img = NSImage(size: sz)
        img.lockFocus()
        base.setFill()
        NSRect(origin: .zero, size: sz).fill()
        line.setFill()
        NSRect(x: 0, y: 0, width: 32, height: 1.5).fill()
        NSRect(x: 0, y: 0, width: 1.5, height: 32).fill()
        img.unlockFocus()
        return img
    }

    private static func makeOceanTexture() -> NSImage {
        let sz = NSSize(width: 64, height: 64)
        let img = NSImage(size: sz)
        img.lockFocus()
        NSColor(srgbRed: 0.08, green: 0.68, blue: 0.78, alpha: 1).setFill()
        NSRect(origin: .zero, size: sz).fill()
        NSColor(srgbRed: 0.25, green: 0.95, blue: 1.0, alpha: 0.38).setFill()
        NSRect(x: 6, y: 14, width: 26, height: 3).fill()
        NSRect(x: 34, y: 42, width: 24, height: 3).fill()
        NSColor(srgbRed: 0.04, green: 0.42, blue: 0.56, alpha: 0.42).setFill()
        NSRect(x: 18, y: 28, width: 30, height: 4).fill()
        img.unlockFocus()
        return img
    }

    private static func makeBuildingFacadeTexture(wallColor: NSColor, accentColor: NSColor, night: Bool) -> NSImage {
        let sz = NSSize(width: 64, height: 64)
        let img = NSImage(size: sz)
        img.lockFocus()
        wallColor.setFill()
        NSRect(origin: .zero, size: sz).fill()

        // Horizontal Art-Deco floor bands + retro pixel windows!
        for row in 0..<4 {
            let y = CGFloat(row) * 16 + 4
            for col in 0..<4 {
                let x = CGFloat(col) * 16 + 3
                let lit = ((row * 7 + col * 11) % 3) != 0
                if night {
                    if lit {
                        let winCol = ((row + col) % 3 == 0) ? accentColor : NSColor(srgbRed: 1.0, green: 0.82, blue: 0.48, alpha: 0.92)
                        winCol.setFill()
                        NSRect(x: x, y: y, width: 10, height: 8).fill()
                    }
                } else {
                    NSColor(srgbRed: 0.14, green: 0.24, blue: 0.36, alpha: 0.72).setFill()
                    NSRect(x: x, y: y, width: 10, height: 8).fill()
                    NSColor(srgbRed: 0.62, green: 0.94, blue: 1.0, alpha: 0.38).setFill()
                    NSRect(x: x + 1, y: y + 4, width: 8, height: 3).fill()
                }
            }
            if !night {
                NSColor.white.withAlphaComponent(0.18).setFill()
                NSRect(x: 0, y: CGFloat(row) * 16, width: 64, height: 2).fill()
            }
        }
        img.unlockFocus()
        return img
    }

    private static func makeSkyGradientTexture(top: NSColor, mid: NSColor, bottom: NSColor) -> NSImage {
        let sz = NSSize(width: 64, height: 256)
        let img = NSImage(size: sz)
        img.lockFocus()
        if let grad = NSGradient(colors: [bottom, mid, top]) {
            grad.draw(in: NSRect(origin: .zero, size: sz), angle: 90)
        }
        img.unlockFocus()
        return img
    }

    private static func makeOutrunSunTexture() -> NSImage {
        let sz = NSSize(width: 256, height: 256)
        let img = NSImage(size: sz)
        img.lockFocus()
        NSColor.clear.setFill()
        NSRect(origin: .zero, size: sz).fill()

        let circle = NSBezierPath(ovalIn: NSRect(x: 16, y: 16, width: 224, height: 224))
        NSGraphicsContext.saveGraphicsState()
        circle.addClip()
        if let grad = NSGradient(colors: [
            NSColor(srgbRed: 1.0, green: 0.25, blue: 0.56, alpha: 1),
            NSColor(srgbRed: 1.0, green: 0.65, blue: 0.30, alpha: 1),
            NSColor(srgbRed: 1.0, green: 0.95, blue: 0.52, alpha: 1)
        ]) {
            grad.draw(in: NSRect(x: 16, y: 16, width: 224, height: 224), angle: 90)
        }
        // Classic 80s Outrun horizontal slice cutouts!
        NSGraphicsContext.current?.compositingOperation = .clear
        for i in 0..<5 {
            let y = CGFloat(28 + i * 20)
            let h = CGFloat(10 - i)
            NSRect(x: 0, y: y, width: 256, height: h).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        img.unlockFocus()
        return img
    }

    private static func makeNeonSignTexture(text: String, color: NSColor) -> NSImage {
        let sz = NSSize(width: 320, height: 64)
        let img = NSImage(size: sz)
        img.lockFocus()
        NSColor(srgbRed: 0.04, green: 0.06, blue: 0.11, alpha: 0.88).setFill()
        let bg = NSBezierPath(roundedRect: NSRect(x: 4, y: 4, width: 312, height: 56), xRadius: 10, yRadius: 10)
        bg.fill()
        color.setStroke()
        bg.lineWidth = 4
        bg.stroke()

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 28, weight: .black),
            .foregroundColor: color,
            .paragraphStyle: style
        ]
        (text as NSString).draw(in: NSRect(x: 8, y: 14, width: 304, height: 38), withAttributes: attrs)
        img.unlockFocus()
        return img
    }

    private static func makeRadialGlowTexture(color: NSColor) -> NSImage {
        let sz = NSSize(width: 64, height: 64)
        let img = NSImage(size: sz)
        img.lockFocus()
        NSColor.clear.setFill()
        NSRect(origin: .zero, size: sz).fill()
        if let grad = NSGradient(starting: color.withAlphaComponent(0.75), ending: color.withAlphaComponent(0.0)) {
            grad.draw(fromCenter: NSPoint(x: 32, y: 32), radius: 2, toCenter: NSPoint(x: 32, y: 32), radius: 30, options: [])
        }
        img.unlockFocus()
        return img
    }
}
