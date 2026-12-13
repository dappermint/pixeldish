import MetalKit
import SwiftUI

struct LivePreview: NSViewRepresentable {
    let look: WallpaperLook
    let playing: Bool
    var onReady: (DishRenderer) -> Void = { _ in }

    func makeNSView(context: Context) -> PreviewCanvas {
        let view = PreviewCanvas(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.isPaused = true
        view.autoResizeDrawable = false
        view.colorPixelFormat = .rgba8Unorm
        view.preferredFramesPerSecond = 20
        view.layer?.magnificationFilter = .nearest
        if let renderer = view.renderer { onReady(renderer) }
        return view
    }

    func updateNSView(_ view: PreviewCanvas, context: Context) {
        view.update(look, playing: playing)
    }

    static func dismantleNSView(_ view: PreviewCanvas, coordinator: ()) {
        view.isPaused = true
        view.delegate = nil
        view.releaseDrawables()
    }
}

final class PreviewCanvas: MTKView {
    let renderer = DishRenderer(shader: kShaderPath)
    private var look: WallpaperLook?
    private var playing = false
    private var pending: Uniforms?
    private var failure: NSTextField?

    override func layout() {
        super.layout()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let scale = 480 / max(bounds.width, bounds.height)
        let size = CGSize(
            width: max(1, (bounds.width * scale).rounded()),
            height: max(1, (bounds.height * scale).rounded())
        )
        if drawableSize != size {
            drawableSize = size
            needsDisplay = true
        }
        failure?.frame = bounds
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        for name in [NSWindow.didChangeOcclusionStateNotification, .NSProcessInfoPowerStateDidChange] {
            center.removeObserver(self, name: name, object: nil)
            if let window {
                center.addObserver(
                    self,
                    selector: #selector(refresh),
                    name: name,
                    object: name == NSWindow.didChangeOcclusionStateNotification ? window : nil
                )
            }
        }
        refresh()
    }

    override func viewDidHide() {
        super.viewDidHide()
        refresh()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        refresh()
    }

    @objc private func refresh(_ notification: Notification? = nil) {
        let visible = window?.occlusionState.contains(.visible) == true && !isHiddenOrHasHiddenAncestor
        let run = visible && playing && look?.photo == nil && (look?.speed ?? 0) > 0
            && !ProcessInfo.processInfo.isLowPowerModeEnabled && renderer != nil
        renderer?.paused = !run
        enableSetNeedsDisplay = visible && !run
        isPaused = !run
        if enableSetNeedsDisplay { needsDisplay = true }
    }

    func update(_ next: WallpaperLook, playing: Bool) {
        guard next != look || self.playing != playing else { return }
        self.playing = playing
        guard let renderer else { return unavailable("Metal preview unavailable") }
        if let url = next.photo, url != look?.photo, !renderer.loadPhoto(url) {
            return unavailable("Couldn’t open this photo")
        }
        failure?.removeFromSuperview()
        failure = nil
        if next.photo == nil { renderer.photo = nil }
        let changedSource = next.shape != look?.shape || next.photo != look?.photo
        look = next
        renderer.speed = next.speed
        let u = next.uniforms(w: 1, h: 1, time: 0)
        if !changedSource, let old = renderer.template, waitsForSimulation(old, u) {
            // A single cold disk takes about 120 ms. Keep the newest edit during a drag.
            if pending == nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                    guard let self, let pending else { return }
                    self.renderer?.template = pending
                    self.pending = nil
                    refresh()
                }
            }
            pending = u
        } else {
            pending = nil
            renderer.template = u
        }
        delegate = renderer
        refresh()
        if changedSource { renderer.resetClock() }
    }

    private func waitsForSimulation(_ old: Uniforms, _ new: Uniforms) -> Bool {
        guard let look, look.photo == nil else { return false }
        let particles = kParticleShapes.contains(Int(new.look.x))
        guard particles || look.shape == "Wake" else { return false }
        if particles, old.shp.1.x != new.shp.1.x { return true }
        guard isPaused || !playing || look.speed == 0 else { return false }
        // Inclination moves the camera without changing the particles.
        var knobs = new.shp
        if particles { knobs.0.x = old.shp.0.x }
        return old.shp != knobs
    }

    private func unavailable(_ message: String) {
        isPaused = true
        delegate = nil
        pending = nil
        look = nil
        guard failure == nil else { return }
        let label = NSTextField(labelWithString: message)
        label.drawsBackground = true
        label.backgroundColor = .windowBackgroundColor
        label.alignment = .center
        label.frame = bounds
        addSubview(label)
        failure = label
    }
}
