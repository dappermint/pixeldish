import Metal

final class EchoCache {
    private let device: MTLDevice
    private let library: MTLLibrary
    private lazy var pipeline: MTLComputePipelineState? = {
        guard let function = library.makeFunction(name: "echoClouds") else { return nil }
        return try? device.makeComputePipelineState(function: function)
    }()

    private static let shape = kShapeNames.firstIndex(of: "Echo")
    private struct Key: Equatable {
        let view: SIMD4<Float>
        let seed: Float
        let warp: Float
    }

    private var key: Key?
    private var time: Float = 0
    private(set) var clouds: MTLTexture?

    init(device: MTLDevice, library: MTLLibrary) {
        self.device = device
        self.library = library
    }

    func prepare(_ cb: MTLCommandBuffer, _ u: Uniforms) {
        let w = Int(u.view.x), h = Int(u.view.y)
        // Skip previews and cap the private texture at 96 MiB per display.
        guard u.view.w < 0.5, Int(u.look.x) == Self.shape,
              (512 * 512 ... 12 * 1_024 * 1_024).contains(w * h)
        else {
            key = nil
            clouds = nil
            return
        }
        // Exports and paused frames only need the direct path. Start caching when time moves.
        let next = Key(view: u.view, seed: u.misc.x, warp: u.tune.x)
        guard next == key else {
            key = next
            time = u.misc.z
            clouds = nil
            return
        }
        guard clouds == nil, time != u.misc.z, let pipeline else { return }
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false
        )
        desc.storageMode = .private
        desc.usage = [.shaderRead, .shaderWrite]
        guard let texture = device.makeTexture(descriptor: desc),
              let enc = cb.makeComputeCommandEncoder()
        else { return }
        var uniforms = u
        enc.setComputePipelineState(pipeline)
        enc.setBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        enc.setTexture(texture, index: 0)
        enc.dispatchThreads(
            MTLSize(width: w, height: h, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 16, height: 8, depth: 1)
        )
        enc.endEncoding()
        clouds = texture
    }

    func bind(_ enc: MTLRenderCommandEncoder) {
        enc.setFragmentTexture(clouds, index: 4)
    }
}
