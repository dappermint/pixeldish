import Foundation
import Metal

// the Kerr tracer against Bardeen's analytic shadow edge: rays 0.01% inside must fall
// in, 0.01% outside must escape; disk hits must land on the exact orbit; and the disk
// side turning toward us must be blueshifted. Runs the shader's own kerrRay through
// its kerrProbe kernel, not a copy
func kerrChecks(_ dev: MTLDevice) -> [(String, Bool)] {
    guard let fn = (try? dev.makeLibrary(URL: URL(fileURLWithPath: kShaderPath)))?.makeFunction(name: "kerrProbe"),
          let ps = try? dev.makeComputePipelineState(function: fn)
    else { return [("kerr probe builds", false)] }

    // spherical photon orbits of radius r land on the shadow edge at (alpha, beta)
    func edge(_ a: Double, _ inc: Double) -> [SIMD2<Double>] {
        if a ==
            0 {
            return (0 ..< 24).map { SIMD2(cos(Double($0) * .pi / 12), sin(Double($0) * .pi / 12)) * 27.0.squareRoot() }
        }
        return stride(from: 1.01, through: 4.5, by: 0.01).flatMap { r -> [SIMD2<Double>] in
            let lam = -(r * r * r - 3 * r * r + a * a * r + a * a) / (a * (r - 1))
            let eta = -r * r * r * (r * r * r - 6 * r * r + 9 * r - 4 * a * a) / (a * a * (r - 1) * (r - 1))
            let b2 = eta + a * a * cos(inc) * cos(inc) - lam * lam / (tan(inc) * tan(inc))
            return b2 > 0 ? [SIMD2(-lam / sin(inc), b2.squareRoot()), SIMD2(-lam / sin(inc), -b2.squareRoot())] : []
        }
    }
    var rays: [SIMD4<Float>] = []
    var groups: [(String, Range<Int>, (SIMD4<Float>) -> Bool)] = []
    func group(_ name: String, _ qs: [SIMD4<Float>], disk: SIMD2<Float>, _ ok: @escaping (SIMD4<Float>) -> Bool) {
        let lo = rays.count / 2
        for q in qs {
            rays += [q, SIMD4(disk.x, disk.y, 0, 0)]
        }
        groups.append((name, lo ..< rays.count / 2, ok))
    }
    for a in [0.0, 0.9, 0.998] {
        for deg in [60.0, 85.0] {
            let inc = deg * .pi / 180, pts = edge(a, inc)
            for (side, s, kind) in [("inside", 0.9999, 0), ("outside", 1.0001, 2)] {
                let qs = pts.map { SIMD4(Float(a), Float(inc), Float($0.x * s), Float($0.y * s)) }
                group("kerr a=\(a) i=\(Int(deg)) \(side) shadow edge", qs, disk: .zero) { Int($0.x) == kind }
            }
        }
    }
    // where the ray meets the disk, from a double precision integration of the orbit:
    // Schwarzschild via the Binet equation, Kerr via RK4 at h = 1e-4 in Mino time
    // (agreeing to 1e-14 with h / 2). Grazing inclinations amplify any direction error,
    // so a 1e-2 miss here was invisible to the shadow edge
    let hits: [(Double, Double, Double, Double, Float, Float)] = [
        (0, 85, 6, 1.5, 4.8542860, 2.8061451), (0, 85, -9, -0.5, 10.3742584, -1.0033095),
        (0, 60, 2, 4, 2.5099834, 2.8966140), (0.998, 85, 6, 1.5, 3.1639828, 2.3874096),
        (0.9, 60, -3, 2, 2.3675227, -3.0048412)
    ]
    for (a, deg, x, y, r, phi) in hits {
        let q = SIMD4(Float(a), Float(deg * .pi / 180), Float(x), Float(y))
        group("kerr a=\(a) i=\(Int(deg)) (\(Int(x)), \(y)) hits the disk at r=\(r)", [q], disk: SIMD2(1.5, 30)) {
            $0.x == 1 && abs($0.z - r) < 1e-4 * r && abs($0.w - phi) < 1e-4
        }
    }
    let i80 = Float(80 * Double.pi / 180)
    var lastSky: SIMD4<Float>?
    let sky = (2_400 ... 2_500).map { SIMD4<Float>(0, i80, Float($0) / 100, 0) }
    group("neighbouring Kerr rays sample a continuous sky", sky, disk: .zero) { ray in
        defer { lastSky = ray }
        guard ray.x == 2 else { return false }
        guard let previous = lastSky else { return true }
        let delta = ray - previous
        return (delta * delta).sum() < 1e-6
    }
    group("kerr approaching disk side blueshifted", [SIMD4(0.9, i80, -10, -1)], disk: SIMD2(3, 30)) {
        $0.x == 1 && $0.y > 1
    }
    group("kerr receding disk side redshifted", [SIMD4(0.9, i80, 10, -1)], disk: SIMD2(3, 30)) { $0.x == 1 && $0.y < 1 }

    let n = rays.count / 2
    guard let qb = dev.makeBuffer(bytes: rays, length: rays.count * MemoryLayout<SIMD4<Float>>.stride),
          let ob = dev.makeBuffer(length: n * MemoryLayout<SIMD4<Float>>.stride),
          let cb = dev.makeCommandQueue()?.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder()
    else { return [("kerr probe runs", false)] }
    enc.setComputePipelineState(ps)
    enc.setBuffer(qb, offset: 0, index: 0)
    enc.setBuffer(ob, offset: 0, index: 1)
    // one thread per group: uniform dispatch works on CI's paravirtual GPU too
    enc.dispatchThreadgroups(
        MTLSize(width: n, height: 1, depth: 1),
        threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1)
    )
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    let out = ob.contents().bindMemory(to: SIMD4<Float>.self, capacity: n)
    return groups.map { g in (g.0, !g.1.isEmpty && g.1.allSatisfy { g.2(out[$0]) }) }
}

func blackHoleChecks(_ r: DishRenderer) -> [(String, Bool)] {
    guard let kerr = kShapeNames.firstIndex(of: "Kerr"), let cygnus = kShapeNames.firstIndex(of: "Cygnus")
    else { return [("black holes registered", false)] }

    // A nearly face-on smooth disc exposes the gas over a large area. After
    // 20 hours at normal speed, unbounded layer offsets left only hot spots.
    let w = 128, h = 80
    var u = comboUniforms(kerr, 0, w: w, h: h)
    u.setParams(kerr) { $0.key == "inclination" ? 5 : $0.def }
    u.tune = SIMD4(1, 1, 0, 0)
    u.misc.w = 0
    u.look.w = 2
    u.setPalette([.zero, .one], colors: 2)
    func changed(_ t0: Float, _ t1: Float) -> Int? {
        u.misc.z = t0
        guard let a = r.render(u, w: w, h: h) else { return nil }
        u.misc.z = t1
        guard let b = r.render(u, w: w, h: h) else { return nil }
        return stride(from: 0, to: a.count, by: 4).reduce(0) { n, i in
            abs(Int(a[i]) - Int(b[i])) > 10 ? n + 1 : n
        }
    }
    let late: Float = 20 * 3_600 * 0.35
    let moving = (changed(late, late + 1) ?? 0) > w * h / 5
    let continuous = [Float(31.5), 32].allSatisfy { layer in
        let t = layer * 120 / 25
        return (changed(t - 0.001, t + 0.001) ?? w * h) < w * h / 100
    }

    // Reference solutions of the axial force and polar equipotential in Double.
    let references: [(Double, Float, Float, Float)] = [
        (1, 0, -0.1, 0.0051150),
        (2, 9.496730, -0.1479589, 0.0074891),
        (4, 17.523038, -0.2377908, 0.0115258)
    ]
    let roche = references.allSatisfy { mass, l1, surface, gravity in
        u.setParams(cygnus) { $0.key == "starMass" ? mass : $0.def }
        let p = u.shp.1
        return p.x == 1 && abs(p.y - l1) < 1e-5 && abs(p.z - surface) < 1e-6 && abs(p.w - gravity) < 1e-6
    }
    return [
        ("Kerr gas stays turbulent after 20 hours", moving),
        ("Kerr gas wraps each noise layer without a flash", continuous),
        ("Cygnus packs the Roche surface and pole gravity for each mass", roche)
    ]
}
