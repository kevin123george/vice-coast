import AppKit
import CoreGraphics
import SceneKit
import SwiftUI

/// Metal-backed Retro 3D Bamberg Altstadt World & 60fps Entity Controller
/// Modeled directly from Little Bamberg's real OpenStreetMap Bamberg dataset & landmarks!
@MainActor
final class Vice3DSceneController {
    static let worldScale: CGFloat = 0.2 // 1 Bamberg unit = 10 world units = 2.0 3D meters

    let scene = SCNScene()
    let cameraNode = SCNNode()

    private let sunLightNode = SCNNode()
    private let ambientLightNode = SCNNode()
    private let outrunSunNode = SCNNode()
    private let riverMaterial = SCNMaterial()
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
    private var riverBoats: [(SCNNode, CGFloat, Double)] = []
    private var lampGlowNodes: [SCNNode] = []
    private var treeCrownNodes: [(SCNNode, Double)] = []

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

    // Overhead Polizei / VCPD Chopper
    private let chopperRoot = SCNNode()
    private let chopperRotor = SCNNode()
    private let chopperBeam = SCNNode()

    // Pooled nodes
    private var projectilePool: [SCNNode] = []
    private var explosionPool: [(sphere: SCNNode, ring: SCNNode)] = []
    private var particlePool: [SCNNode] = []
    private var skidPool: [SCNNode] = []

    private let contactShadowTex: NSImage
    private var currentTimeOfDay: TimeOfDay?

    init() {
        self.contactShadowTex = Self.makeContactShadowTexture()
        setupCameraAndLights()
        buildBambergCity()
        buildSkyAndRiverLife()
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
        cam.zFar = 950
        cam.fieldOfView = 64
        cameraNode.camera = cam
        cameraNode.position = pos3D(CityWorld.playerSpawnPos, y: 45)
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
        amb.intensity = 560
        ambientLightNode.light = amb
        scene.rootNode.addChildNode(ambientLightNode)

        // Giant Retro Outrun Striped Sun on the Horizon!
        let sunGeo = SCNPlane(width: 260, height: 260)
        let sunMat = SCNMaterial()
        let sunTex = Self.makeOutrunSunTexture()
        sunMat.diffuse.contents = sunTex
        sunMat.emission.contents = sunTex
        sunMat.lightingModel = .constant
        sunMat.isDoubleSided = true
        sunMat.writesToDepthBuffer = false
        sunGeo.materials = [sunMat]
        outrunSunNode.geometry = sunGeo
        outrunSunNode.position = SCNVector3(300, 120, 800)
        scene.rootNode.addChildNode(outrunSunNode)
    }

    // MARK: - Real OpenStreetMap Bamberg 3D World (1-to-1 Google Maps Accurate!)

    private func buildBambergCity() {
        let s = Self.worldScale
        let world = CityWorld.shared

        // 1. Lush Franconian Green Hills Base + Warm Altstadt Ground
        let meadowGeo = SCNPlane(width: CGFloat(CityWorld.width) * s + 520, height: CGFloat(CityWorld.height) * s + 520)
        meadowGeo.firstMaterial?.diffuse.contents = nsColor("#3B6E4C")
        meadowGeo.firstMaterial?.roughness.contents = 1.0
        let meadowNode = SCNNode(geometry: meadowGeo)
        meadowNode.eulerAngles.x = -.pi / 2
        meadowNode.position = SCNVector3(CGFloat(CityWorld.originX) * s, -0.24, CGFloat(CityWorld.originY) * s)
        scene.rootNode.addChildNode(meadowNode)

        let townGeo = SCNPlane(width: CGFloat(CityWorld.width) * s * 0.92, height: CGFloat(CityWorld.height) * s * 0.92)
        let townMat = SCNMaterial()
        townMat.diffuse.contents = Self.makeGridTileTexture(base: nsColor("#D8CBB8"), line: nsColor("#C2B39F"))
        townMat.diffuse.contentsTransform = SCNMatrix4MakeScale(220, 220, 1)
        townMat.diffuse.wrapS = .repeat
        townMat.diffuse.wrapT = .repeat
        townMat.diffuse.magnificationFilter = .nearest
        townGeo.materials = [townMat]
        let townNode = SCNNode(geometry: townGeo)
        townNode.eulerAngles.x = -.pi / 2
        townNode.position = SCNVector3(CGFloat(CityWorld.originX) * s, -0.16, CGFloat(CityWorld.originY) * s)
        scene.rootNode.addChildNode(townNode)

        // 2. Real 32 Bamberg Parks & Gardens (Flattened into 1 Metal draw call!)
        let parkMat = SCNMaterial(); parkMat.diffuse.contents = nsColor("#3CA364")
        let parksGroup = SCNNode()
        for pk in world.parks where pk.points.count >= 3 {
            let path = NSBezierPath()
            for (idx, pt) in pk.points.enumerated() {
                let p = NSPoint(x: CGFloat(pt.x) * s, y: -CGFloat(pt.y) * s)
                if idx == 0 { path.move(to: p) } else { path.line(to: p) }
            }
            path.close()
            let shape = SCNShape(path: path, extrusionDepth: 0.08)
            shape.materials = [parkMat]
            let n = SCNNode(geometry: shape)
            n.eulerAngles.x = -.pi / 2
            n.position = SCNVector3(0, -0.11, 0)
            parksGroup.addChildNode(n)
        }
        scene.rootNode.addChildNode(parksGroup.flattenedClone())

        // 3. Real Regnitz River (BOTH Linker & Rechter Regnitzarm — Flattened into 1 Metal draw call!)
        riverMaterial.diffuse.contents = Self.makeOceanTexture()
        riverMaterial.diffuse.contentsTransform = SCNMatrix4MakeScale(10, 10, 1)
        riverMaterial.diffuse.wrapS = .repeat
        riverMaterial.diffuse.wrapT = .repeat
        riverMaterial.diffuse.magnificationFilter = .nearest
        riverMaterial.specular.contents = NSColor.white.withAlphaComponent(0.45)

        let waterGroup = SCNNode()
        for ring in world.waterPolygons where ring.count >= 3 {
            let path = NSBezierPath()
            for (idx, pt) in ring.enumerated() {
                let p = NSPoint(x: CGFloat(pt.x) * s, y: -CGFloat(pt.y) * s)
                if idx == 0 { path.move(to: p) } else { path.line(to: p) }
            }
            path.close()
            let shape = SCNShape(path: path, extrusionDepth: 0.14)
            shape.materials = [riverMaterial]
            let wNode = SCNNode(geometry: shape)
            wNode.eulerAngles.x = -.pi / 2
            wNode.position = SCNVector3(0, -0.07, 0)
            waterGroup.addChildNode(wNode)
        }
        for wl in world.riverPolylines where wl.count >= 2 {
            for i in 0..<(wl.count - 1) {
                let a = wl[i], b = wl[i + 1]
                let delta = b - a
                let len = CGFloat(delta.length) * s
                guard len > 0.5 else { continue }
                let mid = (a + b) * 0.5
                let ang = atan2(delta.y, delta.x)
                let seg = SCNPlane(width: len + 4.0, height: 18.0)
                seg.materials = [riverMaterial]
                let sn = SCNNode(geometry: seg)
                sn.eulerAngles = SCNVector3(-.pi / 2, CGFloat(-ang), 0)
                sn.position = SCNVector3(CGFloat(mid.x) * s, -0.08, CGFloat(mid.y) * s)
                waterGroup.addChildNode(sn)
            }
        }
        let flatWater = waterGroup.flattenedClone()
        flatWater.geometry?.materials = [riverMaterial]
        scene.rootNode.addChildNode(flatWater)

        // 4. All 1,477 Real OpenStreetMap Bamberg Streets & Bridges (Flattened into 3 Metal draw calls!)
        let majorRoadMat = SCNMaterial()
        majorRoadMat.diffuse.contents = Self.makeBambergStreetTexture()
        majorRoadMat.diffuse.wrapS = .repeat
        majorRoadMat.diffuse.wrapT = .repeat
        majorRoadMat.diffuse.magnificationFilter = .nearest

        let cobbleRoadMat = SCNMaterial()
        cobbleRoadMat.diffuse.contents = Self.makeGridTileTexture(base: nsColor("#565B66"), line: nsColor("#464B56"))
        cobbleRoadMat.diffuse.wrapS = .repeat
        cobbleRoadMat.diffuse.wrapT = .repeat
        cobbleRoadMat.diffuse.magnificationFilter = .nearest

        let bridgeDeckMat = SCNMaterial(); bridgeDeckMat.diffuse.contents = nsColor("#4A4F5C")
        let parapetMat = SCNMaterial(); parapetMat.diffuse.contents = nsColor("#D7C4A3")

        let majorRoadsGroup = SCNNode()
        let cobbleRoadsGroup = SCNNode()
        let bridgesGroup = SCNNode()

        for road in world.roads where road.points.count >= 2 {
            let rw = CGFloat(road.width) * s
            let isMajor = road.kind == "primary" || road.kind == "secondary" || road.kind == "tertiary"
            let yLevel: CGFloat = road.isBridge ? 0.16 : (isMajor ? 0.02 : 0.0)
            let mat = isMajor ? majorRoadMat : cobbleRoadMat

            for i in 0..<(road.points.count - 1) {
                let a = road.points[i], b = road.points[i + 1]
                let delta = b - a
                let len = CGFloat(delta.length) * s
                guard len > 0.35 else { continue }
                let mid = (a + b) * 0.5
                let ang = atan2(delta.y, delta.x)

                if road.isBridge {
                    let bRoot = SCNNode()
                    bRoot.position = SCNVector3(CGFloat(mid.x) * s, yLevel, CGFloat(mid.y) * s)
                    bRoot.eulerAngles.y = CGFloat(-ang)
                    let deck = SCNBox(width: len + 2.0, height: 0.45, length: rw, chamferRadius: 0.06)
                    deck.materials = [bridgeDeckMat]
                    bRoot.addChildNode(SCNNode(geometry: deck))
                    for zSide in [-1.0, 1.0] {
                        let rail = SCNBox(width: len + 1.8, height: 1.25, length: 0.55, chamferRadius: 0.06)
                        rail.materials = [parapetMat]
                        let rn = SCNNode(geometry: rail); rn.position = SCNVector3(0, 0.68, CGFloat(zSide) * (rw * 0.5))
                        bRoot.addChildNode(rn)
                    }
                    bridgesGroup.addChildNode(bRoot)
                } else {
                    let seg = SCNPlane(width: len + rw * 0.35, height: rw)
                    seg.materials = [mat]
                    let sn = SCNNode(geometry: seg)
                    sn.eulerAngles = SCNVector3(-.pi / 2, CGFloat(-ang), 0)
                    sn.position = SCNVector3(CGFloat(mid.x) * s, yLevel, CGFloat(mid.y) * s)
                    if isMajor { majorRoadsGroup.addChildNode(sn) } else { cobbleRoadsGroup.addChildNode(sn) }
                }
            }
        }
        scene.rootNode.addChildNode(majorRoadsGroup.flattenedClone())
        scene.rootNode.addChildNode(cobbleRoadsGroup.flattenedClone())
        scene.rootNode.addChildNode(bridgesGroup.flattenedClone())

        // 5. All 950 Real True-Polygon Bamberg Buildings (Flattened into 8 palette buckets = 8 draw calls!)
        let wallPaletteHexes = ["#F2DEC2", "#E8B99A", "#E6C7A8", "#DFC2B0", "#F3E5D0", "#D9B48F", "#D5C6B5", "#E8CFAC"]
        let accentPaletteHexes = ["#FFB45E", "#3FF2FF", "#FF5E9C", "#7CF5D4", "#FFD15C"]
        var sharedWallMats: [SCNMaterial] = []
        var wallDayNight: [(NSImage, NSImage)] = []
        for i in 0..<wallPaletteHexes.count {
            let day = Self.makeBuildingFacadeTexture(wallColor: nsColor(wallPaletteHexes[i]), accentColor: nsColor(accentPaletteHexes[i % accentPaletteHexes.count]), night: false, timber: i % 3 == 0)
            let night = Self.makeBuildingFacadeTexture(wallColor: .black, accentColor: nsColor(accentPaletteHexes[i % accentPaletteHexes.count]), night: true, timber: false)
            let wm = makeTrackedWallMat(day: day, night: night, tileX: 5.5, tileY: 2.2)
            wm.name = "bamWall-\(i)"
            sharedWallMats.append(wm)
            wallDayNight.append((day, night))
        }
        let roofHexes = ["#B54A32", "#A33E29", "#C45B3B", "#8F3828", "#4A5260", "#B85138"]
        let sharedRoofMats: [SCNMaterial] = roofHexes.map { hex in
            let m = SCNMaterial(); m.diffuse.contents = nsColor(hex); m.name = "bamRoof"; return m
        }

        let buildingBuckets: [SCNNode] = (0..<wallPaletteHexes.count).map { _ in SCNNode() }
        for (idx, b) in world.buildings.enumerated() where b.polygon.count >= 3 {
            let bucketIdx = idx % sharedWallMats.count
            let node = makeTruePolygonBambergBuildingNode(
                b,
                wallMat: sharedWallMats[bucketIdx],
                roofMat: sharedRoofMats[idx % sharedRoofMats.count]
            )
            buildingBuckets[bucketIdx].addChildNode(node)
        }
        for (bIdx, bucket) in buildingBuckets.enumerated() where !bucket.childNodes.isEmpty {
            let flat = bucket.flattenedClone()
            // Re-register flattened wall materials so Sunset/Neon Night emissive toggle updates all 950 buildings!
            if let mats = flat.geometry?.materials {
                let (day, night) = wallDayNight[bIdx]
                for m in mats where m.name == "bamWall-\(bIdx)" {
                    buildingWallMaterials.append((m, day, night))
                }
            }
            scene.rootNode.addChildNode(flat)
        }

        // 6. All 8 Verified Google Maps Bamberg Landmarks!
        for lm in world.landmarks {
            buildBambergLandmark(lm)
        }

        // 7. Franconian Linden & Chestnut Trees in real Bamberg parks
        for tree in world.palms {
            buildBambergTree(tree)
        }

        // 8. 3D Stunt Ramps, Speed Trap Radar Arches & Pay 'n' Spray
        for ramp in world.stuntRamps {
            build3DStuntRamp(ramp)
        }
        for trap in world.speedTraps {
            build3DSpeedTrapArch(trap)
        }
        buildPayNSprayBay()
    }

    private func makeTruePolygonBambergBuildingNode(_ b: BuildingBlock, wallMat: SCNMaterial, roofMat: SCNMaterial) -> SCNNode {
        let s = Self.worldScale
        let bh = CGFloat(max(5.5, b.height * 1.15))

        let path = NSBezierPath()
        for (i, pt) in b.polygon.enumerated() {
            let p = NSPoint(x: CGFloat(pt.x) * s, y: -CGFloat(pt.y) * s)
            if i == 0 { path.move(to: p) } else { path.line(to: p) }
        }
        path.close()

        let shape = SCNShape(path: path, extrusionDepth: bh)
        shape.chamferRadius = 0.25
        shape.materials = [roofMat, wallMat, wallMat, roofMat, roofMat]
        let node = SCNNode(geometry: shape)
        node.eulerAngles.x = -.pi / 2
        node.position = SCNVector3(0, bh * 0.5, 0)
        return node
    }

    // MARK: - Bespoke Low-Poly 3D Bamberg Landmarks (Modeled after Little Bamberg!)

    private func buildBambergLandmark(_ lm: BambergLandmark) {
        let root = SCNNode()
        root.position = pos3D(lm.pos)
        root.eulerAngles.y = CGFloat(-lm.yaw)

        let sandstone = nsColor("#DEC7A4")
        let plaster = nsColor("#F3DEC2")
        let roofRed = nsColor("#A8402A")
        let slate = nsColor("#46505E")
        let copper = nsColor("#4FA389")
        let timber = nsColor("#4A3321")
        let ochre = nsColor("#E0A85B")
        let neonCol = nsColor(lm.kind.accentHex)

        switch lm.kind {
        case .rathaus:
            // ALTES RATHAUS on its island pier in the Regnitz: baroque frescoed body + copper onion-dome gate tower + Rottmeisterhaus!
            let pier = SCNBox(width: 44, height: 2.2, length: 18, chamferRadius: 0.4)
            pier.firstMaterial?.diffuse.contents = nsColor("#B8A58B")
            let pierN = SCNNode(geometry: pier); pierN.position = SCNVector3(0, 0.7, 0)
            root.addChildNode(pierN)

            let bodyTex = Self.makeBuildingFacadeTexture(wallColor: plaster, accentColor: neonCol, night: false, timber: false)
            let nightTex = Self.makeBuildingFacadeTexture(wallColor: .black, accentColor: neonCol, night: true, timber: false)
            let bodyMat = makeTrackedWallMat(day: bodyTex, night: nightTex, tileX: 3, tileY: 2)
            let body = SCNBox(width: 24, height: 14, length: 13.5, chamferRadius: 0.3)
            body.materials = [bodyMat]
            let bodyN = SCNNode(geometry: body); bodyN.position = SCNVector3(-4, 8.8, 0)
            root.addChildNode(bodyN)

            // Steep terracotta hip roof
            let roof = SCNPyramid(width: 25.5, height: 7.5, length: 15.0)
            roof.firstMaterial?.diffuse.contents = roofRed
            let roofN = SCNNode(geometry: roof); roofN.position = SCNVector3(-4, 15.8, 0)
            root.addChildNode(roofN)

            // Iconic Baroque Gate Tower with Onion Dome!
            let tower = SCNBox(width: 8.5, height: 25, length: 8.5, chamferRadius: 0.25)
            tower.materials = [bodyMat]
            let towerN = SCNNode(geometry: tower); towerN.position = SCNVector3(9.5, 14.3, 0)
            root.addChildNode(towerN)

            let domeBase = SCNSphere(radius: 4.0)
            domeBase.firstMaterial?.diffuse.contents = copper
            let domeN = SCNNode(geometry: domeBase); domeN.position = SCNVector3(9.5, 29.0, 0)
            root.addChildNode(domeN)
            let spire = SCNCone(topRadius: 0.15, bottomRadius: 2.4, height: 8.5)
            spire.firstMaterial?.diffuse.contents = copper
            let spN = SCNNode(geometry: spire); spN.position = SCNVector3(9.5, 34.5, 0)
            root.addChildNode(spN)

            // Half-timbered Rottmeisterhaus overhanging the river!
            let timberTex = Self.makeBuildingFacadeTexture(wallColor: nsColor("#F2E8D8"), accentColor: neonCol, night: false, timber: true)
            let rottMat = makeTrackedWallMat(day: timberTex, night: nightTex, tileX: 2, tileY: 2)
            let rott = SCNBox(width: 9.5, height: 11.5, length: 12.0, chamferRadius: 0.2)
            rott.materials = [rottMat]
            let rottN = SCNNode(geometry: rott); rottN.position = SCNVector3(18.0, 9.5, 0)
            root.addChildNode(rottN)
            let rRoof = SCNPyramid(width: 10.6, height: 5.8, length: 13.2)
            rRoof.firstMaterial?.diffuse.contents = roofRed
            let rRoofN = SCNNode(geometry: rRoof); rRoofN.position = SCNVector3(18.0, 15.2, 0)
            root.addChildNode(rRoofN)

            addLandmarkSign(to: root, text: "ALTES RATHAUS", color: neonCol, y: 44.0)

        case .dom:
            // BAMBERGER DOM: Monumental sandstone Romanesque nave + FOUR towering spires with green copper needles!
            let wallTex = Self.makeBuildingFacadeTexture(wallColor: sandstone, accentColor: neonCol, night: false, timber: false)
            let nightTex = Self.makeBuildingFacadeTexture(wallColor: .black, accentColor: neonCol, night: true, timber: false)
            let domMat = makeTrackedWallMat(day: wallTex, night: nightTex, tileX: 6, tileY: 3)

            let nave = SCNBox(width: 68, height: 22, length: 24, chamferRadius: 0.35)
            nave.materials = [domMat]
            let naveN = SCNNode(geometry: nave); naveN.position = SCNVector3(0, 11, 0)
            root.addChildNode(naveN)

            let naveRoof = SCNPyramid(width: 70, height: 10, length: 26)
            naveRoof.firstMaterial?.diffuse.contents = slate
            let nrN = SCNNode(geometry: naveRoof); nrN.position = SCNVector3(0, 22, 0)
            root.addChildNode(nrN)

            // Four Iconic Cathedral Towers with Green Copper Spires!
            let spireMat = SCNMaterial(); spireMat.diffuse.contents = copper; spireMat.emission.contents = nsColor("#3FF2FF", alpha: 0.18)
            for ex in [-28.0, 28.0] {
                for ez in [-10.5, 10.5] {
                    let t = SCNBox(width: 8.4, height: 46, length: 8.4, chamferRadius: 0.25)
                    t.materials = [domMat]
                    let tn = SCNNode(geometry: t); tn.position = SCNVector3(CGFloat(ex), 23, CGFloat(ez))
                    root.addChildNode(tn)

                    let sp = SCNCone(topRadius: 0.15, bottomRadius: 5.0, height: 22)
                    sp.radialSegmentCount = 6
                    sp.materials = [spireMat]
                    let spN = SCNNode(geometry: sp); spN.position = SCNVector3(CGFloat(ex), 57, CGFloat(ez))
                    root.addChildNode(spN)
                }
            }
            addLandmarkSign(to: root, text: "BAMBERGER DOM", color: neonCol, y: 70)

        case .venedig:
            // KLEIN-VENEDIG: Row of 6 colorful pastel half-timbered fishermen's houses with river balconies!
            let cols = ["#E89CB0", "#F3E4CE", "#E5B76E", "#8FC9E2", "#E69B84", "#8ED4B5"]
            let nightTex = Self.makeBuildingFacadeTexture(wallColor: .black, accentColor: neonCol, night: true, timber: false)
            for i in 0..<6 {
                let hTex = Self.makeBuildingFacadeTexture(wallColor: nsColor(cols[i]), accentColor: neonCol, night: false, timber: true)
                let hMat = makeTrackedWallMat(day: hTex, night: nightTex, tileX: 2, tileY: 2)
                let hh: CGFloat = 9.5 + CGFloat(i % 2) * 3.5
                let house = SCNBox(width: 9.2, height: hh, length: 9.8, chamferRadius: 0.2)
                house.materials = [hMat]
                let x = CGFloat(-26.0 + Double(i) * 10.4)
                let hn = SCNNode(geometry: house); hn.position = SCNVector3(x, hh * 0.5, 0)
                root.addChildNode(hn)

                let roof = SCNPyramid(width: 10.0, height: 5.2, length: 10.6)
                roof.firstMaterial?.diffuse.contents = i % 3 == 0 ? slate : roofRed
                let rn = SCNNode(geometry: roof); rn.position = SCNVector3(x, hh, 0)
                root.addChildNode(rn)

                let balc = SCNBox(width: 9.4, height: 0.55, length: 2.6, chamferRadius: 0.08)
                balc.firstMaterial?.diffuse.contents = timber
                let bn = SCNNode(geometry: balc); bn.position = SCNVector3(x, 4.8, 5.6)
                root.addChildNode(bn)
            }
            addLandmarkSign(to: root, text: "KLEIN-VENEDIG", color: neonCol, y: 22)

        case .schlenkerla:
            // SCHLENKERLA: Famous dark half-timbered Rauchbier tavern with hanging golden sign!
            let stoneBase = SCNBox(width: 17, height: 5.5, length: 13.5, chamferRadius: 0.2)
            stoneBase.firstMaterial?.diffuse.contents = nsColor("#D6CFC2")
            let sbN = SCNNode(geometry: stoneBase); sbN.position = SCNVector3(0, 2.75, 0)
            root.addChildNode(sbN)

            let timberTex = Self.makeBuildingFacadeTexture(wallColor: nsColor("#F2ECE0"), accentColor: neonCol, night: false, timber: true)
            let nightTex = Self.makeBuildingFacadeTexture(wallColor: .black, accentColor: neonCol, night: true, timber: false)
            let upperMat = makeTrackedWallMat(day: timberTex, night: nightTex, tileX: 3, tileY: 2)
            let upper = SCNBox(width: 17.6, height: 10.5, length: 14.0, chamferRadius: 0.2)
            upper.materials = [upperMat]
            let upN = SCNNode(geometry: upper); upN.position = SCNVector3(0, 10.75, 0)
            root.addChildNode(upN)

            let roof = SCNPyramid(width: 18.8, height: 7.5, length: 15.2)
            roof.firstMaterial?.diffuse.contents = nsColor("#7A3022")
            let rN = SCNNode(geometry: roof); rN.position = SCNVector3(0, 16.0, 0)
            root.addChildNode(rN)

            // Hanging golden Schlenkerla tavern sign!
            let goldSign = SCNBox(width: 2.8, height: 1.9, length: 0.35, chamferRadius: 0.08)
            goldSign.firstMaterial?.diffuse.contents = nsColor("#FFB45E")
            goldSign.firstMaterial?.emission.contents = nsColor("#FFB45E", alpha: 0.75)
            let gsN = SCNNode(geometry: goldSign); gsN.position = SCNVector3(-4, 5.2, 8.8)
            root.addChildNode(gsN)
            addLandmarkSign(to: root, text: "SCHLENKERLA", color: neonCol, y: 26)

        case .rosengarten:
            // ROSENGARTEN: Baroque garden terrace, rose beds, central fountain & copper-domed pavilion!
            let terrace = SCNBox(width: 48, height: 0.7, length: 34, chamferRadius: 0.2)
            terrace.firstMaterial?.diffuse.contents = nsColor("#E0D3B8")
            let tN = SCNNode(geometry: terrace); tN.position = SCNVector3(0, 0.35, 0)
            root.addChildNode(tN)
            let lawn = SCNBox(width: 40, height: 0.3, length: 26, chamferRadius: 0.1)
            lawn.firstMaterial?.diffuse.contents = nsColor("#3CA868")
            let lN = SCNNode(geometry: lawn); lN.position = SCNVector3(0, 0.72, 0)
            root.addChildNode(lN)

            // 8 Rose Beds + Central Fountain
            for i in 0..<8 {
                let a = Double(i) * (.pi / 4.0)
                let bed = SCNCylinder(radius: 2.4, height: 0.9)
                bed.firstMaterial?.diffuse.contents = nsColor(i % 2 == 0 ? "#FF5E9C" : "#FFB45E")
                let bn = SCNNode(geometry: bed); bn.position = SCNVector3(CGFloat(cos(a) * 14.0), 1.0, CGFloat(sin(a) * 9.5))
                root.addChildNode(bn)
            }
            let basin = SCNCylinder(radius: 4.5, height: 1.3)
            basin.firstMaterial?.diffuse.contents = nsColor("#3FF2FF")
            let basN = SCNNode(geometry: basin); basN.position = SCNVector3(0, 1.2, 0)
            root.addChildNode(basN)

            // Copper-domed Baroque Pavilion
            let pav = SCNCylinder(radius: 4.5, height: 6.5)
            pav.firstMaterial?.diffuse.contents = NSColor.white
            let pavN = SCNNode(geometry: pav); pavN.position = SCNVector3(16, 4.0, -9)
            root.addChildNode(pavN)
            let pDome = SCNSphere(radius: 4.6)
            pDome.firstMaterial?.diffuse.contents = copper
            let pdN = SCNNode(geometry: pDome); pdN.position = SCNVector3(16, 7.6, -9)
            root.addChildNode(pdN)
            addLandmarkSign(to: root, text: "ROSENGARTEN", color: neonCol, y: 17)

        case .concordia:
            // WASSERSCHLOSS CONCORDIA: Ochre Baroque river palace with hipped terracotta roof!
            let wallTex = Self.makeBuildingFacadeTexture(wallColor: ochre, accentColor: neonCol, night: false, timber: false)
            let nightTex = Self.makeBuildingFacadeTexture(wallColor: .black, accentColor: neonCol, night: true, timber: false)
            let cMat = makeTrackedWallMat(day: wallTex, night: nightTex, tileX: 4, tileY: 2)

            let deck = SCNBox(width: 34, height: 2.2, length: 22, chamferRadius: 0.2)
            deck.firstMaterial?.diffuse.contents = sandstone
            let dn = SCNNode(geometry: deck); dn.position = SCNVector3(0, 1.1, 0)
            root.addChildNode(dn)

            let body = SCNBox(width: 30, height: 16, length: 16, chamferRadius: 0.25)
            body.materials = [cMat]
            let bn = SCNNode(geometry: body); bn.position = SCNVector3(0, 10.2, 0)
            root.addChildNode(bn)

            let roof = SCNPyramid(width: 32, height: 7.5, length: 18)
            roof.firstMaterial?.diffuse.contents = roofRed
            let rn = SCNNode(geometry: roof); rn.position = SCNVector3(0, 18.2, 0)
            root.addChildNode(rn)
            addLandmarkSign(to: root, text: "CONCORDIA", color: neonCol, y: 29)

        case .neueResidenz:
            // NEUE RESIDENZ: Grand sandstone Baroque palace overlooking Bamberg!
            let wallTex = Self.makeBuildingFacadeTexture(wallColor: plaster, accentColor: neonCol, night: false, timber: false)
            let nightTex = Self.makeBuildingFacadeTexture(wallColor: .black, accentColor: neonCol, night: true, timber: false)
            let rMat = makeTrackedWallMat(day: wallTex, night: nightTex, tileX: 6, tileY: 3)

            let mainWing = SCNBox(width: 68, height: 20, length: 20, chamferRadius: 0.3)
            mainWing.materials = [rMat]
            let mn = SCNNode(geometry: mainWing); mn.position = SCNVector3(0, 10, 0)
            root.addChildNode(mn)
            let roof = SCNPyramid(width: 70, height: 8.5, length: 22)
            roof.firstMaterial?.diffuse.contents = roofRed
            let rn = SCNNode(geometry: roof); rn.position = SCNVector3(0, 20, 0)
            root.addChildNode(rn)
            addLandmarkSign(to: root, text: "NEUE RESIDENZ", color: neonCol, y: 33)

        case .maxplatz:
            // MAXPLATZ: Wide stone market square + Maximiliansbrunnen fountain & golden king pillar!
            let disc = SCNCylinder(radius: 26, height: 0.24)
            disc.radialSegmentCount = 24
            disc.firstMaterial?.diffuse.contents = nsColor("#E2D6C0")
            let dn = SCNNode(geometry: disc); dn.position = SCNVector3(0, 0.12, 0)
            root.addChildNode(dn)

            let basin = SCNCylinder(radius: 6.5, height: 1.4)
            basin.firstMaterial?.diffuse.contents = sandstone
            let bn = SCNNode(geometry: basin); bn.position = SCNVector3(0, 0.8, 0)
            root.addChildNode(bn)
            let water = SCNCylinder(radius: 5.6, height: 0.3)
            water.firstMaterial?.diffuse.contents = nsColor("#3FF2FF")
            water.firstMaterial?.emission.contents = nsColor("#3FF2FF", alpha: 0.4)
            let wn = SCNNode(geometry: water); wn.position = SCNVector3(0, 1.45, 0)
            root.addChildNode(wn)
            let pillar = SCNCylinder(radius: 1.1, height: 8.5)
            pillar.firstMaterial?.diffuse.contents = sandstone
            let pn = SCNNode(geometry: pillar); pn.position = SCNVector3(0, 5.2, 0)
            root.addChildNode(pn)
            let statue = SCNSphere(radius: 1.4)
            statue.firstMaterial?.diffuse.contents = nsColor("#FFB45E")
            statue.firstMaterial?.emission.contents = nsColor("#FFB45E", alpha: 0.35)
            let sn = SCNNode(geometry: statue); sn.position = SCNVector3(0, 10.2, 0)
            root.addChildNode(sn)
            addLandmarkSign(to: root, text: "MAXPLATZ", color: neonCol, y: 16.5)
        }

        scene.rootNode.addChildNode(root)
    }

    private func makeTrackedWallMat(day: NSImage, night: NSImage, tileX: CGFloat, tileY: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = day
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.magnificationFilter = .nearest
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(tileX, tileY, 1)
        m.emission.wrapS = .repeat
        m.emission.wrapT = .repeat
        m.emission.magnificationFilter = .nearest
        m.emission.contentsTransform = m.diffuse.contentsTransform
        buildingWallMaterials.append((m, day, night))
        return m
    }

    private func addLandmarkSign(to parent: SCNNode, text: String, color: NSColor, y: CGFloat) {
        let signTex = Self.makeNeonSignTexture(text: text, color: color)
        let signGeo = SCNPlane(width: 24, height: 4.4)
        let sm = SCNMaterial()
        sm.diffuse.contents = signTex
        sm.emission.contents = signTex
        sm.isDoubleSided = true
        sm.lightingModel = .constant
        signGeo.materials = [sm]
        let sn = SCNNode(geometry: signGeo)
        sn.position = SCNVector3(0, y, 0)
        // Billboard constraint so you can always read Bamberg's iconic landmark names from any street!
        let bc = SCNBillboardConstraint()
        bc.freeAxes = .Y
        sn.constraints = [bc]
        parent.addChildNode(sn)
    }

    private func buildBambergHouse(_ b: BuildingBlock) {
        let s = Self.worldScale
        let bw = CGFloat(b.rect.width) * s
        let bd = CGFloat(b.rect.height) * s
        let bh = CGFloat(b.height) * 0.44 // Authentic 2-to-4 story Franconian Altstadt scale!

        let accent = nsColor(b.neonTrimHex)
        let dayTex = Self.makeBuildingFacadeTexture(wallColor: nsColor(b.wallHex), accentColor: accent, night: false, timber: b.isHalfTimbered)
        let nightTex = Self.makeBuildingFacadeTexture(wallColor: .black, accentColor: accent, night: true, timber: false)
        let wallMat = makeTrackedWallMat(day: dayTex, night: nightTex, tileX: max(1, round(bw / 11)), tileY: max(1, round(bh / 10)))

        let box = SCNBox(width: bw, height: bh, length: bd, chamferRadius: 0.2)
        box.materials = [wallMat]
        let node = SCNNode(geometry: box)
        node.position = SCNVector3(CGFloat(b.rect.midX) * s, bh * 0.5, CGFloat(b.rect.midY) * s)

        // Steep Terracotta / Slate Franconian Pitched Roof!
        let roofH = min(8.5, max(3.6, min(bw, bd) * 0.36))
        let roof = SCNPyramid(width: bw + 0.9, height: roofH, length: bd + 0.9)
        roof.firstMaterial?.diffuse.contents = nsColor(b.roofHex)
        let roofN = SCNNode(geometry: roof)
        roofN.position = SCNVector3(0, bh * 0.5, 0)
        node.addChildNode(roofN)

        // Subtle Cyber-Bamberg neon eaves trim that glows in Neon Night!
        let trimMat = SCNMaterial()
        trimMat.diffuse.contents = accent
        trimMat.emission.contents = accent
        buildingTrimMaterials.append((trimMat, accent))
        let collar = SCNBox(width: bw + 0.4, height: 0.38, length: bd + 0.4, chamferRadius: 0.05)
        collar.materials = [trimMat]
        let cn = SCNNode(geometry: collar); cn.position = SCNVector3(0, bh * 0.5 - 0.2, 0)
        node.addChildNode(cn)

        scene.rootNode.addChildNode(node)
    }

    private func buildBambergTree(_ tree: PalmTree) {
        let s = Self.worldScale
        let root = SCNNode()
        root.position = SCNVector3(CGFloat(tree.pos.x) * s, 0, CGFloat(tree.pos.y) * s)

        let sh = SCNPlane(width: 7.2, height: 7.2)
        sh.firstMaterial?.diffuse.contents = contactShadowTex
        sh.firstMaterial?.writesToDepthBuffer = false
        let shN = SCNNode(geometry: sh); shN.eulerAngles.x = -.pi / 2; shN.position = SCNVector3(1.0, 0.04, 1.0); shN.opacity = 0.50
        root.addChildNode(shN)

        let trunkH: CGFloat = 6.2 + CGFloat(tree.id % 3) * 1.1
        let trunk = SCNCylinder(radius: 0.55, height: trunkH)
        trunk.radialSegmentCount = 6
        trunk.firstMaterial?.diffuse.contents = nsColor("#6E4B32")
        let tn = SCNNode(geometry: trunk); tn.position = SCNVector3(0, trunkH * 0.5, 0)
        root.addChildNode(tn)

        // Lush low-poly Franconian linden/chestnut foliage cluster!
        let crown = SCNNode()
        crown.position = SCNVector3(0, trunkH + 2.4, 0)
        let greenA = nsColor(tree.id % 2 == 0 ? "#2E9A5D" : "#3FB36E")
        let greenB = nsColor("#52C77E")
        let mainLeaf = SCNSphere(radius: 3.4); mainLeaf.segmentCount = 8; mainLeaf.firstMaterial?.diffuse.contents = greenA
        crown.addChildNode(SCNNode(geometry: mainLeaf))
        let topLeaf = SCNSphere(radius: 2.3); topLeaf.segmentCount = 8; topLeaf.firstMaterial?.diffuse.contents = greenB
        let tlN = SCNNode(geometry: topLeaf); tlN.position = SCNVector3(1.1, 1.9, 0.6)
        crown.addChildNode(tlN)

        root.addChildNode(crown)
        treeCrownNodes.append((crown, tree.phase))
        scene.rootNode.addChildNode(root)
    }

    // MARK: - Sky Dome, Clouds, Starfield, River Boats & Neon Arches

    private func buildSkyAndRiverLife() {
        let s = Self.worldScale

        // Neon Street Billboards welcoming you to 1-to-1 Retro 3D Bamberg!
        buildStreetBillboard(at: CityWorld.fromMeters(38.0, -56.0), text: "ATELIER ASTRA · BAMBERG", accentHex: "#3FF2FF", angle: 2.48)
        buildStreetBillboard(at: CityWorld.fromMeters(215.0, -64.0), text: "VICE FM 86.4 · LANGE STRASSE", accentHex: "#FF5E9C", angle: 0.16)

        // Cute low-poly boats bobbing gently on the Regnitz River!
        let boatMeterSpots: [(Double, Double)] = [(-18, -52), (-95, -145), (140, 380), (-210, -295)]
        for (i, (bx, by)) in boatMeterSpots.enumerated() {
            let p = CityWorld.fromMeters(bx, by)
            let bRoot = SCNNode()
            let bz = CGFloat(p.y) * s
            bRoot.position = SCNVector3(CGFloat(p.x) * s, 0.45, bz)
            let hull = SCNBox(width: 2.6, height: 1.1, length: 6.4, chamferRadius: 0.3)
            hull.firstMaterial?.diffuse.contents = NSColor.white
            bRoot.addChildNode(SCNNode(geometry: hull))
            let trim = SCNBox(width: 2.0, height: 0.9, length: 3.0, chamferRadius: 0.2)
            trim.firstMaterial?.diffuse.contents = nsColor(i % 2 == 0 ? "#3FF2FF" : "#FF5E9C")
            let tn = SCNNode(geometry: trim); tn.position = SCNVector3(0, 0.9, 0)
            bRoot.addChildNode(tn)
            scene.rootNode.addChildNode(bRoot)
            riverBoats.append((bRoot, bz, Double(i) * 1.4))
        }

        // Drifting Low-Poly 3D Clouds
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
            let cx = CGFloat(650 + (i * 97) % 860)
            let cy = CGFloat(115 + (i % 4) * 16)
            let cz = CGFloat(650 + (i * 113) % 860)
            cRoot.position = SCNVector3(cx, cy, cz)
            scene.rootNode.addChildNode(cRoot)
            cloudNodes.append((cRoot, CGFloat(1.8 + Double(i % 3) * 0.9)))
        }

        // Neon Night Starfield
        let starMat = SCNMaterial(); starMat.diffuse.contents = NSColor.white; starMat.emission.contents = nsColor("#C4F4FF"); starMat.lightingModel = .constant
        let starGeo = SCNBox(width: 1.3, height: 1.3, length: 1.3, chamferRadius: 0.2)
        starGeo.materials = [starMat]
        for i in 0..<85 {
            let sn = SCNNode(geometry: starGeo)
            let ang = Double(i) * 2.39996
            let rad = 320.0 + Double((i * 41) % 380)
            sn.position = SCNVector3(CGFloat(1040 + cos(ang) * rad), CGFloat(140 + (i % 7) * 18), CGFloat(1040 + sin(ang) * rad))
            starfieldNode.addChildNode(sn)
        }
        starfieldNode.isHidden = true
        scene.rootNode.addChildNode(starfieldNode)
    }

    private func buildStreetBillboard(at pos: Vec2, text: String, accentHex: String, angle: Double) {
        let s = Self.worldScale
        let root = SCNNode()
        root.position = SCNVector3(CGFloat(pos.x) * s, 0, CGFloat(pos.y) * s)
        root.eulerAngles.y = CGFloat(-angle - .pi / 2)

        let span: CGFloat = 22.0
        let postMat = SCNMaterial(); postMat.diffuse.contents = nsColor("#1A2338")
        for side in [-1.0, 1.0] {
            let post = SCNBox(width: 1.0, height: 15.5, length: 1.0, chamferRadius: 0.1)
            post.materials = [postMat]
            let pn = SCNNode(geometry: post); pn.position = SCNVector3(CGFloat(side) * span * 0.5, 7.75, 0)
            root.addChildNode(pn)
        }

        let tex = Self.makeNeonSignTexture(text: text, color: nsColor(accentHex))
        let board = SCNPlane(width: span + 2.0, height: 4.5)
        let bm = SCNMaterial(); bm.diffuse.contents = tex; bm.emission.contents = tex; bm.lightingModel = .constant; bm.isDoubleSided = true
        board.materials = [bm]
        let bn = SCNNode(geometry: board); bn.position = SCNVector3(0, 15.0, 0)
        root.addChildNode(bn)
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
        let mat = SCNMaterial(); mat.diffuse.contents = nsColor("#FFB45E"); mat.emission.contents = nsColor("#FFB45E", alpha: 0.28)
        deck.materials = [mat]
        let deckNode = SCNNode(geometry: deck); deckNode.position = SCNVector3(0, 1.9, 0); deckNode.eulerAngles.z = 0.26
        root.addChildNode(deckNode)

        let railMat = SCNMaterial(); railMat.diffuse.contents = nsColor("#3FF2FF"); railMat.emission.contents = nsColor("#3FF2FF")
        for side in [-1.0, 1.0] {
            let rail = SCNBox(width: rampLen, height: 0.55, length: 0.45, chamferRadius: 0.05)
            rail.materials = [railMat]
            let rn = SCNNode(geometry: rail); rn.position = SCNVector3(0, 2.25, CGFloat(side) * (rampWid * 0.5)); rn.eulerAngles.z = 0.26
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

        let span: CGFloat = 20.0
        for side in [-1.0, 1.0] {
            let post = SCNBox(width: 0.9, height: 11.0, length: 0.9, chamferRadius: 0.1)
            post.materials = [pillarMat]
            let pn = SCNNode(geometry: post); pn.position = SCNVector3(CGFloat(side) * span * 0.5, 5.5, 0)
            root.addChildNode(pn)
        }
        let bar = SCNBox(width: span + 1.0, height: 1.1, length: 1.1, chamferRadius: 0.1)
        bar.materials = [neonMat]
        let bn = SCNNode(geometry: bar); bn.position = SCNVector3(0, 11.0, 0)
        root.addChildNode(bn)

        let strip = SCNPlane(width: span - 1.5, height: 1.4)
        strip.firstMaterial?.diffuse.contents = nsColor("#3FF2FF", alpha: 0.75)
        strip.firstMaterial?.emission.contents = nsColor("#3FF2FF", alpha: 0.85)
        let sn = SCNNode(geometry: strip); sn.eulerAngles.x = -.pi / 2; sn.position = SCNVector3(0, 0.06, 0)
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
        let padNode = SCNNode(geometry: pad); padNode.eulerAngles.x = -.pi / 2; padNode.position = SCNVector3(0, 0.05, 0)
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
        let bc = SCNBillboardConstraint(); bc.freeAxes = .Y; sn.constraints = [bc]
        root.addChildNode(sn)

        scene.rootNode.addChildNode(root)
    }

    private func buildMissionBeaconAndArrow() {
        let cyl = SCNCylinder(radius: 4.5, height: 72)
        cyl.radialSegmentCount = 14
        missionBeaconMat.diffuse.contents = nsColor("#3FF2FF", alpha: 0.24)
        missionBeaconMat.emission.contents = nsColor("#3FF2FF", alpha: 0.58)
        missionBeaconMat.isDoubleSided = true
        missionBeaconMat.writesToDepthBuffer = false
        cyl.materials = [missionBeaconMat]
        missionBeaconNode.geometry = cyl
        missionBeaconNode.isHidden = true
        scene.rootNode.addChildNode(missionBeaconNode)

        guidanceArrowMat.diffuse.contents = nsColor("#3FF2FF")
        guidanceArrowMat.emission.contents = nsColor("#3FF2FF")
        guidanceArrowMat.lightingModel = .constant
        let shaft = SCNBox(width: 2.2, height: 0.45, length: 0.95, chamferRadius: 0.1); shaft.materials = [guidanceArrowMat]
        let shaftN = SCNNode(geometry: shaft); shaftN.position = SCNVector3(-0.8, 0, 0)
        guidanceArrowNode.addChildNode(shaftN)
        let tip = SCNCone(topRadius: 0.05, bottomRadius: 1.25, height: 2.2); tip.radialSegmentCount = 6; tip.materials = [guidanceArrowMat]
        let tipN = SCNNode(geometry: tip); tipN.eulerAngles.z = -.pi / 2; tipN.position = SCNVector3(1.2, 0, 0)
        guidanceArrowNode.addChildNode(tipN)
        guidanceArrowNode.scale = SCNVector3(0.34, 0.34, 0.34)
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
            sph.geometry?.materials = [sm]; sph.isHidden = true
            scene.rootNode.addChildNode(sph)

            let ring = SCNNode(geometry: SCNTorus(ringRadius: 1.0, pipeRadius: 0.16))
            let rm = SCNMaterial(); rm.lightingModel = .constant; rm.writesToDepthBuffer = false
            ring.geometry?.materials = [rm]; ring.isHidden = true
            scene.rootNode.addChildNode(ring)
            explosionPool.append((sph, ring))
        }
        for _ in 0..<140 {
            let n = SCNNode(geometry: SCNBox(width: 0.9, height: 0.9, length: 0.9, chamferRadius: 0.15))
            let pm = SCNMaterial(); pm.lightingModel = .constant
            n.geometry?.materials = [pm]; n.isHidden = true
            scene.rootNode.addChildNode(n)
            particlePool.append(n)
        }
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

    // MARK: - Low-Poly 3D Vehicles, Pickups, Pedestrians & Props

    private func makeVehicleRig(_ v: Vehicle) -> VehicleRig {
        let s = Self.worldScale
        let len = CGFloat(v.kind.length) * s
        let wid = CGFloat(v.kind.width) * s
        let root = SCNNode()
        let chassisPivot = SCNNode()
        root.addChildNode(chassisPivot)

        let shadowPlane = SCNPlane(width: len * 1.24, height: wid * 1.32)
        let shMat = SCNMaterial(); shMat.diffuse.contents = contactShadowTex; shMat.writesToDepthBuffer = false
        shadowPlane.materials = [shMat]
        let shadowNode = SCNNode(geometry: shadowPlane)
        shadowNode.eulerAngles.x = -.pi / 2; shadowNode.position = SCNVector3(0, 0.06, 0); shadowNode.opacity = 0.72
        root.addChildNode(shadowNode)

        let glowPlane = SCNPlane(width: len * 1.45, height: wid * 1.65)
        let ugMat = SCNMaterial()
        let ugTex = Self.makeRadialGlowTexture(color: nsColor("#3FF2FF"))
        ugMat.diffuse.contents = ugTex; ugMat.emission.contents = ugTex; ugMat.lightingModel = .constant; ugMat.writesToDepthBuffer = false
        glowPlane.materials = [ugMat]
        let underglowNode = SCNNode(geometry: glowPlane)
        underglowNode.eulerAngles.x = -.pi / 2; underglowNode.position = SCNVector3(0, 0.08, 0); underglowNode.isHidden = true
        root.addChildNode(underglowNode)

        let paintMat = SCNMaterial()
        paintMat.diffuse.contents = nsColor(v.colorHex)
        paintMat.specular.contents = NSColor.white.withAlphaComponent(0.62)
        paintMat.shininess = 0.75

        let chassisH: CGFloat = v.kind == .swat ? 1.55 : 0.95
        let chassisGeo = SCNBox(width: len, height: chassisH, length: wid, chamferRadius: 0.22)
        chassisGeo.materials = [paintMat]
        let chassisNode = SCNNode(geometry: chassisGeo)
        chassisNode.position = SCNVector3(0, chassisH * 0.5 + 0.42, 0)
        chassisPivot.addChildNode(chassisNode)

        var paintableNodes: [SCNNode] = [chassisNode]

        let chromeMat = SCNMaterial(); chromeMat.diffuse.contents = nsColor("#C8D4E3"); chromeMat.specular.contents = NSColor.white
        for xSide in [-1.0, 1.0] {
            let bumper = SCNBox(width: 0.28, height: 0.28, length: wid * 0.96, chamferRadius: 0.06)
            bumper.materials = [chromeMat]
            let bn = SCNNode(geometry: bumper); bn.position = SCNVector3(CGFloat(xSide) * (len * 0.5 + 0.06), 0.50, 0)
            chassisPivot.addChildNode(bn)
        }
        for zEx in [-wid * 0.24, wid * 0.24] {
            let pipe = SCNCylinder(radius: 0.12, height: 0.48); pipe.materials = [chromeMat]
            let pn = SCNNode(geometry: pipe); pn.eulerAngles.z = .pi / 2; pn.position = SCNVector3(-len * 0.5 - 0.14, 0.40, zEx)
            chassisPivot.addChildNode(pn)
        }

        if v.kind == .cheetah || v.kind == .starlightGT || v.kind == .muscle {
            let stripe = SCNBox(width: len * 0.92, height: 0.06, length: wid * 0.18, chamferRadius: 0.02)
            stripe.firstMaterial?.diffuse.contents = NSColor.white.withAlphaComponent(0.82)
            let sn = SCNNode(geometry: stripe); sn.position = SCNVector3(0, chassisH + 0.44, 0)
            chassisPivot.addChildNode(sn)
        }

        let glassMat = SCNMaterial(); glassMat.diffuse.contents = nsColor("#162438"); glassMat.specular.contents = nsColor("#9BF6FF", alpha: 0.85); glassMat.shininess = 0.9

        if v.kind.isConvertible {
            let tub = SCNBox(width: len * 0.44, height: 0.30, length: wid * 0.78, chamferRadius: 0.08)
            tub.firstMaterial?.diffuse.contents = nsColor("#1A2233")
            let tubN = SCNNode(geometry: tub); tubN.position = SCNVector3(-len * 0.04, chassisH + 0.44, 0)
            chassisPivot.addChildNode(tubN)

            let seatMat = SCNMaterial(); seatMat.diffuse.contents = nsColor("#F7E6D4")
            for sz in [-wid * 0.22, wid * 0.22] {
                let seat = SCNBox(width: len * 0.16, height: 0.62, length: wid * 0.28, chamferRadius: 0.08)
                seat.materials = [seatMat]
                let sn = SCNNode(geometry: seat); sn.position = SCNVector3(-len * 0.14, chassisH + 0.64, sz)
                chassisPivot.addChildNode(sn)
            }
            let wind = SCNBox(width: 0.22, height: 0.78, length: wid * 0.82, chamferRadius: 0.05)
            wind.materials = [glassMat]
            let wn = SCNNode(geometry: wind); wn.position = SCNVector3(len * 0.17, chassisH + 0.72, 0); wn.eulerAngles.z = 0.45
            chassisPivot.addChildNode(wn)

            let drv = SCNBox(width: 0.56, height: 0.62, length: 0.56, chamferRadius: 0.14)
            drv.firstMaterial?.diffuse.contents = nsColor("#FFB45E")
            let dn = SCNNode(geometry: drv); dn.position = SCNVector3(-len * 0.04, chassisH + 0.86, -wid * 0.20)
            chassisPivot.addChildNode(dn)
        } else if v.kind == .swat {
            let box = SCNBox(width: len * 0.74, height: 1.4, length: wid * 0.92, chamferRadius: 0.14)
            box.materials = [paintMat]
            let bn = SCNNode(geometry: box); bn.position = SCNVector3(-len * 0.10, chassisH + 1.05, 0)
            chassisPivot.addChildNode(bn)
            paintableNodes.append(bn)
        } else {
            let cabin = SCNBox(width: len * 0.48, height: 0.85, length: wid * 0.82, chamferRadius: 0.18)
            cabin.materials = [glassMat, glassMat, glassMat, glassMat, paintMat, paintMat]
            let cn = SCNNode(geometry: cabin); cn.position = SCNVector3(-len * 0.03, chassisH + 0.76, 0)
            chassisPivot.addChildNode(cn)
            paintableNodes.append(cn)
        }

        if v.kind == .cheetah || v.kind == .interceptor {
            let wing = SCNBox(width: 0.72, height: 0.18, length: wid * 0.98, chamferRadius: 0.05)
            wing.materials = [paintMat]
            let wn = SCNNode(geometry: wing); wn.position = SCNVector3(-len * 0.44, chassisH + 0.92, 0)
            chassisPivot.addChildNode(wn)
            paintableNodes.append(wn)
        }

        if v.kind == .viceCab {
            let sign = SCNBox(width: 0.8, height: 0.42, length: 1.4, chamferRadius: 0.06)
            sign.firstMaterial?.diffuse.contents = NSColor.white
            sign.firstMaterial?.emission.contents = nsColor("#FFD15C")
            let sn = SCNNode(geometry: sign); sn.position = SCNVector3(0, chassisH + 1.38, 0)
            chassisPivot.addChildNode(sn)
        }

        let wheelMat = SCNMaterial(); wheelMat.diffuse.contents = nsColor("#14171F")
        let rimMat = SCNMaterial(); rimMat.diffuse.contents = nsColor("#DCE6F2")
        func buildWheelNode() -> SCNNode {
            let holder = SCNNode()
            let wheel = SCNCylinder(radius: 0.48, height: 0.36); wheel.radialSegmentCount = 10; wheel.materials = [wheelMat]
            let wn = SCNNode(geometry: wheel); wn.eulerAngles.x = .pi / 2; holder.addChildNode(wn)
            let rim = SCNCylinder(radius: 0.26, height: 0.40); rim.radialSegmentCount = 8; rim.materials = [rimMat]
            let rn = SCNNode(geometry: rim); rn.eulerAngles.x = .pi / 2; holder.addChildNode(rn)
            return holder
        }

        let rearL = buildWheelNode(); rearL.position = SCNVector3(-len * 0.30, 0.48, -wid * 0.48); root.addChildNode(rearL)
        let rearR = buildWheelNode(); rearR.position = SCNVector3(-len * 0.30, 0.48, wid * 0.48); root.addChildNode(rearR)
        let frontL = buildWheelNode(); frontL.position = SCNVector3(len * 0.30, 0.48, -wid * 0.48); root.addChildNode(frontL)
        let frontR = buildWheelNode(); frontR.position = SCNVector3(len * 0.30, 0.48, wid * 0.48); root.addChildNode(frontR)

        let hlMat = SCNMaterial(); hlMat.diffuse.contents = nsColor("#FFF9D6"); hlMat.emission.contents = nsColor("#FFF9D6")
        let tlMat = SCNMaterial(); tlMat.diffuse.contents = nsColor("#FF3B5C"); tlMat.emission.contents = nsColor("#FF3B5C")
        for sz in [-wid * 0.32, wid * 0.32] {
            let hl = SCNNode(geometry: SCNBox(width: 0.18, height: 0.34, length: 0.62, chamferRadius: 0.04))
            hl.geometry?.materials = [hlMat]; hl.position = SCNVector3(len * 0.50, chassisH * 0.5 + 0.42, sz)
            chassisPivot.addChildNode(hl)

            let tl = SCNNode(geometry: SCNBox(width: 0.18, height: 0.32, length: 0.62, chamferRadius: 0.04))
            tl.geometry?.materials = [tlMat]; tl.position = SCNVector3(-len * 0.50, chassisH * 0.5 + 0.42, sz)
            chassisPivot.addChildNode(tl)
        }

        let headlightNode = SCNNode()
        let beamMat = SCNMaterial(); beamMat.diffuse.contents = nsColor("#FFF8D2", alpha: 0.22); beamMat.emission.contents = nsColor("#FFF8D2", alpha: 0.26); beamMat.writesToDepthBuffer = false; beamMat.isDoubleSided = true
        for sz in [-wid * 0.28, wid * 0.28] {
            let beam = SCNCone(topRadius: 0.25, bottomRadius: 2.6, height: 18); beam.radialSegmentCount = 10; beam.materials = [beamMat]
            let bn = SCNNode(geometry: beam); bn.eulerAngles.z = .pi / 2; bn.position = SCNVector3(len * 0.5 + 9, 0.72, sz)
            headlightNode.addChildNode(bn)
        }
        headlightNode.isHidden = true
        chassisPivot.addChildNode(headlightNode)

        let nitroNode = SCNNode()
        let flameMat = SCNMaterial(); flameMat.diffuse.contents = nsColor("#3FF2FF"); flameMat.emission.contents = nsColor("#3FF2FF"); flameMat.lightingModel = .constant
        for sz in [-wid * 0.24, wid * 0.24] {
            let cone = SCNCone(topRadius: 0.04, bottomRadius: 0.42, height: 3.0); cone.radialSegmentCount = 8; cone.materials = [flameMat]
            let fn = SCNNode(geometry: cone); fn.eulerAngles.z = .pi / 2; fn.position = SCNVector3(-len * 0.5 - 1.5, 0.60, sz)
            nitroNode.addChildNode(fn)
        }
        nitroNode.isHidden = true
        chassisPivot.addChildNode(nitroNode)

        var sirenL: SCNNode?
        var sirenR: SCNNode?
        if v.kind.isLawEnforcement {
            let barY: CGFloat = v.kind == .swat ? (chassisH + 1.92) : (chassisH + 1.32)
            let barX: CGFloat = v.kind == .swat ? (len * 0.18) : 0
            let sl = SCNNode(geometry: SCNBox(width: 0.62, height: 0.36, length: wid * 0.34, chamferRadius: 0.08)); sl.position = SCNVector3(barX, barY, -wid * 0.20)
            let sr = SCNNode(geometry: SCNBox(width: 0.62, height: 0.36, length: wid * 0.34, chamferRadius: 0.08)); sr.position = SCNVector3(barX, barY, wid * 0.20)
            chassisPivot.addChildNode(sl); chassisPivot.addChildNode(sr)
            sirenL = sl; sirenR = sr
        }

        let fireGeo = SCNSphere(radius: 1.8)
        let fMat = SCNMaterial(); fMat.diffuse.contents = nsColor("#FFB45E", alpha: 0.85); fMat.emission.contents = nsColor("#FF5A64"); fMat.lightingModel = .constant
        fireGeo.materials = [fMat]
        let fireNode = SCNNode(geometry: fireGeo); fireNode.position = SCNVector3(len * 0.28, chassisH + 1.2, 0); fireNode.isHidden = true
        chassisPivot.addChildNode(fireNode)

        scene.rootNode.addChildNode(root)
        return VehicleRig(
            root: root, chassisPivot: chassisPivot, shadowNode: shadowNode, underglowNode: underglowNode,
            bodyNodes: paintableNodes, frontWheelL: frontL, frontWheelR: frontR, tailLightMat: tlMat,
            headlightNode: headlightNode, nitroNode: nitroNode, sirenLeft: sirenL, sirenRight: sirenR,
            fireNode: fireNode, lastColorHex: v.colorHex
        )
    }

    private func makePickupNode(_ p: StreetPickup) -> SCNNode {
        let root = SCNNode()
        let col = nsColor(p.accentHex)
        let mat = SCNMaterial(); mat.diffuse.contents = col; mat.emission.contents = col; mat.lightingModel = .constant

        switch p.kind {
        case .cash:
            let stack = SCNBox(width: 2.6, height: 1.2, length: 1.5, chamferRadius: 0.15); stack.materials = [mat]
            root.addChildNode(SCNNode(geometry: stack))
        case .nitro:
            let cyl = SCNCylinder(radius: 0.85, height: 2.6); cyl.radialSegmentCount = 10; cyl.materials = [mat]
            let n = SCNNode(geometry: cyl); n.eulerAngles.z = 0.28; root.addChildNode(n)
        case .repair:
            let b1 = SCNBox(width: 2.4, height: 0.8, length: 0.8, chamferRadius: 0.1); b1.materials = [mat]
            let b2 = SCNBox(width: 0.8, height: 2.4, length: 0.8, chamferRadius: 0.1); b2.materials = [mat]
            root.addChildNode(SCNNode(geometry: b1)); root.addChildNode(SCNNode(geometry: b2))
        case .astraTrophy:
            let p1 = SCNPyramid(width: 2.2, height: 2.2, length: 2.2); p1.materials = [mat]
            let p2 = SCNPyramid(width: 2.2, height: 2.2, length: 2.2); p2.materials = [mat]
            let n1 = SCNNode(geometry: p1)
            let n2 = SCNNode(geometry: p2); n2.eulerAngles.z = .pi
            root.addChildNode(n1); root.addChildNode(n2)
        }

        let ring = SCNTorus(ringRadius: 2.4, pipeRadius: 0.14)
        let rMat = SCNMaterial(); rMat.diffuse.contents = col.withAlphaComponent(0.6); rMat.emission.contents = col; rMat.lightingModel = .constant
        ring.materials = [rMat]
        let rn = SCNNode(geometry: ring); rn.position = SCNVector3(0, -1.6, 0)
        root.addChildNode(rn)
        scene.rootNode.addChildNode(root)
        return root
    }

    private func makePedRig(shirtHex: String, hairHex: String, isPlayer: Bool) -> (root: SCNNode, leftLeg: SCNNode, rightLeg: SCNNode, weaponBar: SCNNode) {
        let root = SCNNode()
        let scale: CGFloat = isPlayer ? 0.78 : 0.68

        let sh = SCNPlane(width: 2.6 * scale, height: 2.6 * scale)
        sh.firstMaterial?.diffuse.contents = contactShadowTex; sh.firstMaterial?.writesToDepthBuffer = false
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
        let legGeo = SCNBox(width: 0.65 * scale, height: 1.45 * scale, length: 0.65 * scale, chamferRadius: 0.1); legGeo.materials = [legMat]
        let leftLeg = SCNNode(geometry: legGeo); leftLeg.position = SCNVector3(0, 0.75 * scale, -0.45 * scale)
        let rightLeg = SCNNode(geometry: legGeo); rightLeg.position = SCNVector3(0, 0.75 * scale, 0.45 * scale)
        root.addChildNode(leftLeg); root.addChildNode(rightLeg)

        let weaponGeo = SCNBox(width: 2.2 * scale, height: 0.4 * scale, length: 0.4 * scale, chamferRadius: 0.08)
        weaponGeo.firstMaterial?.diffuse.contents = nsColor("#3FF2FF"); weaponGeo.firstMaterial?.emission.contents = nsColor("#3FF2FF")
        let weaponBar = SCNNode(geometry: weaponGeo); weaponBar.position = SCNVector3(1.3 * scale, 2.3 * scale, 0.55 * scale); weaponBar.isHidden = !isPlayer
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

    // MARK: - Sunny Bavarian Day / Golden Franconian Sunset / Neon Night

    func applyTimeOfDay(_ tod: TimeOfDay, force: Bool = false) {
        guard force || currentTimeOfDay != tod else { return }
        currentTimeOfDay = tod

        let isNight = tod == .neonNight
        let isSunset = tod == .sunset
        let lightsOn = isNight || isSunset

        switch tod {
        case .sunny:
            scene.background.contents = Self.makeSkyGradientTexture(top: nsColor("#1E8FE0"), mid: nsColor("#6CCFF7"), bottom: nsColor("#D8F5FF"))
            scene.fogColor = nsColor("#A4E6FA")
            scene.fogStartDistance = 260
            scene.fogEndDistance = 760
            sunLightNode.light?.color = nsColor("#FFF8E6")
            sunLightNode.light?.intensity = 1350
            sunLightNode.eulerAngles = SCNVector3(-0.78, 0.52, 0)
            ambientLightNode.light?.color = nsColor("#DFF2FF")
            ambientLightNode.light?.intensity = 580
            outrunSunNode.opacity = 0.68
            starfieldNode.isHidden = true
            for cm in cloudMaterials { cm.diffuse.contents = NSColor.white.withAlphaComponent(0.88) }

        case .sunset:
            scene.background.contents = Self.makeSkyGradientTexture(top: nsColor("#27164D"), mid: nsColor("#D94E88"), bottom: nsColor("#FFB45E"))
            scene.fogColor = nsColor("#D46B82")
            scene.fogStartDistance = 210
            scene.fogEndDistance = 640
            sunLightNode.light?.color = nsColor("#FFB070")
            sunLightNode.light?.intensity = 1080
            sunLightNode.eulerAngles = SCNVector3(-0.36, 1.35, 0)
            ambientLightNode.light?.color = nsColor("#995880")
            ambientLightNode.light?.intensity = 440
            outrunSunNode.opacity = 1.0
            starfieldNode.isHidden = true
            for cm in cloudMaterials { cm.diffuse.contents = nsColor("#FF99B8", alpha: 0.78) }

        case .neonNight:
            scene.background.contents = Self.makeSkyGradientTexture(top: nsColor("#040814"), mid: nsColor("#0E1230"), bottom: nsColor("#26133D"))
            scene.fogColor = nsColor("#0B0F26")
            scene.fogStartDistance = 185
            scene.fogEndDistance = 600
            sunLightNode.light?.color = nsColor("#5C78C4")
            sunLightNode.light?.intensity = 380
            sunLightNode.eulerAngles = SCNVector3(-0.62, 0.8, 0)
            ambientLightNode.light?.color = nsColor("#2E3B6B")
            ambientLightNode.light?.intensity = 310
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
            trimMat.emission.intensity = isNight ? 1.25 : (isSunset ? 0.55 : 0.0)
        }
        for glow in lampGlowNodes {
            glow.isHidden = !lightsOn
            glow.opacity = isNight ? 0.72 : 0.35
        }
    }

    // MARK: - 60fps Sync

    func sync(engine: ViceGameEngine) {
        applyTimeOfDay(engine.timeOfDay)
        let lightsOn = engine.timeOfDay != .sunny

        // Animate Regnitz river flow, tree breeze, drifting clouds & bobbing river boats
        riverMaterial.diffuse.contentsTransform = SCNMatrix4Mult(
            SCNMatrix4MakeScale(8, 8, 1),
            SCNMatrix4MakeTranslation(CGFloat(sin(engine.worldTime * 0.8) * 0.2), CGFloat(engine.worldTime * 0.16), 0)
        )
        for (crown, phase) in treeCrownNodes {
            crown.eulerAngles.z = CGFloat(sin(engine.worldTime * 1.3 + phase) * 0.05)
        }
        for (cloud, speed) in cloudNodes {
            var x = cloud.position.x + speed * 0.03
            if x > 1650 { x = 520 }
            cloud.position.x = x
        }
        for (boat, baseZ, phase) in riverBoats {
            boat.position.y = CGFloat(0.45 + sin(engine.worldTime * 1.8 + phase) * 0.18)
            boat.position.z = baseZ + CGFloat(sin(engine.worldTime * 0.35 + phase) * 4.5)
        }

        // Sync Vehicles
        var activeVehicleIDs = Set<UUID>()
        for v in engine.vehicles {
            activeVehicleIDs.insert(v.id)
            var rig: VehicleRig
            if let existing = vehicleRigs[v.id] { rig = existing } else { rig = makeVehicleRig(v) }

            if rig.lastColorHex != v.colorHex {
                let col = nsColor(v.colorHex)
                for bn in rig.bodyNodes { bn.geometry?.firstMaterial?.diffuse.contents = col }
                rig.lastColorHex = v.colorHex
            }

            let h3D = CGFloat(v.heightZ) * Self.worldScale
            rig.root.position = pos3D(v.pos, y: v.heightZ)
            rig.root.eulerAngles.y = CGFloat(-v.angle)
            rig.shadowNode.position.y = -h3D + 0.06
            rig.shadowNode.opacity = max(0.15, 0.72 - h3D * 0.04)

            rig.underglowNode.isHidden = !(v.isPlayerOwned && lightsOn && !v.isWrecked)
            rig.underglowNode.position.y = -h3D + 0.08

            let roll = CGFloat(v.steerVisual) * (v.drifting ? 0.14 : 0.075) * min(1.0, CGFloat(abs(v.speed)) / 180.0)
            let pitch: CGFloat
            if v.heightZ > 1.0 { pitch = CGFloat(max(-0.35, min(0.42, v.velZ * 0.0022))) }
            else if v.nitroActive { pitch = 0.055 }
            else if v.braking && abs(v.speed) > 40 { pitch = -0.045 }
            else { pitch = 0 }
            rig.chassisPivot.eulerAngles.x = roll
            rig.chassisPivot.eulerAngles.z = pitch

            let wheelTurn = CGFloat(-v.steerVisual) * 0.42
            rig.frontWheelL.eulerAngles.y = wheelTurn
            rig.frontWheelR.eulerAngles.y = wheelTurn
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
                let redCol = nsColor("#FF3B5C"), blueCol = nsColor("#2B9BFF")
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

        // Sync Pedestrians
        var activePeds = Set<UUID>()
        for p in engine.pedestrians {
            activePeds.insert(p.id)
            let rig: (root: SCNNode, leftLeg: SCNNode, rightLeg: SCNNode)
            if let existing = pedNodes[p.id] { rig = existing } else {
                let c = makePedRig(shirtHex: p.shirtHex, hairHex: p.hairHex, isPlayer: false)
                rig = (c.root, c.leftLeg, c.rightLeg); pedNodes[p.id] = rig
            }
            rig.root.position = pos3D(p.pos)
            rig.root.eulerAngles.y = CGFloat(-p.angle)
            let swing = CGFloat(sin(p.stridePhase) * 0.45)
            rig.leftLeg.eulerAngles.z = swing; rig.rightLeg.eulerAngles.z = -swing
        }
        for (id, rig) in pedNodes where !activePeds.contains(id) {
            rig.root.removeFromParentNode(); pedNodes.removeValue(forKey: id)
        }

        // Sync On-Foot Player
        if engine.player.vehicleID == nil && engine.screenState == .playing {
            if playerFootRig == nil { playerFootRig = makePedRig(shirtHex: "#3FF2FF", hairHex: "#FFB45E", isPlayer: true) }
            if let pr = playerFootRig {
                pr.root.isHidden = false
                pr.root.position = pos3D(engine.player.pos)
                pr.root.eulerAngles.y = CGFloat(-engine.player.angle)
                let swing = CGFloat(sin(engine.player.stridePhase) * 0.5)
                pr.leftLeg.eulerAngles.z = swing; pr.rightLeg.eulerAngles.z = -swing
                pr.weaponBar.geometry?.firstMaterial?.diffuse.contents = nsColor(engine.player.weapon.accentHex)
                pr.weaponBar.geometry?.firstMaterial?.emission.contents = nsColor(engine.player.weapon.accentHex)
            }
        } else {
            playerFootRig?.root.isHidden = true
        }

        // Sync Street Props
        for prop in engine.streetProps {
            let entry: (root: SCNNode, glow: SCNNode?)
            if let existing = propNodes[prop.id] { entry = existing } else { entry = makePropNode(prop); propNodes[prop.id] = entry }
            entry.root.position = pos3D(prop.pos)
            if !prop.intact {
                if prop.kind == .neonCrate { entry.root.isHidden = true }
                else {
                    entry.root.isHidden = false
                    entry.root.eulerAngles = SCNVector3(CGFloat.pi * 0.45, CGFloat(prop.angle), 0.35)
                    entry.glow?.isHidden = true
                }
            } else {
                entry.root.isHidden = false
                entry.root.eulerAngles = SCNVector3(0, 0, 0)
            }
        }

        // Sync Pickups
        for pk in engine.pickups {
            let node: SCNNode
            if let existing = pickupNodes[pk.id] { node = existing } else { node = makePickupNode(pk); pickupNodes[pk.id] = node }
            let visible = !pk.collectedForever && pk.respawnTimer <= 0
            node.isHidden = !visible
            if visible {
                let bob = 10.0 + sin(engine.worldTime * 3.2 + Double(pk.id)) * 2.5
                node.position = pos3D(pk.pos, y: bob)
                node.eulerAngles.y = CGFloat(engine.worldTime * 2.2 + Double(pk.id))
            }
        }

        // Sync Mission Pillar & Floating 3D Guidance Arrow
        if let m = engine.activeMission, engine.screenState == .playing {
            missionBeaconNode.isHidden = false
            missionBeaconNode.position = pos3D(m.targetPos, y: 170)
            let col = nsColor(m.stage == 1 ? "#FFB45E" : "#3FF2FF")
            missionBeaconMat.diffuse.contents = col.withAlphaComponent(0.22)
            missionBeaconMat.emission.contents = col.withAlphaComponent(0.55)
            let pulse = CGFloat(0.88 + 0.16 * sin(engine.worldTime * 5.0))
            missionBeaconNode.scale = SCNVector3(pulse, 1, pulse)

            let showArrow = engine.cameraMode != .hood3D
            guidanceArrowNode.isHidden = !showArrow
            if showArrow {
                let toTarget = m.targetPos - engine.player.pos
                let targetAng = atan2(toTarget.y, toTarget.x)
                let hoverY = Double(engine.currentVehicle?.heightZ ?? 0) + 23.0 + sin(engine.worldTime * 4.5) * 1.0
                guidanceArrowNode.position = pos3D(engine.player.pos, y: hoverY)
                guidanceArrowNode.eulerAngles.y = CGFloat(-targetAng)
                guidanceArrowMat.diffuse.contents = col
                guidanceArrowMat.emission.contents = col
            }
        } else {
            missionBeaconNode.isHidden = true
            guidanceArrowNode.isHidden = true
        }

        // Sync 3D Asphalt Skid Marks
        let skidArr = Array(engine.skidMarks.suffix(skidPool.count))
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

        // Sync Chopper
        chopperRoot.isHidden = !engine.chopper.active
        if engine.chopper.active {
            chopperRoot.position = pos3D(engine.chopper.pos, y: 210)
            chopperRoot.eulerAngles.y = CGFloat(-engine.chopper.angle)
            chopperRotor.eulerAngles.y = CGFloat(engine.chopper.rotorAngle)
            chopperBeam.opacity = lightsOn ? 0.95 : 0.45
        }

        // Sync Projectiles, Explosions & Particles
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
            } else { node.isHidden = true }
        }
        for (i, pair) in explosionPool.enumerated() {
            if i < engine.explosions.count {
                let ex = engine.explosions[i]
                let alpha = CGFloat(max(0, ex.life / max(0.01, ex.maxLife)))
                let r = CGFloat(ex.radius) * Self.worldScale
                let col = nsColor(ex.colorHex)
                pair.sphere.isHidden = false; pair.sphere.position = pos3D(ex.pos, y: 12); pair.sphere.scale = SCNVector3(r * 0.65, r * 0.55, r * 0.65); pair.sphere.opacity = alpha * 0.72
                pair.sphere.geometry?.firstMaterial?.diffuse.contents = col; pair.sphere.geometry?.firstMaterial?.emission.contents = col
                pair.ring.isHidden = false; pair.ring.position = pos3D(ex.pos, y: 3); pair.ring.scale = SCNVector3(r, 1.0, r); pair.ring.opacity = alpha * 0.90
                pair.ring.geometry?.firstMaterial?.diffuse.contents = col; pair.ring.geometry?.firstMaterial?.emission.contents = col
            } else { pair.sphere.isHidden = true; pair.ring.isHidden = true }
        }
        let count = min(particlePool.count, engine.particles.count)
        for i in 0..<particlePool.count {
            let node = particlePool[i]
            if i < count {
                let pt = engine.particles[i]
                let alpha = CGFloat(max(0, pt.life / max(0.01, pt.maxLife)))
                let sz = CGFloat(pt.size) * 0.068
                node.isHidden = false
                let liftY = (1.0 - Double(alpha)) * 4.2 + 2.2
                node.position = pos3D(pt.pos, y: liftY)
                node.scale = SCNVector3(sz, sz, sz)
                node.opacity = alpha * 0.85
                let col = nsColor(pt.colorHex)
                node.geometry?.firstMaterial?.diffuse.contents = col
                node.geometry?.firstMaterial?.emission.contents = col
            } else { node.isHidden = true }
        }

        // Update Street-Level 3D Camera & Outrun Sun behind Bamberger Dom!
        update3DCamera(engine: engine)
        let sunY: CGFloat = switch engine.timeOfDay {
        case .sunny: 130
        case .sunset: 74
        case .neonNight: 62
        }
        // Anchor Outrun Sun along the southwestern Domberg skyline!
        outrunSunNode.position = SCNVector3(cameraNode.position.x - 320, sunY, cameraNode.position.z + 210)
        outrunSunNode.look(at: cameraNode.position)
    }

    private func update3DCamera(engine: ViceGameEngine) {
        let s = Self.worldScale
        let shakeX = engine.screenShake > 0.1 ? CGFloat(Double.random(in: -engine.screenShake...engine.screenShake)) * 0.08 : 0
        let shakeY = engine.screenShake > 0.1 ? CGFloat(Double.random(in: -engine.screenShake...engine.screenShake)) * 0.08 : 0

        if engine.screenState == .title {
            // Sweeping open Regnitz riverfront vista from Am Kranen / Untere Brücke framing Altes Rathaus & Bamberger Dom!
            let sway = sin(engine.worldTime * 0.25) * 18.0
            let camPt = CityWorld.fromMeters(12.0 + sway * 0.4, -76.0 - sway * 0.2)
            let lookPt = CityWorld.fromMeters(-30.0, 12.0)
            cameraNode.position = SCNVector3(CGFloat(camPt.x) * s, 21.0, CGFloat(camPt.y) * s)
            cameraNode.look(at: SCNVector3(CGFloat(lookPt.x) * s, 11.5, CGFloat(lookPt.y) * s))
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
            let dist: CGFloat = (engine.player.vehicleID != nil ? 11.4 : 8.2) + nitroBoost * 2.2
            let height: CGFloat = (engine.player.vehicleID != nil ? 4.0 : 3.2) + targetHeight * 0.55
            cameraNode.position = SCNVector3(px - fwdX * dist + shakeX, height + shakeY, pz - fwdZ * dist)
            cameraNode.look(at: SCNVector3(px + fwdX * 24.0, 2.2 + targetHeight * 0.65, pz + fwdZ * 24.0))
            cameraNode.camera?.fieldOfView = 64 + nitroBoost * 8.0

        case .hood3D:
            let fwdOff: CGFloat = engine.player.vehicleID != nil ? 1.2 : 0.6
            let eyeY: CGFloat = (engine.player.vehicleID != nil ? 2.2 : 2.6) + targetHeight
            let carFwdX = CGFloat(cos(engine.player.angle))
            let carFwdZ = CGFloat(sin(engine.player.angle))
            cameraNode.position = SCNVector3(px + carFwdX * fwdOff + shakeX * 0.4, eyeY + shakeY * 0.4, pz + carFwdZ * fwdOff)
            cameraNode.look(at: SCNVector3(px + carFwdX * 48.0, eyeY - 0.3, pz + carFwdZ * 48.0))
            cameraNode.camera?.fieldOfView = 72 + nitroBoost * 9.0

        case .wideChase3D:
            let dist: CGFloat = 17.5 + nitroBoost * 3.0
            let height: CGFloat = 6.2 + targetHeight * 0.55
            cameraNode.position = SCNVector3(px - fwdX * dist + shakeX, height + shakeY, pz - fwdZ * dist)
            cameraNode.look(at: SCNVector3(px + fwdX * 24.0, 2.4 + targetHeight * 0.65, pz + fwdZ * 24.0))
            cameraNode.camera?.fieldOfView = 62 + nitroBoost * 7.0
        }
    }

    // MARK: - Procedural Retro Pixel-Art Texture Generators

    private static func makeContactShadowTexture() -> NSImage {
        let sz = NSSize(width: 64, height: 64)
        let img = NSImage(size: sz)
        img.lockFocus()
        NSColor.clear.setFill(); NSRect(origin: .zero, size: sz).fill()
        if let grad = NSGradient(starting: NSColor.black.withAlphaComponent(0.90), ending: NSColor.black.withAlphaComponent(0.0)) {
            grad.draw(fromCenter: NSPoint(x: 32, y: 32), radius: 8, toCenter: NSPoint(x: 32, y: 32), radius: 30, options: [])
        }
        img.unlockFocus()
        return img
    }

    private static func makeBambergStreetTexture() -> NSImage {
        let sz = NSSize(width: 64, height: 64)
        let img = NSImage(size: sz)
        img.lockFocus()
        NSColor(srgbRed: 0.21, green: 0.23, blue: 0.28, alpha: 1).setFill()
        NSRect(origin: .zero, size: sz).fill()
        // Subtle historic cobblestone grid + warm stone curbs
        NSColor(srgbRed: 0.28, green: 0.30, blue: 0.35, alpha: 0.55).setFill()
        for y in stride(from: 6.0, to: 58.0, by: 10.0) {
            NSRect(x: 0, y: y, width: 64, height: 1.5).fill()
        }
        NSColor(srgbRed: 0.82, green: 0.77, blue: 0.68, alpha: 0.55).setFill()
        NSRect(x: 0, y: 0, width: 64, height: 3).fill()
        NSRect(x: 0, y: 61, width: 64, height: 3).fill()
        NSColor(srgbRed: 1.0, green: 0.82, blue: 0.36, alpha: 0.65).setFill()
        NSRect(x: 14, y: 30.5, width: 28, height: 3).fill()
        img.unlockFocus()
        return img
    }

    private static func makeGridTileTexture(base: NSColor, line: NSColor) -> NSImage {
        let sz = NSSize(width: 32, height: 32)
        let img = NSImage(size: sz)
        img.lockFocus()
        base.setFill(); NSRect(origin: .zero, size: sz).fill()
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
        NSColor(srgbRed: 0.12, green: 0.58, blue: 0.72, alpha: 1).setFill()
        NSRect(origin: .zero, size: sz).fill()
        NSColor(srgbRed: 0.32, green: 0.88, blue: 0.98, alpha: 0.40).setFill()
        NSRect(x: 6, y: 14, width: 26, height: 3).fill()
        NSRect(x: 34, y: 42, width: 24, height: 3).fill()
        NSColor(srgbRed: 0.06, green: 0.36, blue: 0.50, alpha: 0.42).setFill()
        NSRect(x: 18, y: 28, width: 30, height: 4).fill()
        img.unlockFocus()
        return img
    }

    private static func makeBuildingFacadeTexture(wallColor: NSColor, accentColor: NSColor, night: Bool, timber: Bool) -> NSImage {
        let sz = NSSize(width: 64, height: 64)
        let img = NSImage(size: sz)
        img.lockFocus()
        wallColor.setFill(); NSRect(origin: .zero, size: sz).fill()

        if timber && !night {
            // Franconian Fachwerk half-timbered wood beams!
            NSColor(srgbRed: 0.28, green: 0.18, blue: 0.11, alpha: 0.92).setFill()
            for r in 0...4 { NSRect(x: 0, y: CGFloat(r) * 16, width: 64, height: 2.5).fill() }
            for c in 0...4 { NSRect(x: CGFloat(c) * 16, y: 0, width: 2.5, height: 64).fill() }
        }

        for row in 0..<4 {
            let y = CGFloat(row) * 16 + 4
            for col in 0..<4 {
                let x = CGFloat(col) * 16 + 4
                let lit = ((row * 7 + col * 11) % 3) != 0
                if night {
                    if lit {
                        let winCol = ((row + col) % 4 == 0) ? accentColor : NSColor(srgbRed: 1.0, green: 0.82, blue: 0.46, alpha: 0.92)
                        winCol.setFill()
                        NSRect(x: x, y: y, width: 8, height: 8).fill()
                    }
                } else {
                    NSColor(srgbRed: 0.16, green: 0.22, blue: 0.30, alpha: 0.78).setFill()
                    NSRect(x: x, y: y, width: 8, height: 8).fill()
                    NSColor(srgbRed: 0.65, green: 0.88, blue: 0.96, alpha: 0.36).setFill()
                    NSRect(x: x + 1, y: y + 4, width: 6, height: 3).fill()
                }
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
        NSColor.clear.setFill(); NSRect(origin: .zero, size: sz).fill()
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
        color.setStroke(); bg.lineWidth = 4; bg.stroke()
        let style = NSMutableParagraphStyle(); style.alignment = .center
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
        NSColor.clear.setFill(); NSRect(origin: .zero, size: sz).fill()
        if let grad = NSGradient(starting: color.withAlphaComponent(0.75), ending: color.withAlphaComponent(0.0)) {
            grad.draw(fromCenter: NSPoint(x: 32, y: 32), radius: 2, toCenter: NSPoint(x: 32, y: 32), radius: 30, options: [])
        }
        img.unlockFocus()
        return img
    }
}
