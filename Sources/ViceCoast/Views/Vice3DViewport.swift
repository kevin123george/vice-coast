import AppKit
import Metal
import SceneKit
import SwiftUI

/// Live 60fps Metal-backed Retro 3D SceneKit Viewport for Vice Coast
/// Driven directly by ViceGameEngine's 60Hz loop (never throttled or frozen by SwiftUI view diffing!).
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
        view.preferredFramesPerSecond = 60
        view.isPlaying = true
        view.rendersContinuously = true
        view.backgroundColor = NSColor(srgbRed: 0.04, green: 0.07, blue: 0.14, alpha: 1)

        let controller = context.coordinator.controller
        controller.sync(engine: engine)
        engine.onFrameStepped = { [weak controller, weak engine, weak view] in
            guard let controller, let engine else { return }
            SCNTransaction.begin()
            SCNTransaction.disableActions = true
            SCNTransaction.animationDuration = 0
            controller.sync(engine: engine)
            SCNTransaction.commit()
            view?.needsDisplay = true
        }
        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        // 60Hz sync is driven directly by engine.onFrameStepped — keep updateNSView zero-overhead!
    }

    static func dismantleNSView(_ nsView: SCNView, coordinator: Coordinator) {
        nsView.isPlaying = false
        nsView.rendersContinuously = false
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
