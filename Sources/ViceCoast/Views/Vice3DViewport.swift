import AppKit
import Metal
import SceneKit
import SwiftUI

/// Live 60fps Metal-backed Retro 3D SceneKit Viewport for Vice Coast
struct Vice3DViewport: NSViewRepresentable {
    let engine: ViceGameEngine

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: nil)
        view.scene = context.coordinator.controller.scene
        view.pointOfView = context.coordinator.controller.cameraNode
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling2X
        view.rendersContinuously = false
        view.isPlaying = false
        view.backgroundColor = NSColor(srgbRed: 0.04, green: 0.07, blue: 0.14, alpha: 1)
        context.coordinator.controller.sync(engine: engine)
        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        let _ = engine.frameTick
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        SCNTransaction.animationDuration = 0
        context.coordinator.controller.sync(engine: engine)
        SCNTransaction.commit()
        nsView.needsDisplay = true
    }

    @MainActor
    final class Coordinator {
        let controller = Vice3DSceneController()
    }
}

extension Vice3DSceneController {
    /// Renders a crisp 2× Retina Metal 3D snapshot of the current engine state for headless verification.
    func renderRetinaSnapshot(engine: ViceGameEngine, size: CGSize) -> NSImage {
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        SCNTransaction.animationDuration = 0
        sync(engine: engine)
        SCNTransaction.commit()

        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = scene
        renderer.pointOfView = cameraNode
        renderer.autoenablesDefaultLighting = false
        let pixelSize = CGSize(width: size.width * 2.0, height: size.height * 2.0)
        return renderer.snapshot(atTime: engine.worldTime, with: pixelSize, antialiasingMode: .multisampling4X)
    }
}
