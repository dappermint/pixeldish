import Foundation
import Metal

func crustResourcesMatch() -> Bool {
    guard let app = Bundle.main.resourceURL else { return false }
    let saver = app.appending(path: "Pixeldish.saver/Contents/Resources")
    let files = ["mesh.json"] + CrustSample.allCases.map { "\($0).rg16" }
    return files.allSatisfy { file in
        FileManager.default.contentsEqual(
            atPath: app.appending(path: "Crust/\(file)").path,
            andPath: saver.appending(path: "Crust/\(file)").path
        )
    }
}

func crustChecks(_ r: DishRenderer) -> [(String, Bool)] {
    guard let shape = kShapeNames.firstIndex(of: "Crust") else { return [("Crust registered", false)] }
    let w = 160, h = 90
    var u = comboUniforms(shape, 0, w: w, h: h)
    u.tune = SIMD4(0, 1, 0, 0)
    u.misc = SIMD4(2.1, 0, 0, 0)
    func draw() -> [UInt8] { r.render(u, w: w, h: h) ?? [] }
    let initial = draw()
    guard !initial.isEmpty, let rods = r.crust.texture else { return [("Crust loads rods", false)] }
    var checks = crustProbeChecks(r, rods)
    var frame = u
    guard r.crust.prepare(&frame) else { return [("Crust prepares rod density scale", false)] }
    let transfer = frame.shp.1
    let mean = (frame.shp.0.x - transfer.z) / transfer.x
    checks.append((
        "Crust uses the published mean density and mesh spacing in fm",
        transfer.x == transfer.y && abs(mean - 0.065) < 1e-7 && abs(14 / transfer.w - 16.93362) < 1e-4
    ))
    let samples = CrustSample.allCases.map { sample in
        u.shp.0.x = Float(sample.rawValue)
        return draw()
    }
    let varied = samples.allSatisfy { frame in
        let stats = redStats(frame)
        return frame.count == w * h * 4 && stats.hi > stats.lo
    }
    checks.append(("Crust switches between distinct volumes", varied && Set(samples).count == samples.count))
    u.shp.0.x = Float(CrustSample.rods.rawValue)
    checks.append(("Crust reloads the same sample", draw() == initial))
    let texture = r.crust.texture
    u.misc.z = 4
    let moved = draw()
    checks.append(("Crust scans a fixed volume", !moved.isEmpty && moved != initial && r.crust.texture === texture))
    u.misc.z = 0
    checks.append(("Crust reproduces a held frame", draw() == initial))
    u.shp.0.w = 0
    let fields = (0 ... 2).map { field in
        u.shp.1.x = Float(field)
        return draw()
    }
    checks.append((
        "Crust slices show total, neutron and proton densities",
        fields.allSatisfy { !$0.isEmpty && $0 != initial } && Set(fields).count == 3
    ))
    checks.append((
        "Crust still export reproduces the same section in a fresh renderer",
        DishRenderer(shader: kShaderPath)?.render(u, w: w, h: h) == fields.last
    ))
    u.look.x = 0
    checks.append(("Crust releases its texture on switching away", !draw().isEmpty && r.crust.texture == nil))
    return checks
}

private func crustProbeChecks(_ r: DishRenderer, _ rods: MTLTexture) -> [(String, Bool)] {
    // Reference rows from Zenodo 23049809, den_cyl_pshex at 0.065 fm⁻³, zero-based voxel centres.
    let points: [SIMD4<Float>] = [
        SIMD4(12, 18, 8, 0), SIMD4(32, 13, 28, 0), SIMD4(5, 7, 9, 0),
        SIMD4(-13, -19, -9, 0), SIMD4(12 + 88, 18 - 76, 8 + 76, 0),
        SIMD4(32, 18, 16, 0), SIMD4(32, 18, 23, 0), SIMD4(32, 18, 30, 0)
    ]
    let ref: [SIMD2<Float>] = [
        SIMD2(0.0866955156, 0.0101878326), SIMD2(0.0760657633, 0.0055485559), SIMD2(0.0559584951, 0.0000664682)
    ]
    guard let fn = (try? r.device.makeLibrary(URL: URL(fileURLWithPath: kShaderPath)))?
        .makeFunction(name: "crustProbe"),
        let pipeline = try? r.device.makeComputePipelineState(function: fn),
        let result = r.device.makeBuffer(length: points.count * MemoryLayout<SIMD2<Float>>.stride),
        let cb = r.queue.makeCommandBuffer(), let enc = cb.makeComputeCommandEncoder()
    else { return [("Crust probe builds", false)] }
    enc.setComputePipelineState(pipeline)
    enc.setTexture(rods, index: 0)
    enc.setBytes(points, length: points.count * MemoryLayout<SIMD4<Float>>.stride, index: 0)
    enc.setBuffer(result, offset: 0, index: 1)
    enc.dispatchThreadgroups(
        MTLSize(width: points.count, height: 1, depth: 1),
        threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1)
    )
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    guard cb.status == .completed else { return [("Crust probe runs", false)] }
    let out = result.contents().bindMemory(to: SIMD2<Float>.self, capacity: points.count)
    // Allow the two RG16 quantisation steps and texture-coordinate rounding.
    func matches(_ i: Int, _ expected: SIMD2<Float>) -> Bool {
        abs(out[i].x - expected.x) < 3e-6 && abs(out[i].y - expected.y) < 5e-7
    }
    return [
        ("Crust preserves source densities", ref.indices.allSatisfy { matches($0, ref[$0]) }),
        ("Crust reflects across half-cell boundaries", matches(3, ref[0])),
        ("Crust repeats after two octants", matches(4, ref[0])),
        (
            "Crust resolves two knots 16.93 fm apart and the trough between them",
            abs(out[5].sum() - 0.1022913) < 4e-6 && abs(out[6].sum() - 0.0949956) < 4e-6
                && abs(out[7].sum() - 0.1022668) < 4e-6
        )
    ]
}
