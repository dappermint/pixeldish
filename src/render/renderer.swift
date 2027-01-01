import AppKit
import ImageIO
import Metal
import MetalKit
import UniformTypeIdentifiers

let kShapeNames = [
    "Drift", "Shepard", "Sines", "Fringe", "Curtain", "Voronoi",
    "Contour", "Vortex", "Sweep", "Glitch", "Twill", "Belts", "Circuit",
    "Julia", "Kali", "Torus", "Kerr", "Binary", "Cygnus", "Pipes",
    "Drape", "Mercury", "Tyndall", "Corona", "Streamer", "Borealis",
    "Pulsar", "Limelight", "Shutter", "Limb", "Luxfer", "Protodisk", "Magnetar", "Wake", "Echo", "Crust"
]
let kDitherNames = [
    "Smooth", "Poster", "Bayer 4", "Bayer 8", "Noise",
    "Halftone", "Lines", "Diamond", "ASCII", "Benday",
    "Bayer 2", "Bayer 16", "R2"
]

let kFrameRateShapes = Set(kParticleShapes + ["Pipes", "Wake"].compactMap { kShapeNames.firstIndex(of: $0) })

// stateful shapes follow the fps slider, scaled by the share of the display windows leave
// visible; the per-pixel shapes stay on the 20 Hz timer and hyper overrides both
func targetFPS(
    shape: Int, isPhoto: Bool, hyper: Bool, fps: Double = 60, visible: Double = 1, maxFPS: Int = 120
) -> Int {
    if hyper { return maxFPS }
    guard !isPhoto, kFrameRateShapes.contains(shape) else { return 20 }
    let f = min(max(fps, 15), Double(maxFPS)) * min(max(visible, 0), 1)
    return max(10, Int((f / 5).rounded()) * 5)
}

struct Uniforms {
    var look: SIMD4<Float> = .zero
    var tune: SIMD4<Float> = .zero
    var misc: SIMD4<Float> = .zero
    var view: SIMD4<Float> = .zero
    var pal: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) =
        (.zero, .zero, .zero, .zero, .zero)
    var shp: (SIMD4<Float>, SIMD4<Float>) = (.zero, .zero)

    mutating func setParams(_ shape: Int, _ value: (ShapeParam) -> Double) {
        var v = shapeParams(shape).map { p in Float(min(max(value(p), p.range.lowerBound), p.range.upperBound)) }
        v += [Float](repeating: 0, count: 8 - v.count)
        shp = (SIMD4(v[0], v[1], v[2], v[3]), SIMD4(v[4], v[5], v[6], v[7]))
        if shapeName(shape) == "Cygnus" {
            shp.1 = cygnusParameters(mass: shp.0.x, temperature: shp.1.x)
        }
    }
}

// one place that turns prefs into shader uniforms; export and the live layer
// must agree or the exported PNG will not match the screen
func makeUniforms(w: Int, h: Int, time: Float) -> Uniforms {
    let d = Pref.d
    var u = Uniforms()
    u.look = SIMD4(
        Float(d.integer(forKey: "shape")), Float(d.integer(forKey: "dither")),
        prefValue("pixelSize"), Float(d.integer(forKey: "colors"))
    )
    u.tune = SIMD4(prefValue("warp"), prefValue("contrast"), prefValue("grain"), prefValue("vignette"))
    u.misc = SIMD4(
        Float(d.double(forKey: "seed")), d.bool(forKey: "invert") ? 1 : 0,
        time, prefValue("spread")
    )
    u.view = SIMD4(
        Float(w), Float(h), prefValue("zoom"),
        d.bool(forKey: "isPhoto") ? 1 : 0
    )
    u.setPalette(
        kPalettes[min(max(d.integer(forKey: "palette"), 0), kPalettes.count - 1)].1,
        colors: d.integer(forKey: "colors")
    )
    let shape = d.integer(forKey: "shape")
    u.setParams(shape) { d.object(forKey: paramKey(shape, $0)) == nil ? $0.def : d.double(forKey: paramKey(shape, $0)) }
    return u
}

// N colours must span the whole palette, not take its darkest N entries:
// taking the first N made 2 colours a near-invisible dark-on-dark pair
func paletteSlots(_ pal: [SIMD3<Float>], colors: Int) -> [SIMD3<Float>] {
    let n = min(max(colors, 2), pal.count)
    return (0 ..< 5).map { i in
        pal[min(Int((Double(i) * Double(pal.count - 1) / Double(n - 1)).rounded()), pal.count - 1)]
    }
}

extension Uniforms {
    mutating func setPalette(_ p: [SIMD3<Float>], colors: Int) {
        let s = paletteSlots(p, colors: colors).map { SIMD4($0, 1) }
        pal = (s[0], s[1], s[2], s[3], s[4])
    }
}

// the fixed settings the selftest and audit render every shape x dither with
func comboUniforms(_ shape: Int, _ dither: Int, w: Int, h: Int) -> Uniforms {
    var u = Uniforms()
    u.look = SIMD4(Float(shape), Float(dither), 3, 5)
    u.tune = SIMD4(0.5, 1, 0.05, 0.35)
    u.misc = SIMD4(2.1, 0, 12.5, 0.12)
    u.view = SIMD4(Float(w), Float(h), 1, 0)
    u.setPalette(kPalettes[1].1, colors: 5)
    u.setParams(shape) { $0.def }
    return u
}

func cgImage(_ px: [UInt8], w: Int, h: Int) -> CGImage? {
    var px = px
    return CGContext(
        data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )?.makeImage()
}

// red channel only: enough to tell a drawn frame from a flat or blank one
func redStats(_ px: [UInt8]) -> (lo: UInt8, hi: UInt8, mean: Int) {
    var lo: UInt8 = 255, hi: UInt8 = 0, sum = 0
    for i in stride(from: 0, to: px.count, by: 4) {
        lo = min(lo, px[i])
        hi = max(hi, px[i])
        sum += Int(px[i])
    }
    return (lo, hi, sum / max(px.count / 4, 1))
}

func writePNG(_ img: CGImage, to url: URL) -> Bool {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { return false }
    CGImageDestinationAddImage(dest, img, nil)
    return CGImageDestinationFinalize(dest)
}

final class DishRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState
    let tracer: MTLRenderPipelineState
    let pipes: PipeDrawer
    let wake: WakeDrawer
    let particles: ParticleDrawer
    let crust: CrustVolume
    let echo: EchoCache
    let field: WallpaperField
    private(set) var lastFrame: Uniforms?
    var atlas: MTLTexture?
    var photo: MTLTexture?
    // Kerr's geodesics never depend on the clock, only on these, so they are
    // traced into `trace` once per change instead of every frame
    var trace: MTLTexture?
    var traceKey: [Float] = []
    var template: Uniforms?
    private var phase = 0.0
    private var lastTick = ProcessInfo.processInfo.systemUptime
    var speed: Float? {
        willSet { if newValue != speed { advanceClock() } }
    }

    var paused = false {
        willSet { if newValue != paused { advanceClock() } }
    }

    // PIXELDISH_PROBE reads the live drawable back for a few frames; used by
    // `just test-live` to prove the window path draws, since the display itself
    // cannot be screenshotted without screen-recording permission
    var probeFrames = 0
    // Charge elapsed time at the old speed before a change. Rewinding restarts the particle simulation.
    private func advanceClock() {
        let tick = ProcessInfo.processInfo.systemUptime
        if !paused { phase += (tick - lastTick) * Double(speed ?? prefValue("speed")) }
        lastTick = tick
    }

    var now: Float {
        advanceClock()
        return Float(phase)
    }

    func resetClock(time: Float = 0) {
        phase = Double(time)
        lastTick = ProcessInfo.processInfo.systemUptime
    }

    func frameUniforms(w: Int, h: Int, time: Float) -> Uniforms {
        guard var u = template else { return makeUniforms(w: w, h: h, time: time) }
        u.view.x = Float(w)
        u.view.y = Float(h)
        u.misc.z = time
        return u
    }

    init?(shader path: String) {
        guard let dev = MTLCreateSystemDefaultDevice(),
              let q = dev.makeCommandQueue()
        else { return nil }
        device = dev
        queue = q
        guard let lib = try? dev.makeLibrary(URL: URL(fileURLWithPath: path)),
              let vf = lib.makeFunction(name: "vmain"),
              let ff = lib.makeFunction(name: "fmain"),
              let kf = lib.makeFunction(name: "ktrace")
        else {
            FileHandle.standardError.write(Data("pixeldish: shader load failed\n".utf8))
            return nil
        }
        let pd = MTLRenderPipelineDescriptor()
        pd.vertexFunction = vf
        pd.fragmentFunction = ff
        pd.colorAttachments[0].pixelFormat = .rgba8Unorm
        guard let p = try? dev.makeRenderPipelineState(descriptor: pd) else { return nil }
        pd.fragmentFunction = kf
        pd.colorAttachments[0].pixelFormat = .rg32Float
        guard let t = try? dev.makeRenderPipelineState(descriptor: pd),
              let pw = PipeDrawer(dev: dev, lib: lib),
              let pa = ParticleDrawer(dev: dev, lib: lib),
              let wake = WakeDrawer(device: dev, library: lib)
        else { return nil }
        pipeline = p
        tracer = t
        pipes = pw
        self.wake = wake
        particles = pa
        crust = CrustVolume(device: dev, shader: path)
        echo = EchoCache(device: dev, library: lib)
        field = WallpaperField(library: lib)
        super.init()
        atlas = makeRampAtlas(dev)
    }

    private func ensureTrace(w: Int, h: Int) -> MTLTexture? {
        if trace?.width != w || trace?.height != h {
            // ponytail: full floats cost ~80 MB on a 4K panel; rg16Float halves it but bands Kerr's outer disk
            let td = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rg32Float, width: w, height: h, mipmapped: false
            )
            td.usage = [.renderTarget, .shaderRead]
            td.storageMode = .private
            trace = device.makeTexture(descriptor: td)
        }
        return trace
    }

    func retrace(_ cb: MTLCommandBuffer, _ u: Uniforms) {
        let shape = Int(u.look.x)
        if shape == kShapeNames.firstIndex(of: "Wake"), u.view.w < 0.5 {
            trace = nil
            traceKey = []
            particles.clear()
            pipes.clear()
            wake.encode(cb, u)
            return
        }
        wake.clear()
        if kParticleShapes.contains(shape), u.view.w < 0.5 {
            trace = nil
            traceKey = []
            pipes.clear()
            particles.encode(cb, u)
            return
        }
        particles.clear()
        let isKerr = shape == kShapeNames.firstIndex(of: "Kerr")
        let isPipes = shape == kShapeNames.firstIndex(of: "Pipes")
        guard isKerr || isPipes, u.view.w < 0.5 else {
            trace = nil
            traceKey = []
            pipes.clear()
            return
        }
        let w = Int(u.view.x), h = Int(u.view.y)
        if isPipes {
            traceKey = []
            if let t = ensureTrace(w: w, h: h) { pipes.encode(cb, into: t, u) }
            return
        }
        pipes.clear()
        let key = [u.view.x, u.view.y, u.view.z, u.misc.x, u.shp.0.x, u.shp.0.y, u.shp.0.z, u.shp.1.x]
        guard key != traceKey, let t = ensureTrace(w: w, h: h) else { return }
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = t
        rp.colorAttachments[0].loadAction = .dontCare
        rp.colorAttachments[0].storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        var u = u
        enc.setRenderPipelineState(tracer)
        enc.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        traceKey = key
    }

    func encode(_ cb: MTLCommandBuffer, _ rp: MTLRenderPassDescriptor, _ u: Uniforms) -> Bool {
        var frame = u
        guard crust.prepare(&frame) else { return false }
        let sample = field.sampleSize(frame)
        retrace(cb, sample)
        echo.prepare(cb, sample)
        guard field.encode(cb, sample, renderer: self),
              shade(cb, rp, frame, density: particles.density, pxPerUnit: particles.pxPerUnit, coarse: field.texture)
        else { return false }
        lastFrame = u
        return true
    }

    func shade(
        _ cb: MTLCommandBuffer, _ rp: MTLRenderPassDescriptor, _ u: Uniforms,
        density: MTLTexture?, pxPerUnit: Float, coarse: MTLTexture? = nil
    ) -> Bool {
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return false }
        var u = u
        if density != nil { u.shp.1.w = pxPerUnit }
        if wake.plasma != nil { u.shp.1.w = wake.time }
        // Photos and scaled fields are mutually exclusive, so share the sampled input.
        if coarse != nil { u.view.w = 2 }
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        enc.setFragmentTexture(coarse ?? photo, index: 0)
        enc.setFragmentTexture(atlas, index: 1)
        enc.setFragmentTexture(wake.plasma ?? density ?? trace, index: 2)
        enc.setFragmentTexture(wake.filaments, index: 3)
        echo.bind(enc)
        enc.setFragmentTexture(crust.texture, index: 5)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        return true
    }

    @discardableResult
    func loadPhoto(_ url: URL) -> Bool {
        guard let ns = NSImage(contentsOf: url),
              let cg = ns.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return false }
        // Tall photos would otherwise request an unbounded height at the usual 1024 px width.
        let scale = min(1_024 / Double(cg.width), 2_048 / Double(cg.height))
        let w = max(1, Int((Double(cg.width) * scale).rounded()))
        let h = max(1, Int((Double(cg.height) * scale).rounded()))
        guard
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8,
                bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return false }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let d = ctx.data else { return false }
        let td = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: w, height: h, mipmapped: false
        )
        td.usage = [.shaderRead]
        guard let t = device.makeTexture(descriptor: td) else { return false }
        t.replace(
            region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0,
            withBytes: d, bytesPerRow: w * 4
        )
        photo = t
        return true
    }

    func draw(in view: MTKView) {
        guard let rp = view.currentRenderPassDescriptor,
              let rt = view.currentDrawable,
              let cb = queue.makeCommandBuffer()
        else { return }
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)

        let size = view.drawableSize
        guard encode(cb, rp, frameUniforms(w: Int(size.width), h: Int(size.height), time: now)) else { return }
        if probeFrames > 0 {
            probeFrames -= 1
            cb.present(rt)
            cb.commit()
            cb.waitUntilCompleted()
            let tex = rt.texture
            let w = tex.width, h = tex.height
            var px = [UInt8](repeating: 0, count: w * h * 4)
            tex.getBytes(
                &px, bytesPerRow: w * 4,
                from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0
            )
            let s = redStats(px)
            FileHandle.standardError.write(
                Data(
                    "live frame \(w)x\(h) min=\(s.lo) max=\(s.hi) mean=\(s.mean)\n".utf8))
            // probe mode has to end by itself: the app is a wallpaper daemon and
            // would otherwise never exit, so a shell capturing its output hangs
            if ProcessInfo.processInfo.environment["PIXELDISH_PROBE_EXIT"] != nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { NSApp.terminate(nil) }
            }
            return
        }
        cb.present(rt)
        cb.commit()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
}

let kShaderPath = Bundle.main.path(forResource: "shader", ofType: "metallib") ?? "build/shader.metallib"
