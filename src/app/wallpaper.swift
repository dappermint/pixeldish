import AppKit
import MetalKit

struct DisplayChoice: Identifiable {
    let id: String
    let name: String
    let aspect: CGFloat
}

extension NSScreen {
    private var displayNumber: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    private var hardwareID: String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayNumber)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    var displayID: String {
        // Some adapters expose the same identity for two panels. Keep their windows distinct
        // even when the only identifier available is the current display number.
        if let hardwareID, !NSScreen.screens.contains(where: {
            $0.displayNumber != displayNumber && $0.hardwareID == hardwareID
        }) { return hardwareID }
        return "display-\(displayNumber)"
    }
}

private final class WallpaperWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // Cover the whole display, including the menu bar, without spilling onto the next display.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

extension WallpaperLook {
    var animates: Bool {
        guard photo == nil, speed > 0 else { return false }
        // PipeDrawer fixes the phase when Travel speed is zero.
        guard shape == "Pipes", let params = pattern["params"] as? [String: Double] else { return true }
        return (params["speed"] ?? 1) > 0.001
    }

    var supportsWarp: Bool {
        photo == nil && !["Pipes", "Wake", "Protodisk", "Magnetar", "Crust"].contains(shape)
    }
}

// A Metal display link drives higher and lower rates. At 20 Hz the shared
// timer draws the frames. Only visible simulations need coverage samples.
struct WallpaperSchedule {
    let running: Bool
    let draw: Bool
    let sampleCoverage: Bool

    init(live: Bool, animates: Bool, visible: Bool, hyper: Bool, shape: Int) {
        running = live && animates
        draw = running && visible
        sampleCoverage = draw && !hyper && kFrameRateShapes.contains(shape)
    }

    func interval(fps: Int) -> TimeInterval? {
        guard draw else { return nil }
        if fps == 20 { return 1.0 / 20 }
        return sampleCoverage ? 0.5 : nil
    }
}

final class WallpaperController {
    private var nextSample = 0.0
    private var surfaces: [String: WallpaperSurface] = [:]
    var onError: ((String) -> Void)?

    static var displays: [DisplayChoice] {
        let screens = NSScreen.screens
        var counts: [String: Int] = [:]
        return screens.map { screen in
            var name = screen.localizedName
            if screens.contains(where: { $0 !== screen && $0.localizedName == name }) {
                counts[name, default: 0] += 1
                name += " (\(counts[name, default: 1]))"
            }
            return DisplayChoice(id: screen.displayID, name: name, aspect: screen.frame.width / screen.frame.height)
        }
    }

    func update(_ looks: [String: WallpaperLook]) {
        let screens = NSScreen.screens
        let connected = Set(screens.map(\.displayID))
        surfaces = surfaces.filter { connected.contains($0.key) && looks[$0.key] != nil }
        let oldMain = screens.first.flatMap { surfaces[$0.displayID]?.look }
        var main: WallpaperSurface?
        for screen in screens {
            let id = screen.displayID
            guard let look = looks[id] else { continue }
            guard let surface = surfaces[id] ?? WallpaperSurface(screen) else {
                onError?("Couldn’t start Metal on \(screen.localizedName).")
                continue
            }
            let linking = surface.look == nil || surface.look != oldMain
            let phase = linking && main?.look == look ? main?.renderer.now : nil
            if surface.update(screen, look: look, phase: phase, onError: onError) {
                surfaces[id] = surface
                surface.snapshot(onError: onError)
            }
            if screen === screens.first { main = surfaces[id] }
        }
    }

    // The wallpaper agent caches each image indefinitely. Refresh only after a change or
    // when an animation's still is about to appear on the lock screen.
    func syncDesktop() {
        for surface in surfaces.values where surface.animates && !surface.renderer.paused {
            surface.snapshot(onError: onError)
        }
    }

    func tick(live: Bool, hyper: Bool) -> TimeInterval? {
        let now = ProcessInfo.processInfo.systemUptime
        let recount = now >= nextSample
        let scale = Pref.d.bool(forKey: "scaleWallpaperDetail")
        var covers: [CGRect]?
        var interval: TimeInterval?
        for surface in surfaces.values {
            surface.configureDetail(scale, onError: onError)
            let schedule = WallpaperSchedule(
                live: live, animates: surface.animates, visible: surface.isVisible, hyper: hyper, shape: surface.shape
            )
            if schedule.sampleCoverage, recount {
                if covers == nil { covers = windowBounds() }
                surface.visible = visibleShare(surface.screen.frame, covers: covers ?? [])
            }
            if let delay = surface.tick(schedule, hyper: hyper) {
                interval = min(delay, interval ?? delay)
            }
        }
        if covers != nil { nextSample = now + 0.5 }
        return interval
    }

    private func windowBounds() -> [CGRect] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        // CG window bounds use a top-left origin on the primary display, NSScreen uses bottom-left.
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        return list.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds)
            else { return nil }
            return CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
        }
    }
}

private final class WallpaperSurface {
    private static let writer = DispatchQueue(label: "pixeldish.stills", qos: .utility)
    private let probe = ProcessInfo.processInfo.environment["PIXELDISH_PROBE"] != nil
    private let window: WallpaperWindow
    private let view: MTKView
    private var pixels: CGSize = .zero
    private var snapshotInFlight = false
    private var snapshotRequested = false
    let renderer: DishRenderer
    private(set) var screen: NSScreen
    private(set) var look: WallpaperLook?
    var visible = 1.0
    var shape: Int { Int(renderer.template?.look.x ?? 0) }
    var animates: Bool { look?.animates == true }
    var isVisible: Bool { window.occlusionState.contains(.visible) }

    init?(_ screen: NSScreen) {
        guard let renderer = DishRenderer(shader: kShaderPath) else { return nil }
        self.renderer = renderer
        renderer.paused = true
        self.screen = screen
        view = MTKView(frame: screen.frame, device: renderer.device)
        view.colorPixelFormat = .rgba8Unorm
        view.framebufferOnly = !probe
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.preferredFramesPerSecond = 20
        if probe { renderer.probeFrames = 3 }
        view.delegate = renderer

        window = WallpaperWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        window.isOpaque = true
        window.backgroundColor = .black
        window.hasShadow = false
        window.canHide = false
        window.isExcludedFromWindowsMenu = true
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
    }

    deinit {
        view.isPaused = true
        window.orderOut(nil)
    }

    func update(_ screen: NSScreen, look: WallpaperLook, phase: Float?, onError: ((String) -> Void)?) -> Bool {
        self.screen = screen
        if window.frame != screen.frame { window.setFrame(screen.frame, display: false) }
        let size = screen.frame.size.applying(CGAffineTransform(
            scaleX: screen.backingScaleFactor,
            y: screen.backingScaleFactor
        ))
        guard self.look != look || pixels != size else { return false }
        if let url = look.photo, self.look?.photo != url, !renderer.loadPhoto(url) {
            onError?("Couldn’t load the photo for \(screen.localizedName).")
            return false
        }
        if look.photo == nil { renderer.photo = nil }
        self.look = look
        pixels = size
        // Keep phase across edits. Rewinding the clock also restarts particle simulations.
        let previous = renderer.template
        let uniforms = look.uniforms(w: Int(size.width), h: Int(size.height), time: 0)
        renderer.template = uniforms
        renderer.speed = look.speed
        if phase != nil || previous?.look.x != uniforms.look.x || previous?.misc.x != uniforms.misc.x {
            renderer.resetClock(time: phase ?? 0)
        }
        if !window.isVisible { window.orderFrontRegardless() }
        view.setNeedsDisplay(view.bounds)
        return true
    }

    func configureDetail(_ scale: Bool, onError: ((String) -> Void)?) {
        guard let u = renderer.template, WallpaperField.supports(u) else { return }
        renderer.field.configure(scale) { [weak self] in
            guard let self, let current = renderer.template, WallpaperField.supports(current) else { return }
            snapshot(onError: onError)
        }
    }

    func tick(_ schedule: WallpaperSchedule, hyper: Bool) -> TimeInterval? {
        // Keep clocks in sync across linked displays while one is occluded.
        renderer.paused = !schedule.running
        let draw = schedule.draw
        guard draw || !view.isPaused else { return nil }
        let fps = draw ? targetFPS(
            shape: shape, isPhoto: false, hyper: hyper, fps: Double(prefValue("fps")),
            visible: visible, maxFPS: screen.maximumFramesPerSecond
        ) : 20
        let selfDriven = draw && fps != 20
        if view.preferredFramesPerSecond != fps { view.preferredFramesPerSecond = fps }
        if view.isPaused == selfDriven {
            view.isPaused = !selfDriven
            view.enableSetNeedsDisplay = !selfDriven
        }
        if draw, !selfDriven { view.setNeedsDisplay(view.bounds) }
        return schedule.interval(fps: fps)
    }

    func snapshot(onError: ((String) -> Void)?) {
        guard !probe else { return }
        // Collapse a burst of edits into the current render and one final still.
        guard !snapshotInFlight else {
            snapshotRequested = true
            view.delegate = nil
            return
        }
        let uniforms = renderer.frameUniforms(w: Int(pixels.width), h: Int(pixels.height), time: renderer.now)
        let submitted = renderer.snapshot(uniforms) { [weak self] frame in
            DispatchQueue.main.async {
                guard let self else { return }
                self.view.delegate = self.renderer
                if self.view.isPaused { self.view.setNeedsDisplay(self.view.bounds) }
                self.saveSnapshot(frame, onError: onError)
            }
        }
        guard submitted else {
            view.delegate = renderer
            onError?("Couldn’t render a still for \(screen.localizedName).")
            return
        }
        // A cold disk can keep the GPU busy for hundreds of milliseconds. Avoid
        // filling the drawable pool and blocking the main thread on the next one.
        snapshotInFlight = true
        view.delegate = nil
    }

    private func saveSnapshot(_ frame: RenderedStill, onError: ((String) -> Void)?) {
        guard !restartSnapshotIfNeeded(onError: onError) else { return }
        let url = stillURL()
        Self.writer.async { [weak self] in
            let saved = frame.pixels().map {
                Self.saveStill($0, w: frame.texture.width, h: frame.texture.height, to: url)
            } ?? false
            DispatchQueue.main.async { [weak self] in
                guard let self, !restartSnapshotIfNeeded(onError: onError) else { return }
                snapshotInFlight = false
                guard saved else {
                    onError?("Couldn’t save a still for \(screen.localizedName).")
                    return
                }
                do {
                    try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
                } catch {
                    onError?(error.localizedDescription)
                }
            }
        }
    }

    private func restartSnapshotIfNeeded(onError: ((String) -> Void)?) -> Bool {
        guard snapshotRequested else { return false }
        snapshotRequested = false
        snapshotInFlight = false
        snapshot(onError: onError)
        return true
    }

    private static func saveStill(_ pixels: [UInt8], w: Int, h: Int, to url: URL) -> Bool {
        guard let image = cgImage(pixels, w: w, h: h) else { return false }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            return writePNG(image, to: url)
        } catch {
            return false
        }
    }

    private func stillURL() -> URL {
        // macOS ignores a URL it already shows. Alternate two filenames per physical display.
        let dir = URL.applicationSupportDirectory.appending(path: "Pixeldish", directoryHint: .isDirectory)
        let base = "desktop-\(screen.displayID)"
        let first = dir.appending(path: "\(base)-a.png")
        return NSWorkspace.shared.desktopImageURL(for: screen) == first ? dir.appending(path: "\(base)-b.png") : first
    }
}

// ponytail: samples a 32x20 grid instead of a true rect union; a window under one
// cell (~3% of a display) can be missed, plenty for picking a frame rate
func visibleShare(_ screen: CGRect, covers: [CGRect]) -> Double {
    let cols = 32, rows = 20
    var open = 0
    for r in 0 ..< rows {
        for c in 0 ..< cols {
            let p = CGPoint(
                x: screen.minX + (Double(c) + 0.5) * screen.width / Double(cols),
                y: screen.minY + (Double(r) + 0.5) * screen.height / Double(rows)
            )
            if !covers.contains(where: { $0.contains(p) }) { open += 1 }
        }
    }
    return Double(open) / Double(cols * rows)
}
