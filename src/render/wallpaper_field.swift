import Metal

// This is a local wallpaper preference. Recipes, previews and exported stills
// keep their normal detail, even on a machine that scales its desktop.
final class WallpaperField {
    private let library: MTLLibrary
    private var pipeline: MTLRenderPipelineState?
    private var compiling = false
    private var enabled = false
    private(set) var texture: MTLTexture?

    init(library: MTLLibrary) { self.library = library }

    // First-time pipeline compilation can take hundreds of milliseconds.
    // Continue drawing at native resolution until the smaller pass is ready.
    func configure(_ active: Bool, redraw: @escaping () -> Void) {
        guard active != enabled else { return }
        enabled = active
        if pipeline != nil { return redraw() }
        guard active, !compiling else { return }
        compiling = true
        let pd = MTLRenderPipelineDescriptor()
        pd.vertexFunction = library.makeFunction(name: "vmain")
        pd.fragmentFunction = library.makeFunction(name: "coarseField")
        pd.colorAttachments[0].pixelFormat = .r16Float
        library.device.makeRenderPipelineState(descriptor: pd) { [weak self] state, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.compiling = false
                self.pipeline = state
                if self.enabled, state != nil { redraw() }
            }
        }
    }

    static func supports(_ u: Uniforms) -> Bool {
        let shape = Int(u.look.x)
        return u.look.z >= 2 && u.view.w == 0 && !kParticleShapes.contains(shape) && shapeName(shape) != "Pipes"
    }

    func sampleSize(_ u: Uniforms) -> Uniforms {
        guard enabled, pipeline != nil, Self.supports(u) else {
            texture = nil
            return u
        }
        let w = Int((u.view.x / u.look.z).rounded(.up)), h = Int((u.view.y / u.look.z).rounded(.up))
        if texture?.width != w || texture?.height != h {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r16Float, width: w, height: h, mipmapped: false
            )
            desc.storageMode = .private
            desc.usage = [.shaderRead, .renderTarget]
            texture = library.device.makeTexture(descriptor: desc)
        }
        guard texture != nil else { return u }
        var sample = u
        sample.view.x = Float(w)
        sample.view.y = Float(h)
        return sample
    }

    func encode(_ cb: MTLCommandBuffer, _ sample: Uniforms, renderer: DishRenderer) -> Bool {
        guard let texture else { return true }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let pipeline, let enc = cb.makeRenderCommandEncoder(descriptor: pass) else { return false }
        let wake = renderer.wake
        var u = sample
        if wake.plasma != nil { u.shp.1.w = wake.time }
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        enc.setFragmentTexture(wake.plasma ?? renderer.trace, index: 1)
        enc.setFragmentTexture(wake.filaments, index: 2)
        enc.setFragmentTexture(renderer.echo.clouds, index: 3)
        enc.setFragmentTexture(renderer.crust.texture, index: 5)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        return true
    }
}
