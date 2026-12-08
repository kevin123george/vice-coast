import AppKit
import CoreGraphics
import SceneKit
import SwiftUI

/// Metal-backed Procedural PS2 / Dreamcast Low-Poly 3D Retro Vice Coast World & 60fps Entity Controller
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
    private let guidanceArrowNode = SCNNode()
    private let guidanceArrowMat = SCNMaterial()
    private let starfieldNode = SCNNode()

    // Cached materials / textures
    private var buildingTrimMaterials: [(SCNMaterial, NSColor)] = []
    private var buildingWallMaterials: [(SCNMaterial, NSImage, NSImage)] = []
    private var cloudMaterials: [SCNMaterial] = []
    private var cloudNodes: [(SCNNode, CGFloat)] = []
    private var yachtNodes: [(SCNNode, CGFloat, Double)] = []
    private var lampGlowNodes: [SCNNode] = []
    private var palmCrownNodes: [(SCNNode, Double)] = []

    // Dynamic entities
    private struct VehicleRig {
        let root: SCNNode
        let chassisPivot: SCNNode
        let shadowNode: SCNNode
        let underglowNode: SCNNode
        let bodyNodes: [SCNNode]
        let frontWheelL: SCNNode
        let frontWheelR: SCNNode
        let tailLightMat: SCNMaterial
        let headlightNode: SCNNode
        let nitroNode: SCNNode
        let sirenLeft: SCNNode?
        let sirenRight: SCNNode?
        let fireNode: SCNNode
        var lastColorHex: String
    }

    private var vehicleRigs: [UUID: VehicleRig] = [:]
    private var pedNodes: [UUID: (root: SCNNode, leftLeg: SCNNode, rightLeg: SCNNode)] = [:]
    private var propNodes: [Int: (root: SCNNode, glow: SCNNode?)] = [:]
    private var pickupNodes: [Int: SCNNode] = [:]
    private var playerFootRig: (root: SCNNode, leftLeg: SCNNode, rightLeg: SCNNode, weaponBar: SCNNode)?

    // Overhead VCPD Chopper
    private let chopperRoot = SCNNode()
    private let chopperRotor = SCNNode()
    private let chopperBeam = SCNNode()

    // Pooled nodes for zero-allocation 60fps projectiles, explosions, particles & 3D asphalt skid marks
    private var projectilePool: [SCNNode] = []
    private var explosionPool: [(sphere: SCNNode, ring: SCNNode)] = []
    private var particlePool: [SCNNode] = []
    private var skidPool: [SCNNode] = []

    private let contactShadowTex: NSImage
    private var currentTimeOfDay: TimeOfDay?

    init() {
        self.contactShadowTex = Self.makeContactShadowTexture()
        setupCameraAndLights()
        buildStaticCity()
        buildCoastalLandmarksAndSky()
        buildChopper()
        buildMissionBeaconAndArrow()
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
        cam.zNear = 0.6
        cam.zFar = 820
        cam.fieldOfView = 64
        cameraNode.camera = cam
        cameraNode.position = SCNVector3(393, 10, 265)
        scene.rootNode.addChildNode(cameraNode)

        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = 1280
        sun.castsShadow = false
        sunLightNode.light = sun
        sunLightNode.eulerAngles = SCNVector3(-0.72, 0.55, 0)
        scene.rootNode.addChildNode(sunLightNode)

        let amb = SCNLight()
        amb.type = .ambient
        amb.intensity = 540
        ambientLightNode.light = amb
        scene.rootNode.addChildNode(ambientLightNode)

        // Giant Retro Outrun Striped Sun on the Eastern Atlantic Horizon!
        let sunGeo = SCNPlane(width: 240, height: 240)
        let sunMat = SCNMaterial()
        let sunTex = Self.makeOutrunSunTexture()
        sunMat.diffuse.contents = sunTex
        sunMat.emission.contents = sunTex
        sunMat.lightingModel = .constant
        sunMat.isDoubleSided = true
        sunMat.writesToDepthBuffer = false
        sunGeo.materials = [sunMat]
        outrunSunNode.geometry = sunGeo
        outrunSunNode.position = SCNVector3(820, 115, 220)
        scene.rootNode.addChildNode(outrunSunNode)
    }

    // MARK: - Static 3D Vice Beach City

    private func buildStaticCity() {
        let s = Self.worldScale
        let world = CityWorld.shared

        // 1. Base tropical turf ground
        let turfGeo = SCNPlane(width: CGFloat(CityWorld.width) * s + 340, height: CGFloat(CityWorld.height) * s + 340)
        turfGeo.firstMaterial?.diffuse.contents = nsColor("#295A4F")
        turfGeo.firstMaterial?.roughness.contents = 1.0
        let turfNode = SCNNode(geometry: turfGeo)
        turfNode.eulerAngles.x = -.pi / 2
        turfNode.position = SCNVector3(CGFloat(CityWorld.width) * s * 0.5, -0.18, CGFloat(CityWorld.height) * s * 0.5)
        scene.rootNode.addChildNode(turfNode)

        // 2. City concrete sidewalk deck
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

        // 4. Shimmering Turquoise Atlantic Ocean Plane
        let oceanGeo = SCNPlane(width: 520, height: CGFloat(CityWorld.height + 640) * s)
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
        oceanNode.position = SCNVector3(CGFloat(CityWorld.oceanWaterX) * s + 260, -0.14, CGFloat(CityWorld.height * 0.5) * s)
        scene.rootNode.addChildNode(oceanNode)

        let foamGeo = SCNPlane(width: 2.2, height: CGFloat(CityWorld.height) * s)
        foamGeo.firstMaterial?.diffuse.contents = NSColor.white.withAlphaComponent(0.85)
        foamGeo.firstMaterial?.emission.contents = nsColor("#3FF2FF", alpha: 0.35)
        let foamNode = SCNNode(geometry: foamGeo)
        foamNode.eulerAngles.x = -.pi / 2
        foamNode.position = SCNVector3(CGFloat(CityWorld.oceanWaterX) * s + 1.2, -0.07, CGFloat(CityWorld.height * 0.5) * s)
        scene.rootNode.addChildNode(foamNode)

        // 5. Asphalt Avenues, Intersections & Crisp White 3D Crosswalk Stripes!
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

        let cwMat = SCNMaterial(); cwMat.diffuse.contents = NSColor.white.withAlphaComponent(0.75)
        for rx in CityWorld.verticalRoadXs {
            for ry in CityWorld.horizontalRoadYs {
                let sq = SCNPlane(width: CGFloat(CityWorld.roadWidth) * s, height: CGFloat(CityWorld.roadWidth) * s)
                sq.firstMaterial?.diffuse.contents = nsColor("#292E3C")
                let sqNode = SCNNode(geometry: sq)
                sqNode.eulerAngles.x = -.pi / 2
                sqNode.position = SCNVector3(CGFloat(rx) * s, 0.02, CGFloat(ry) * s)
                scene.rootNode.addChildNode(sqNode)

                // White zebra crosswalk bars on north & south side of intersections
                for zOff in [-13.4, 13.4] {
                    for sIdx in -2...2 {
                        let bar = SCNPlane(width: 1.5, height: 3.0)
                        bar.materials = [cwMat]
                        let bn = SCNNode(geometry: bar)
                        bn.eulerAngles.x = -.pi / 2
                        bn.position = SCNVector3(CGFloat(rx) * s + CGFloat(sIdx) * 3.8, 0.03, CGFloat(ry) * s + CGFloat(zOff))
                        scene.rootNode.addChildNode(bn)
                    }
                }
            }
        }

        // 6. 3D Art-Deco Skyscrapers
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

    // MARK: - Coastal Landmarks, Ocean Pier, Lifeguard Towers, Yachts, Billboards & Sky

    private func buildCoastalLandmarksAndSky() {
        let s = Self.worldScale

        // 1. Iconic 3D Ocean Pier stretching out into the Atlantic surf!
        let pierRoot = SCNNode()
        pierRoot.position = SCNVector3(CGFloat(CityWorld.oceanWaterX + 180) * s, 0, CGFloat(1860) * s)
        let deck = SCNBox(width: 78, height: 0.9, length: 16, chamferRadius: 0.1)
        deck.firstMaterial?.diffuse.contents = nsColor("#B8895C")
        let deckNode = SCNNode(geometry: deck); deckNode.position = SCNVector3(0, 3.6, 0)
        pierRoot.addChildNode(deckNode)
        // Neon cyan pier railings & wooden pilings
        let railMat = SCNMaterial(); railMat.diffuse.contents = nsColor("#3FF2FF"); railMat.emission.contents = nsColor("#3FF2FF", alpha: 0.75)
        for zSide in [-7.6, 7.6] {
            let rail = SCNBox(width: 78, height: 0.45, length: 0.45, chamferRadius: 0.05)
            rail.materials = [railMat]
            let rn = SCNNode(geometry: rail); rn.position = SCNVector3(0, 5.2, CGFloat(zSide))
            pierRoot.addChildNode(rn)
            for px in stride(from: -34.0, through: 34.0, by: 13.6) {
                let post = SCNCylinder(radius: 0.55, height: 5.8)
                post.firstMaterial?.diffuse.contents = nsColor("#634730")
                let pn = SCNNode(geometry: post); pn.position = SCNVector3(CGFloat(px), 2.5, CGFloat(zSide))
                pierRoot.addChildNode(pn)
            }
        }
        scene.rootNode.addChildNode(pierRoot)

        // 2. 3 Pastel Miami Beach Lifeguard Towers!
        let towerColors = ["#3FF2FF", "#FF5E9C", "#FFB45E"]
        for (idx, ty) in [540.0, 1080.0, 1580.0].enumerated() {
            let tRoot = SCNNode()
            tRoot.position = SCNVector3(CGFloat(2410) * s, 0, CGFloat(ty) * s)
            let legs = SCNBox(width: 4.5, height: 4.2, length: 4.5, chamferRadius: 0.1)
            legs.firstMaterial?.diffuse.contents = nsColor("#D8C6B0")
            let ln = SCNNode(geometry: legs); ln.position = SCNVector3(0, 2.1, 0)
            tRoot.addChildNode(ln)
            let hut = SCNBox(width: 5.4, height: 4.0, length: 5.4, chamferRadius: 0.15)
            hut.firstMaterial?.diffuse.contents = nsColor(towerColors[idx % towerColors.count])
            let hn = SCNNode(geometry: hut); hn.position = SCNVector3(0, 6.2, 0)
            tRoot.addChildNode(hn)
            let roof = SCNPyramid(width: 6.8, height: 2.2, length: 6.8)
            roof.firstMaterial?.diffuse.contents = NSColor.white
            let rn = SCNNode(geometry: roof); rn.position = SCNVector3(0, 8.2, 0)
            tRoot.addChildNode(rn)
            scene.rootNode.addChildNode(tRoot)
        }

        // 3. 5 Low-Poly Yachts & Sailboats bobbing on the Atlantic Ocean!
        for i in 0..<5 {
            let yRoot = SCNNode()
            let wx = CityWorld.oceanWaterX + 260.0 + Double(i % 3) * 140.0
            let yx = CGFloat(wx) * s
            let yz = CGFloat(360 + i * 380) * s
            yRoot.position = SCNVector3(yx, 0.6, yz)
            let hull = SCNBox(width: 6.0, height: 2.2, length: 14.5, chamferRadius: 0.6)
            hull.firstMaterial?.diffuse.contents = NSColor.white
            yRoot.addChildNode(SCNNode(geometry: hull))
            let cabin = SCNBox(width: 4.2, height: 2.0, length: 6.5, chamferRadius: 0.3)
            cabin.firstMaterial?.diffuse.contents = nsColor(i % 2 == 0 ? "#3FF2FF" : "#FF5E9C")
            let cn = SCNNode(geometry: cabin); cn.position = SCNVector3(0, 2.0, 0.5)
            yRoot.addChildNode(cn)
            // Sail / Mast
            let mast = SCNCylinder(radius: 0.18, height: 11.0)
            mast.firstMaterial?.diffuse.contents = NSColor.white
            let mn = SCNNode(geometry: mast); mn.position = SCNVector3(0, 6.5, -1.0)
            yRoot.addChildNode(mn)
            let sail = SCNBox(width: 0.15, height: 8.5, length: 5.5, chamferRadius: 0.05)
            sail.firstMaterial?.diffuse.contents = NSColor.white.withAlphaComponent(0.92)
            let sn = SCNNode(geometry: sail); sn.position = SCNVector3(0, 7.2, 1.8)
            yRoot.addChildNode(sn)
            scene.rootNode.addChildNode(yRoot)
            yachtNodes.append((yRoot, yz, Double(i) * 1.3))
        }

        // 4. Overhead Neon Street Billboards ("ATELIER ASTRA" & "VICE FM 86.4")
        buildStreetBillboard(at: Vec2(x: 1980, y: 740), text: "ATELIER ASTRA · VICE COAST", accentHex: "#3FF2FF", verticalRoad: true)
        buildStreetBillboard(at: Vec2(x: 1980, y: 1500), text: "VICE FM 86.4 · SYNTHWAVE", accentHex: "#FF5E9C", verticalRoad: true)
        buildStreetBillboard(at: Vec2(x: 1400, y: 800), text: "PAY 'N' SPRAY · AUTO LAB", accentHex: "#FFB45E", verticalRoad: false)

        // 5. Drifting Low-Poly 3D Retro Clouds across the Coastal Sky!
        for i in 0..<14 {
            let cRoot = SCNNode()
            let cMat = SCNMaterial()
            cMat.diffuse.contents = NSColor.white.withAlphaComponent(0.88)
            cMat.lightingModel = .constant
            cloudMaterials.append(cMat)
            for puff in 0..<3 {
                let box = SCNBox(width: CGFloat(24 + puff * 8), height: CGFloat(6.5 - Double(puff) * 0.8), length: CGFloat(14 + (puff % 2) * 5), chamferRadius: 1.5)
                box.materials = [cMat]
                let pn = SCNNode(geometry: box)
                pn.position = SCNVector3(CGFloat(puff - 1) * 12, CGFloat(puff % 2) * 2.5, 0)
                cRoot.addChildNode(pn)
            }
            let cx = CGFloat(80 + (i * 47) % 520)
            let cy = CGFloat(92 + (i % 4) * 16)
            let cz = CGFloat(40 + (i * 83) % 420)
            cRoot.position = SCNVector3(cx, cy, cz)
            scene.rootNode.addChildNode(cRoot)
            cloudNodes.append((cRoot, CGFloat(1.8 + Double(i % 3) * 0.9)))
        }

        // 6. Neon Night Starfield Dome
        let starMat = SCNMaterial(); starMat.diffuse.contents = NSColor.white; starMat.emission.contents = nsColor("#C4F4FF"); starMat.lightingModel = .constant
        let starGeo = SCNBox(width: 1.1, height: 1.1, length: 1.1, chamferRadius: 0.2)
        starGeo.materials = [starMat]
        for i in 0..<75 {
            let sn = SCNNode(geometry: starGeo)
            let ang = Double(i) * 2.39996
            let rad = 260.0 + Double((i * 31) % 240)
            sn.position = SCNVector3(CGFloat(280 + cos(ang) * rad), CGFloat(125 + (i % 7) * 18), CGFloat(220 + sin(ang) * rad))
            starfieldNode.addChildNode(sn)
        }
        starfieldNode.isHidden = true
        scene.rootNode.addChildNode(starfieldNode)
    }

    private func buildStreetBillboard(at pos: Vec2, text: String, accentHex: String, verticalRoad: Bool) {
        let s = Self.worldScale
        let root = SCNNode()
        root.position = SCNVector3(CGFloat(pos.x) * s, 0, CGFloat(pos.y) * s)
        if !verticalRoad { root.eulerAngles.y = .pi / 2 }

        let span = CGFloat(CityWorld.roadWidth) * s + 3.2
        let postMat = SCNMaterial(); postMat.diffuse.contents = nsColor("#1A2338")
        for side in [-1.0, 1.0] {
            let post = SCNBox(width: 1.1, height: 16.5, length: 1.1, chamferRadius: 0.1)
            post.materials = [postMat]
            let pn = SCNNode(geometry: post); pn.position = SCNVector3(CGFloat(side) * span * 0.5, 8.25, 0)
            root.addChildNode(pn)
        }

        let tex = Self.makeNeonSignTexture(text: text, color: nsColor(accentHex))
        let board = SCNPlane(width: span + 2.0, height: 4.8)
        let bm = SCNMaterial()
        bm.diffuse.contents = tex
        bm.emission.contents = tex
        bm.lightingModel = .constant
        bm.isDoubleSided = true
        board.materials = [bm]
        let bn = SCNNode(geometry: board)
        bn.position = SCNVector3(0, 15.8, 0)
        root.addChildNode(bn)

        scene.rootNode.addChildNode(root)
    }

    private func build3DBuilding(_ b: BuildingBlock) {
        let s = Self.worldScale
        let bw = CGFloat(b.rect.width) * s
        let bd = CGFloat(b.rect.height) * s
        let bh = CGFloat(b.height) * 0.88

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

        if b.height >= 44 {
            let midBand = SCNBox(width: bw + 0.5, height: 0.6, length: bd + 0.5, chamferRadius: 0.1)
            midBand.materials = [trimMat]
            node.addChildNode(SCNNode(geometry: midBand))
        }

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
            signNode.eulerAngles.y = .pi / 2
            node.addChildNode(signNode)
        }
    }

    private func build3DPalmTree(_ palm: PalmTree) {
        let s = Self.worldScale
        let root = SCNNode()
        root.position = SCNVector3(CGFloat(palm.pos.x) * s, 0, CGFloat(palm.pos.y) * s)

        // Contact shadow beneath palm
        let sh = SCNPlane(width: 7.5, height: 7.5)
        sh.firstMaterial?.diffuse.contents = contactShadowTex
        sh.firstMaterial?.writesToDepthBuffer = false
        let shN = SCNNode(geometry: sh)
        shN.eulerAngles.x = -.pi / 2
        shN.position = SCNVector3(1.2, 0.04, 1.2)
        shN.opacity = 0.52
        root.addChildNode(shN)

        let trunkH: CGFloat = 13.5 + CGFloat(palm.id % 4) * 1.4
        let trunk = SCNCylinder(radius: 0.55, height: trunkH)
        trunk.radialSegmentCount = 6
        trunk.firstMaterial?.diffuse.contents = nsColor("#7D5636")
        let trunkNode = SCNNode(geometry: trunk)
        trunkNode.position = SCNVector3(0, trunkH * 0.5, 0)
        trunkNode.eulerAngles.z = CGFloat(sin(palm.phase) * 0.08)
        root.addChildNode(trunkNode)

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

        let deck = SCNBox(width: rampLen, height: 0.6, length: rampWid, chamferRadius: 0.05)
        let mat = SCNMaterial()
        mat.diffuse.contents = nsColor("#FFB45E")
        mat.emission.contents = nsColor("#FFB45E", alpha: 0.28)
        deck.materials = [mat]
        let deckNode = SCNNode(geometry: deck)
        deckNode.position = SCNVector3(0, 1.9, 0)
        deckNode.eulerAngles.z = 0.26
        root.addChildNode(deckNode)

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

        let pillarMat = SCNMaterial(); pillarMat.diffuse.contents = nsColor("#1A2338")
        let neonMat = SCNMaterial(); neonMat.diffuse.contents = nsColor("#FF5E9C"); neonMat.emission.contents = nsColor("#FF5E9C")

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

        let pad = SCNPlane(width: w, height: d)
        pad.firstMaterial?.diffuse.contents = nsColor("#141E30")
        pad.firstMaterial?.emission.contents = nsColor("#FFB45E", alpha: 0.25)
        let padNode = SCNNode(geometry: pad)
        padNode.eulerAngles.x = -.pi / 2
        padNode.position = SCNVector3(0, 0.05, 0)
        root.addChildNode(padNode)

        let canopy = SCNBox(width: w, height: 1.4, length: d, chamferRadius: 0.2)
        canopy.firstMaterial?.diffuse.contents = nsColor("#1A2438")
        let canopyNode = SCNNode(geometry: canopy); canopyNode.position = SCNVector3(0, 9.5, 0)
        root.addChildNode(canopyNode)

        let signTex = Self.makeNeonSignTexture(text: "PAY 'N' SPRAY", color: nsColor("#FFB45E"))
        let sign = SCNPlane(width: w * 0.9, height: 3.4)
        let sm = SCNMaterial(); sm.diffuse.contents = signTex; sm.emission.contents = signTex; sm.isDoubleSided = true; sm.lightingModel = .constant
        sign.materials = [sm]
        let sn = SCNNode(geometry: sign); sn.position = SCNVector3(0, 12.2, 0)
        root.addChildNode(sn)

        scene.rootNode.addChildNode(root)
    }

    private func buildMissionBeaconAndArrow() {
        let cyl = SCNCylinder(radius: 4.5, height: 68)
        cyl.radialSegmentCount = 14
        missionBeaconMat.diffuse.contents = nsColor("#3FF2FF", alpha: 0.24)
        missionBeaconMat.emission.contents = nsColor("#3FF2FF", alpha: 0.58)
        missionBeaconMat.isDoubleSided = true
        missionBeaconMat.writesToDepthBuffer = false
        cyl.materials = [missionBeaconMat]
        missionBeaconNode.geometry = cyl
        missionBeaconNode.isHidden = true
        scene.rootNode.addChildNode(missionBeaconNode)

        // Crazy-Taxi-style Floating 3D Mission Guidance Arrow above your car!
        guidanceArrowMat.diffuse.contents = nsColor("#3FF2FF")
        guidanceArrowMat.emission.contents = nsColor("#3FF2FF")
        guidanceArrowMat.lightingModel = .constant
        let shaft = SCNBox(width: 2.2, height: 0.45, length: 0.95, chamferRadius: 0.1)
        shaft.materials = [guidanceArrowMat]
        let shaftN = SCNNode(geometry: shaft)
        shaftN.position = SCNVector3(-0.8, 0, 0)
        guidanceArrowNode.addChildNode(shaftN)

        let tip = SCNCone(topRadius: 0.05, bottomRadius: 1.25, height: 2.2)
        tip.radialSegmentCount = 6
        tip.materials = [guidanceArrowMat]
        let tipN = SCNNode(geometry: tip)
        tipN.eulerAngles.z = -.pi / 2
        tipN.position = SCNVector3(1.2, 0, 0)
        guidanceArrowNode.addChildNode(tipN)

        guidanceArrowNode.scale = SCNVector3(0.54, 0.54, 0.54)
        guidanceArrowNode.isHidden = true
        scene.rootNode.addChildNode(guidanceArrowNode)
    }

    private func buildChopper() {
        let body = SCNBox(width: 9.5, height: 3.2, length: 4.2, chamferRadius: 1.0)
        body.firstMaterial?.diffuse.contents = nsColor("#172236")
        chopperRoot.addChildNode(SCNNode(geometry: body))

        let glass = SCNBox(width: 3.8, height: 2.2, length: 3.6, chamferRadius: 0.8)
        glass.firstMaterial?.diffuse.contents = nsColor("#3FF2FF")
        glass.firstMaterial?.emission.contents = nsColor("#3FF2FF", alpha: 0.45)
        let glassNode = SCNNode(geometry: glass); glassNode.position = SCNVector3(3.2, 0.2, 0)
        chopperRoot.addChildNode(glassNode)

        let tail = SCNBox(width: 8.5, height: 1.0, length: 1.0, chamferRadius: 0.2)
        tail.firstMaterial?.diffuse.contents = nsColor("#1C2940")
        let tailNode = SCNNode(geometry: tail); tailNode.position = SCNVector3(-8.0, 0.5, 0)
        chopperRoot.addChildNode(tailNode)

        let bladeMat = SCNMaterial(); bladeMat.diffuse.contents = NSColor.white.withAlphaComponent(0.82); bladeMat.emission.contents = nsColor("#3FF2FF", alpha: 0.35)
        let b1 = SCNBox(width: 20, height: 0.16, length: 0.85, chamferRadius: 0.05); b1.materials = [bladeMat]
        let b2 = SCNBox(width: 0.85, height: 0.16, length: 20, chamferRadius: 0.05); b2.materials = [bladeMat]
        chopperRotor.addChildNode(SCNNode(geometry: b1))
        chopperRotor.addChildNode(SCNNode(geometry: b2))
        chopperRotor.position = SCNVector3(0, 2.3, 0)
        chopperRoot.addChildNode(chopperRotor)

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
            let sm = SCNMaterial(); sm.lightingModel = .constant; sm.writesToDepthBuffer = false
            sph.geometry?.materials = [sm]
            sph.isHidden = true
            scene.rootNode.addChildNode(sph)

            let ring = SCNNode(geometry: SCNTorus(ringRadius: 1.0, pipeRadius: 0.16))
            let rm = SCNMaterial(); rm.lightingModel = .constant; rm.writesToDepthBuffer = false
            ring.geometry?.materials = [rm]
            ring.isHidden = true
            scene.rootNode.addChildNode(ring)
            explosionPool.append((sph, ring))
        }
        for _ in 0..<140 {
            let n = SCNNode(geometry: SCNBox(width: 0.9, height: 0.9, length: 0.9, chamferRadius: 0.15))
            let pm = SCNMaterial(); pm.lightingModel = .constant
            n.geometry?.materials = [pm]
            n.isHidden = true
            scene.rootNode.addChildNode(n)
            particlePool.append(n)
        }
        // 3D Asphalt Tire Skid Marks Pool!
        let skidMat = SCNMaterial()
        skidMat.diffuse.contents = NSColor(srgbRed: 0.03, green: 0.04, blue: 0.06, alpha: 0.72)
        skidMat.lightingModel = .constant
        skidMat.writesToDepthBuffer = false
        for _ in 0..<120 {
            let plane = SCNPlane(width: 1.0, height: 0.55)
            plane.materials = [skidMat]
            let n = SCNNode(geometry: plane)
            n.eulerAngles.x = -.pi / 2
            n.isHidden = true
            scene.rootNode.addChildNode(n)
            skidPool.append(n)
        }
    }

    // MARK: - Low-Poly 3D Entity Builders (with Contact Shadows, Body Roll, Turning Wheels & Underglow!)

    private func makeVehicleRig(_ v: Vehicle) -> VehicleRig {
        let s = Self.worldScale
        let len = CGFloat(v.kind.length) * s
        let wid = CGFloat(v.kind.width) * s
        let root = SCNNode()
        let chassisPivot = SCNNode()
        root.addChildNode(chassisPivot)

        // 1. Grounded Dark Contact Shadow right on the asphalt!
        let shadowPlane = SCNPlane(width: len * 1.24, height: wid * 1.32)
        let shMat = SCNMaterial()
        shMat.diffuse.contents = contactShadowTex
        shMat.writesToDepthBuffer = false
        shadowPlane.materials = [shMat]
        let shadowNode = SCNNode(geometry: shadowPlane)
        shadowNode.eulerAngles.x = -.pi / 2
        shadowNode.position = SCNVector3(0, 0.06, 0)
        shadowNode.opacity = 0.72
        root.addChildNode(shadowNode)

        // 2. Player Neon Underglow (lit in Sunset & Neon Night!)
        let glowPlane = SCNPlane(width: len * 1.45, height: wid * 1.65)
        let ugMat = SCNMaterial()
        let ugTex = Self.makeRadialGlowTexture(color: nsColor("#3FF2FF"))
        ugMat.diffuse.contents = ugTex
        ugMat.emission.contents = ugTex
        ugMat.lightingModel = .constant
        ugMat.writesToDepthBuffer = false
        glowPlane.materials = [ugMat]
        let underglowNode = SCNNode(geometry: glowPlane)
        underglowNode.eulerAngles.x = -.pi / 2
        underglowNode.position = SCNVector3(0, 0.08, 0)
        underglowNode.isHidden = true
        root.addChildNode(underglowNode)

        let paintMat = SCNMaterial()
        paintMat.diffuse.contents = nsColor(v.colorHex)
        paintMat.specular.contents = NSColor.white.withAlphaComponent(0.62)
        paintMat.shininess = 0.75

        // Lower body chassis
        let chassisH: CGFloat = v.kind == .swat ? 2.4 : 1.55
        let chassisGeo = SCNBox(width: len, height: chassisH, length: wid, chamferRadius: 0.35)
        chassisGeo.materials = [paintMat]
        let chassisNode = SCNNode(geometry: chassisGeo)
        chassisNode.position = SCNVector3(0, chassisH * 0.5 + 0.65, 0)
        chassisPivot.addChildNode(chassisNode)

        var paintableNodes: [SCNNode] = [chassisNode]

        // Chrome Front & Rear Bumpers + Dual Exhaust Pipes!
        let chromeMat = SCNMaterial(); chromeMat.diffuse.contents = nsColor("#C8D4E3"); chromeMat.specular.contents = NSColor.white
        for xSide in [-1.0, 1.0] {
            let bumper = SCNBox(width: 0.42, height: 0.42, length: wid * 0.96, chamferRadius: 0.1)
            bumper.materials = [chromeMat]
            let bn = SCNNode(geometry: bumper)
            bn.position = SCNVector3(CGFloat(xSide) * (len * 0.5 + 0.08), 0.78, 0)
            chassisPivot.addChildNode(bn)
        }
        for zEx in [-wid * 0.24, wid * 0.24] {
            let pipe = SCNCylinder(radius: 0.18, height: 0.7)
            pipe.materials = [chromeMat]
            let pn = SCNNode(geometry: pipe)
            pn.eulerAngles.z = .pi / 2
            pn.position = SCNVector3(-len * 0.5 - 0.18, 0.62, zEx)
            chassisPivot.addChildNode(pn)
        }

        // Racing Center Hood Stripe on Cheetah / Starlight GT / Sunset GT!
        if v.kind == .cheetah || v.kind == .starlightGT || v.kind == .muscle {
            let stripe = SCNBox(width: len * 0.92, height: 0.08, length: wid * 0.18, chamferRadius: 0.02)
            stripe.firstMaterial?.diffuse.contents = NSColor.white.withAlphaComponent(0.82)
            let sn = SCNNode(geometry: stripe)
            sn.position = SCNVector3(0, chassisH + 0.68, 0)
            chassisPivot.addChildNode(sn)
        }

        let glassMat = SCNMaterial()
        glassMat.diffuse.contents = nsColor("#162438")
        glassMat.specular.contents = nsColor("#9BF6FF", alpha: 0.85)
        glassMat.shininess = 0.9

        if v.kind.isConvertible {
            let tub = SCNBox(width: len * 0.44, height: 0.45, length: wid * 0.78, chamferRadius: 0.1)
            tub.firstMaterial?.diffuse.contents = nsColor("#1A2233")
            let tubN = SCNNode(geometry: tub); tubN.position = SCNVector3(-len * 0.04, chassisH + 0.68, 0)
            chassisPivot.addChildNode(tubN)

            let seatMat = SCNMaterial(); seatMat.diffuse.contents = nsColor("#F7E6D4")
            for sz in [-wid * 0.22, wid * 0.22] {
                let seat = SCNBox(width: len * 0.14, height: 0.95, length: wid * 0.28, chamferRadius: 0.12)
                seat.materials = [seatMat]
                let sn = SCNNode(geometry: seat); sn.position = SCNVector3(-len * 0.14, chassisH + 1.0, sz)
                chassisPivot.addChildNode(sn)
            }
            let wind = SCNBox(width: 0.35, height: 1.25, length: wid * 0.82, chamferRadius: 0.08)
            wind.materials = [glassMat]
            let wn = SCNNode(geometry: wind); wn.position = SCNVector3(len * 0.17, chassisH + 1.15, 0); wn.eulerAngles.z = 0.45
            chassisPivot.addChildNode(wn)

            let drv = SCNBox(width: 0.85, height: 0.95, length: 0.85, chamferRadius: 0.2)
            drv.firstMaterial?.diffuse.contents = nsColor("#FFB45E")
            let dn = SCNNode(geometry: drv); dn.position = SCNVector3(-len * 0.04, chassisH + 1.35, -wid * 0.20)
            chassisPivot.addChildNode(dn)
        } else if v.kind == .swat {
            let box = SCNBox(width: len * 0.74, height: 2.2, length: wid * 0.92, chamferRadius: 0.2)
            box.materials = [paintMat]
            let bn = SCNNode(geometry: box); bn.position = SCNVector3(-len * 0.10, chassisH + 1.65, 0)
            chassisPivot.addChildNode(bn)
            paintableNodes.append(bn)
        } else {
            let cabin = SCNBox(width: len * 0.48, height: 1.35, length: wid * 0.82, chamferRadius: 0.3)
            cabin.materials = [glassMat, glassMat, glassMat, glassMat, paintMat, paintMat]
            let cn = SCNNode(geometry: cabin); cn.position = SCNVector3(-len * 0.03, chassisH + 1.2, 0)
            chassisPivot.addChildNode(cn)
            paintableNodes.append(cn)
        }

        if v.kind == .cheetah || v.kind == .interceptor {
            let wing = SCNBox(width: 1.1, height: 0.28, length: wid * 0.98, chamferRadius: 0.08)
            wing.materials = [paintMat]
            let wn = SCNNode(geometry: wing); wn.position = SCNVector3(-len * 0.44, chassisH + 1.45, 0)
            chassisPivot.addChildNode(wn)
            paintableNodes.append(wn)
        }

        if v.kind == .viceCab {
            let sign = SCNBox(width: 1.2, height: 0.65, length: 2.2, chamferRadius: 0.1)
            sign.firstMaterial?.diffuse.contents = NSColor.white
            sign.firstMaterial?.emission.contents = nsColor("#FFD15C")
            let sn = SCNNode(geometry: sign); sn.position = SCNVector3(0, chassisH + 2.15, 0)
            chassisPivot.addChildNode(sn)
        }

        // 4 Low-Poly Wheels with Alloy Rims (Front 2 visibly turn when steering!)
        let wheelMat = SCNMaterial(); wheelMat.diffuse.contents = nsColor("#14171F")
        let rimMat = SCNMaterial(); rimMat.diffuse.contents = nsColor("#DCE6F2")
        func buildWheelNode() -> SCNNode {
            let holder = SCNNode()
            let wheel = SCNCylinder(radius: 0.78, height: 0.56); wheel.radialSegmentCount = 10; wheel.materials = [wheelMat]
            let wn = SCNNode(geometry: wheel); wn.eulerAngles.x = .pi / 2
            holder.addChildNode(wn)
            let rim = SCNCylinder(radius: 0.42, height: 0.60); rim.radialSegmentCount = 8; rim.materials = [rimMat]
            let rn = SCNNode(geometry: rim); rn.eulerAngles.x = .pi / 2
            holder.addChildNode(rn)
            return holder
        }

        let rearL = buildWheelNode(); rearL.position = SCNVector3(-len * 0.30, 0.78, -wid * 0.48); root.addChildNode(rearL)
        let rearR = buildWheelNode(); rearR.position = SCNVector3(-len * 0.30, 0.78, wid * 0.48); root.addChildNode(rearR)
        let frontL = buildWheelNode(); frontL.position = SCNVector3(len * 0.30, 0.78, -wid * 0.48); root.addChildNode(frontL)
        let frontR = buildWheelNode(); frontR.position = SCNVector3(len * 0.30, 0.78, wid * 0.48); root.addChildNode(frontR)

        // Headlights (+X) & Reactive Brake/Taillights (-X)
        let hlMat = SCNMaterial(); hlMat.diffuse.contents = nsColor("#FFF9D6"); hlMat.emission.contents = nsColor("#FFF9D6")
        let tlMat = SCNMaterial(); tlMat.diffuse.contents = nsColor("#FF3B5C"); tlMat.emission.contents = nsColor("#FF3B5C")
        for sz in [-wid * 0.32, wid * 0.32] {
            let hl = SCNNode(geometry: SCNBox(width: 0.25, height: 0.52, length: 1.0, chamferRadius: 0.05))
            hl.geometry?.materials = [hlMat]
            hl.position = SCNVector3(len * 0.50, chassisH * 0.5 + 0.65, sz)
            chassisPivot.addChildNode(hl)

            let tl = SCNNode(geometry: SCNBox(width: 0.25, height: 0.48, length: 1.0, chamferRadius: 0.05))
            tl.geometry?.materials = [tlMat]
            tl.position = SCNVector3(-len * 0.50, chassisH * 0.5 + 0.65, sz)
            chassisPivot.addChildNode(tl)
        }

        // 3D Headlight Beams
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
        chassisPivot.addChildNode(headlightNode)

        // Twin 3D Nitro Afterburner Flame Cones!
        let nitroNode = SCNNode()
        let flameMat = SCNMaterial(); flameMat.diffuse.contents = nsColor("#3FF2FF"); flameMat.emission.contents = nsColor("#3FF2FF"); flameMat.lightingModel = .constant
        for sz in [-wid * 0.24, wid * 0.24] {
            let cone = SCNCone(topRadius: 0.05, bottomRadius: 0.68, height: 4.6)
            cone.radialSegmentCount = 8
            cone.materials = [flameMat]
            let fn = SCNNode(geometry: cone)
            fn.eulerAngles.z = .pi / 2
            fn.position = SCNVector3(-len * 0.5 - 2.3, 0.92, sz)
            nitroNode.addChildNode(fn)
        }
        nitroNode.isHidden = true
        chassisPivot.addChildNode(nitroNode)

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
            chassisPivot.addChildNode(sl)
            chassisPivot.addChildNode(sr)
            sirenL = sl
            sirenR = sr
        }

        let fireGeo = SCNSphere(radius: 1.8)
        let fMat = SCNMaterial(); fMat.diffuse.contents = nsColor("#FFB45E", alpha: 0.85); fMat.emission.contents = nsColor("#FF5A64"); fMat.lightingModel = .constant
        fireGeo.materials = [fMat]
        let fireNode = SCNNode(geometry: fireGeo)
        fireNode.position = SCNVector3(len * 0.28, chassisH + 1.2, 0)
        fireNode.isHidden = true
        chassisPivot.addChildNode(fireNode)

        scene.rootNode.addChildNode(root)
        return VehicleRig(
            root: root,
            chassisPivot: chassisPivot,
            shadowNode: shadowNode,
            underglowNode: underglowNode,
            bodyNodes: paintableNodes,
            frontWheelL: frontL,
            frontWheelR: frontR,
            tailLightMat: tlMat,
            headlightNode: headlightNode,
            nitroNode: nitroNode,
            sirenLeft: sirenL,
            sirenRight: sirenR,
            fireNode: fireNode,
            lastColorHex: v.colorHex
        )
    }

    private func makePickupNode(_ p: StreetPickup) -> SCNNode {
        let root = SCNNode()
        let col = nsColor(p.accentHex)
        let mat = SCNMaterial()
        mat.diffuse.contents = col
        mat.emission.contents = col
        mat.lightingModel = .constant

        switch p.kind {
        case .cash:
            let stack = SCNBox(width: 2.6, height: 1.2, length: 1.5, chamferRadius: 0.15)
            stack.materials = [mat]
            root.addChildNode(SCNNode(geometry: stack))
        case .nitro:
            let cyl = SCNCylinder(radius: 0.85, height: 2.6)
            cyl.radialSegmentCount = 10
            cyl.materials = [mat]
            let n = SCNNode(geometry: cyl); n.eulerAngles.z = 0.28
            root.addChildNode(n)
        case .repair:
            let b1 = SCNBox(width: 2.4, height: 0.8, length: 0.8, chamferRadius: 0.1); b1.materials = [mat]
            let b2 = SCNBox(width: 0.8, height: 2.4, length: 0.8, chamferRadius: 0.1); b2.materials = [mat]
            root.addChildNode(SCNNode(geometry: b1))
            root.addChildNode(SCNNode(geometry: b2))
        case .astraTrophy:
            // Golden rotating Atelier Astra Octahedron Star Trophy!
            let p1 = SCNPyramid(width: 2.2, height: 2.2, length: 2.2); p1.materials = [mat]
            let p2 = SCNPyramid(width: 2.2, height: 2.2, length: 2.2); p2.materials = [mat]
            let n1 = SCNNode(geometry: p1)
            let n2 = SCNNode(geometry: p2); n2.eulerAngles.z = .pi
            root.addChildNode(n1)
            root.addChildNode(n2)
        }

        // Glowing ground halo ring
        let ring = SCNTorus(ringRadius: 2.4, pipeRadius: 0.14)
        let rMat = SCNMaterial(); rMat.diffuse.contents = col.withAlphaComponent(0.6); rMat.emission.contents = col; rMat.lightingModel = .constant
        ring.materials = [rMat]
        let rn = SCNNode(geometry: ring)
        rn.position = SCNVector3(0, -1.6, 0)
        root.addChildNode(rn)

        scene.rootNode.addChildNode(root)
        return root
    }

    private func makePedRig(shirtHex: String, hairHex: String, isPlayer: Bool) -> (root: SCNNode, leftLeg: SCNNode, rightLeg: SCNNode, weaponBar: SCNNode) {
        let root = SCNNode()
        let scale: CGFloat = isPlayer ? 1.15 : 1.0

        let sh = SCNPlane(width: 2.6 * scale, height: 2.6 * scale)
        sh.firstMaterial?.diffuse.contents = contactShadowTex
        sh.firstMaterial?.writesToDepthBuffer = false
        let shN = SCNNode(geometry: sh); shN.eulerAngles.x = -.pi / 2; shN.position = SCNVector3(0, 0.05, 0); shN.opacity = 0.55
        root.addChildNode(shN)

        let torso = SCNBox(width: 1.1 * scale, height: 1.55 * scale, length: 1.65 * scale, chamferRadius: 0.2)
        torso.firstMaterial?.diffuse.contents = nsColor(shirtHex)
        let torsoNode = SCNNode(geometry: torso); torsoNode.position = SCNVector3(0, 2.25 * scale, 0)
        root.addChildNode(torsoNode)

        let head = SCNBox(width: 1.05 * scale, height: 1.05 * scale, length: 1.05 * scale, chamferRadius: 0.25)
        head.firstMaterial?.diffuse.contents = nsColor(hairHex)
        let headNode = SCNNode(geometry: head); headNode.position = SCNVector3(0, 3.55 * scale, 0)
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
            let cyl = SCNCylinder(radius: 0.75, height: 2.2); cyl.radialSegmentCount = 8; cyl.firstMaterial?.diffuse.contents = nsColor("#FF4258")
            let cn = SCNNode(geometry: cyl); cn.position = SCNVector3(0, 1.1, 0); root.addChildNode(cn)
            let cap = SCNSphere(radius: 0.78); cap.firstMaterial?.diffuse.contents = nsColor("#FFD15C")
            let capN = SCNNode(geometry: cap); capN.position = SCNVector3(0, 2.2, 0); root.addChildNode(capN)

        case .streetLamp:
            let pole = SCNCylinder(radius: 0.28, height: 11.5); pole.radialSegmentCount = 6; pole.firstMaterial?.diffuse.contents = nsColor("#242D40")
            let pn = SCNNode(geometry: pole); pn.position = SCNVector3(0, 5.75, 0); root.addChildNode(pn)

            let bulb = SCNSphere(radius: 0.85)
            let bm = SCNMaterial(); bm.diffuse.contents = nsColor(prop.colorHex); bm.emission.contents = nsColor(prop.colorHex)
            bulb.materials = [bm]
            let bn = SCNNode(geometry: bulb); bn.position = SCNVector3(0, 11.7, 0); root.addChildNode(bn)

            let halo = SCNPlane(width: 24, height: 24)
            let hm = SCNMaterial()
            let gTex = Self.makeRadialGlowTexture(color: nsColor(prop.colorHex))
            hm.diffuse.contents = gTex; hm.emission.contents = gTex; hm.lightingModel = .constant; hm.writesToDepthBuffer = false
            halo.materials = [hm]
            let hn = SCNNode(geometry: halo); hn.eulerAngles.x = -.pi / 2; hn.position = SCNVector3(0, 0.08, 0); hn.isHidden = true
            root.addChildNode(hn)
            glowNode = hn
            lampGlowNodes.append(hn)

        case .umbrella:
            let pole = SCNCylinder(radius: 0.22, height: 4.8); pole.firstMaterial?.diffuse.contents = NSColor.white
            let pn = SCNNode(geometry: pole); pn.position = SCNVector3(0, 2.4, 0); root.addChildNode(pn)
            let canopy = SCNCone(topRadius: 0.1, bottomRadius: 3.6, height: 1.6); canopy.radialSegmentCount = 8
            canopy.firstMaterial?.diffuse.contents = nsColor(prop.colorHex); canopy.firstMaterial?.isDoubleSided = true
            let cn = SCNNode(geometry: canopy); cn.position = SCNVector3(0, 4.9, 0); root.addChildNode(cn)

        case .neonCrate:
            let box = SCNBox(width: 3.2, height: 3.2, length: 3.2, chamferRadius: 0.15)
            box.firstMaterial?.diffuse.contents = nsColor("#243049")
            box.firstMaterial?.emission.contents = nsColor(prop.colorHex, alpha: 0.45)
            let bn = SCNNode(geometry: box); bn.position = SCNVector3(0, 1.6, 0); root.addChildNode(bn)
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
            scene.fogStartDistance = 240
            scene.fogEndDistance = 660
            sunLightNode.light?.color = nsColor("#FFF8E6")
            sunLightNode.light?.intensity = 1340
            sunLightNode.eulerAngles = SCNVector3(-0.78, 0.52, 0)
            ambientLightNode.light?.color = nsColor("#D8F0FF")
            ambientLightNode.light?.intensity = 560
            outrunSunNode.opacity = 0.72
            starfieldNode.isHidden = true
            for cm in cloudMaterials { cm.diffuse.contents = NSColor.white.withAlphaComponent(0.86) }

        case .sunset:
            scene.background.contents = Self.makeSkyGradientTexture(top: nsColor("#27164D"), mid: nsColor("#D94E88"), bottom: nsColor("#FFB45E"))
            scene.fogColor = nsColor("#D46B82")
            scene.fogStartDistance = 195
            scene.fogEndDistance = 580
            sunLightNode.light?.color = nsColor("#FFB070")
            sunLightNode.light?.intensity = 1080
            sunLightNode.eulerAngles = SCNVector3(-0.36, 1.35, 0)
            ambientLightNode.light?.color = nsColor("#995880")
            ambientLightNode.light?.intensity = 430
            outrunSunNode.opacity = 1.0
            starfieldNode.isHidden = true
            for cm in cloudMaterials { cm.diffuse.contents = nsColor("#FF99B8", alpha: 0.78) }

        case .neonNight:
            scene.background.contents = Self.makeSkyGradientTexture(top: nsColor("#040814"), mid: nsColor("#0E1230"), bottom: nsColor("#26133D"))
            scene.fogColor = nsColor("#0B0F26")
            scene.fogStartDistance = 175
            scene.fogEndDistance = 540
            sunLightNode.light?.color = nsColor("#5C78C4")
            sunLightNode.light?.intensity = 350
            sunLightNode.eulerAngles = SCNVector3(-0.62, 0.8, 0)
            ambientLightNode.light?.color = nsColor("#2B3560")
            ambientLightNode.light?.intensity = 290
            outrunSunNode.opacity = 0.88
            starfieldNode.isHidden = false
            for cm in cloudMaterials { cm.diffuse.contents = nsColor("#281A45", alpha: 0.65) }
        }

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

        // 1. Animate ocean waves, palm breeze, drifting sky clouds & bobbing yachts!
        oceanNode.geometry?.firstMaterial?.diffuse.contentsTransform = SCNMatrix4Mult(
            SCNMatrix4MakeScale(24, 34, 1),
            SCNMatrix4MakeTranslation(CGFloat(sin(engine.worldTime * 0.9) * 0.35), CGFloat(engine.worldTime * 0.14), 0)
        )
        for (crown, phase) in palmCrownNodes {
            crown.eulerAngles.z = CGFloat(sin(engine.worldTime * 1.4 + phase) * 0.09)
            crown.eulerAngles.x = CGFloat(cos(engine.worldTime * 1.1 + phase) * 0.06)
        }
        for (cloud, speed) in cloudNodes {
            var x = cloud.position.x + speed * 0.03
            if x > 660 { x = -60 }
            cloud.position.x = x
        }
        for (yacht, baseZ, phase) in yachtNodes {
            yacht.position.y = CGFloat(0.65 + sin(engine.worldTime * 1.6 + phase) * 0.32)
            yacht.position.z = baseZ + CGFloat(sin(engine.worldTime * 0.25 + phase) * 8.0)
            yacht.eulerAngles.z = CGFloat(sin(engine.worldTime * 1.4 + phase) * 0.05)
        }

        // 2. Sync Vehicles (with Contact Shadows, Chassis Body Roll, Pitch, Front Wheel Steering & Underglow!)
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

            let h3D = CGFloat(v.heightZ) * Self.worldScale
            rig.root.position = pos3D(v.pos, y: v.heightZ)
            rig.root.eulerAngles.y = CGFloat(-v.angle)

            // Keep grounded contact shadow pinned to asphalt (y=0.06) even when flying off Stunt Ramps!
            rig.shadowNode.position.y = -h3D + 0.06
            rig.shadowNode.opacity = max(0.15, 0.72 - h3D * 0.04)

            // Neon underglow under player's ride during Sunset & Neon Night!
            rig.underglowNode.isHidden = !(v.isPlayerOwned && lightsOn && !v.isWrecked)
            rig.underglowNode.position.y = -h3D + 0.08

            // Juicy Arcade Chassis Roll & Pitch!
            let roll = CGFloat(v.steerVisual) * (v.drifting ? 0.14 : 0.075) * min(1.0, CGFloat(abs(v.speed)) / 180.0)
            let pitch: CGFloat
            if v.heightZ > 1.0 {
                pitch = CGFloat(max(-0.35, min(0.42, v.velZ * 0.0022)))
            } else if v.nitroActive {
                pitch = 0.055 // rear squat on Nitro!
            } else if v.braking && abs(v.speed) > 40 {
                pitch = -0.045 // nose dive on brake!
            } else {
                pitch = 0
            }
            rig.chassisPivot.eulerAngles.x = roll
            rig.chassisPivot.eulerAngles.z = pitch

            // Turning front wheels!
            let wheelTurn = CGFloat(-v.steerVisual) * 0.42
            rig.frontWheelL.eulerAngles.y = wheelTurn
            rig.frontWheelR.eulerAngles.y = wheelTurn

            // Bright flare on brake/drift taillights!
            rig.tailLightMat.emission.intensity = (v.braking || v.drifting) ? 2.4 : 0.85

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

        // 6. Sync Spinning 3D Street Pickups
        for pk in engine.pickups {
            let node: SCNNode
            if let existing = pickupNodes[pk.id] {
                node = existing
            } else {
                node = makePickupNode(pk)
                pickupNodes[pk.id] = node
            }
            let visible = !pk.collectedForever && pk.respawnTimer <= 0
            node.isHidden = !visible
            if visible {
                let bob = 10.0 + sin(engine.worldTime * 3.2 + Double(pk.id)) * 2.5
                node.position = pos3D(pk.pos, y: bob)
                node.eulerAngles.y = CGFloat(engine.worldTime * 2.2 + Double(pk.id))
            }
        }

        // 7. Sync Mission Beacon Pillar & Floating 3D Guidance Arrow above Player!
        if let m = engine.activeMission, engine.screenState == .playing {
            missionBeaconNode.isHidden = false
            missionBeaconNode.position = pos3D(m.targetPos, y: 162)
            let col = nsColor(m.stage == 1 ? "#FFB45E" : "#3FF2FF")
            missionBeaconMat.diffuse.contents = col.withAlphaComponent(0.22)
            missionBeaconMat.emission.contents = col.withAlphaComponent(0.55)
            let pulse = CGFloat(0.88 + 0.16 * sin(engine.worldTime * 5.0))
            missionBeaconNode.scale = SCNVector3(pulse, 1, pulse)

            // Hovering 3D arrow above player pointing straight to active mission!
            let showArrow = engine.cameraMode != .hood3D
            guidanceArrowNode.isHidden = !showArrow
            if showArrow {
                let toTarget = m.targetPos - engine.player.pos
                let targetAng = atan2(toTarget.y, toTarget.x)
                let hoverY = Double(engine.currentVehicle?.heightZ ?? 0) + 27.0 + sin(engine.worldTime * 4.5) * 1.4
                guidanceArrowNode.position = pos3D(engine.player.pos, y: hoverY)
                guidanceArrowNode.eulerAngles.y = CGFloat(-targetAng)
                guidanceArrowMat.diffuse.contents = col
                guidanceArrowMat.emission.contents = col
            }
        } else {
            missionBeaconNode.isHidden = true
            guidanceArrowNode.isHidden = true
        }

        // 8. Sync 3D Asphalt Skid Marks Pool
        let recentSkids = engine.skidMarks.suffix(skidPool.count)
        let skidArr = Array(recentSkids)
        for (i, node) in skidPool.enumerated() {
            if i < skidArr.count {
                let sk = skidArr[i]
                let mid = (sk.from + sk.to) * 0.5
                let delta = sk.to - sk.from
                let len = max(0.3, CGFloat(delta.length) * Self.worldScale)
                let ang = atan2(delta.y, delta.x)
                node.isHidden = false
                node.position = pos3D(mid, y: 0.25)
                node.eulerAngles = SCNVector3(-.pi / 2, CGFloat(-ang), 0)
                node.scale = SCNVector3(len, 1.0, 1.0)
            } else {
                node.isHidden = true
            }
        }

        // 9. Sync Overhead VCPD Chopper
        chopperRoot.isHidden = !engine.chopper.active
        if engine.chopper.active {
            chopperRoot.position = pos3D(engine.chopper.pos, y: 210)
            chopperRoot.eulerAngles.y = CGFloat(-engine.chopper.angle)
            chopperRotor.eulerAngles.y = CGFloat(engine.chopper.rotorAngle)
            chopperBeam.opacity = lightsOn ? 0.95 : 0.45
        }

        // 10. Sync Projectiles Pool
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

        // 11. Sync 3D Explosion Fireballs & Shockwave Rings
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

        // 12. Sync 3D Particles Pool
        let count = min(particlePool.count, engine.particles.count)
        for i in 0..<particlePool.count {
            let node = particlePool[i]
            if i < count {
                let pt = engine.particles[i]
                let alpha = CGFloat(max(0, pt.life / max(0.01, pt.maxLife)))
                let sz = CGFloat(pt.size) * 0.16
                node.isHidden = false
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

        // 13. Update Street-Level 3D Camera & Celestial Outrun Sun
        update3DCamera(engine: engine)
        let sunY: CGFloat = switch engine.timeOfDay {
        case .sunny: 132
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
            let dist: CGFloat = (engine.player.vehicleID != nil ? 17.5 : 12.5) + nitroBoost * 3.2
            let height: CGFloat = (engine.player.vehicleID != nil ? 5.8 : 4.6) + targetHeight * 0.55
            cameraNode.position = SCNVector3(px - fwdX * dist + shakeX, height + shakeY, pz - fwdZ * dist)
            cameraNode.look(at: SCNVector3(px + fwdX * 32.0, 3.6 + targetHeight * 0.65, pz + fwdZ * 32.0))
            cameraNode.camera?.fieldOfView = 64 + nitroBoost * 8.0

        case .hood3D:
            let fwdOff: CGFloat = engine.player.vehicleID != nil ? 1.8 : 0.8
            let eyeY: CGFloat = (engine.player.vehicleID != nil ? 3.5 : 3.9) + targetHeight
            let carFwdX = CGFloat(cos(engine.player.angle))
            let carFwdZ = CGFloat(sin(engine.player.angle))
            cameraNode.position = SCNVector3(px + carFwdX * fwdOff + shakeX * 0.4, eyeY + shakeY * 0.4, pz + carFwdZ * fwdOff)
            cameraNode.look(at: SCNVector3(px + carFwdX * 55.0, eyeY - 0.5, pz + carFwdZ * 55.0))
            cameraNode.camera?.fieldOfView = 72 + nitroBoost * 9.0

        case .wideChase3D:
            let dist: CGFloat = 24.5 + nitroBoost * 4.0
            let height: CGFloat = 8.4 + targetHeight * 0.55
            cameraNode.position = SCNVector3(px - fwdX * dist + shakeX, height + shakeY, pz - fwdZ * dist)
            cameraNode.look(at: SCNVector3(px + fwdX * 28.0, 3.4 + targetHeight * 0.65, pz + fwdZ * 28.0))
            cameraNode.camera?.fieldOfView = 62 + nitroBoost * 7.0
        }
    }

    // MARK: - Procedural Retro Pixel-Art Texture Generators

    private static func makeContactShadowTexture() -> NSImage {
        let sz = NSSize(width: 64, height: 64)
        let img = NSImage(size: sz)
        img.lockFocus()
        NSColor.clear.setFill()
        NSRect(origin: .zero, size: sz).fill()
        if let grad = NSGradient(starting: NSColor.black.withAlphaComponent(0.90), ending: NSColor.black.withAlphaComponent(0.0)) {
            grad.draw(fromCenter: NSPoint(x: 32, y: 32), radius: 8, toCenter: NSPoint(x: 32, y: 32), radius: 30, options: [])
        }
        img.unlockFocus()
        return img
    }

    private static func makeRoadTexture(vertical: Bool) -> NSImage {
        let sz = NSSize(width: 64, height: 64)
        let img = NSImage(size: sz)
        img.lockFocus()
        NSColor(srgbRed: 0.16, green: 0.18, blue: 0.24, alpha: 1).setFill()
        NSRect(origin: .zero, size: sz).fill()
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
        let sz = NSSize(width: 440, height: 68)
        let img = NSImage(size: sz)
        img.lockFocus()
        NSColor(srgbRed: 0.04, green: 0.06, blue: 0.11, alpha: 0.90).setFill()
        let bg = NSBezierPath(roundedRect: NSRect(x: 4, y: 4, width: 432, height: 60), xRadius: 10, yRadius: 10)
        bg.fill()
        color.setStroke()
        bg.lineWidth = 4
        bg.stroke()

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 25, weight: .black),
            .foregroundColor: color,
            .paragraphStyle: style
        ]
        (text as NSString).draw(in: NSRect(x: 8, y: 17, width: 424, height: 36), withAttributes: attrs)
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
