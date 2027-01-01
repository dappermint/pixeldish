import Metal

// A command buffer retains the inputs until the draw finishes. Only its dedicated
// output travels to the worker that reads back pixels and writes the PNG.
struct RenderedStill {
    let command: MTLCommandBuffer
    let texture: MTLTexture

    func pixels() -> [UInt8]? {
        if command.status != .completed { command.waitUntilCompleted() }
        guard command.status == .completed else { return nil }
        let w = texture.width, h = texture.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        texture.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return bytes
    }
}

extension DishRenderer {
    // Synchronous callers are the CLI, tests and background workers.
    func render(_ u: Uniforms, w: Int, h: Int) -> [UInt8]? {
        submitStill(w: w, h: h) { encode($0, $1, u) }?.pixels()
    }

    func snapshot(_ u: Uniforms, completed: @escaping (RenderedStill) -> Void) -> Bool {
        submitStill(
            w: Int(u.view.x), h: Int(u.view.y), completed: completed,
            draw: { self.encode($0, $1, u) }
        ) != nil
    }

    private func submitStill(
        w: Int, h: Int,
        completed: ((RenderedStill) -> Void)? = nil,
        draw: (MTLCommandBuffer, MTLRenderPassDescriptor) -> Bool
    ) -> RenderedStill? {
        guard w > 0, h > 0 else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false
        )
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor),
              let cb = queue.makeCommandBuffer()
        else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard draw(cb, pass) else { return nil }
        if let completed {
            cb.addCompletedHandler { completed(RenderedStill(command: $0, texture: texture)) }
        }
        cb.commit()
        return RenderedStill(command: cb, texture: texture)
    }

    // Enqueue the export between preview draws. Subsequent simulation steps on
    // this queue cannot change the captured frame, even while the save panel is open.
    func captureSimulation(_ u: Uniforms) -> RenderedStill? {
        guard let frame = lastFrame, frame.view.w == 0, u.view.w == 0,
              frame.look.x == u.look.x, frame.misc.x == u.misc.x, frame.shp == u.shp,
              frame.view.z == u.view.z
        else { return nil }
        return submitStill(w: Int(u.view.x), h: Int(u.view.y)) { cb, pass in
            if kParticleShapes.contains(Int(u.look.x)) {
                guard let density = particles.frozenDensity(cb, u) else { return false }
                let unit = particles.pxPerUnit * (u.view.y / frame.view.y)
                return shade(cb, pass, u, density: density, pxPerUnit: unit)
            }
            guard shapeName(Int(u.look.x)) == "Wake", wake.plasma != nil, wake.filaments != nil else { return false }
            return shade(cb, pass, u, density: nil, pxPerUnit: 0)
        }
    }
}
