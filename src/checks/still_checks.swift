import Foundation

func stillChecks(_ r: DishRenderer) -> [(String, Bool)] {
    var checks: [(String, Bool)] = []
    let w = 240, h = 156
    for name in ["Wake", "Protodisk", "Magnetar"] {
        guard let shape = kShapeNames.firstIndex(of: name) else { return [("missing \(name)", false)] }
        var u = comboUniforms(shape, 0, w: w, h: h)
        u.misc.z = 0
        u.tune = SIMD4(0.5, 1, 0, 0)
        u.misc.w = 0
        u.look.w = 2
        u.setPalette([.zero, .one], colors: 2)
        func draw() -> [UInt8]? { r.render(u, w: w, h: h) }
        let first = draw()
        for _ in 0 ..< 8 {
            u.misc.z += 0.1
            _ = draw()
        }
        let held = draw()
        let export = r.captureSimulation(u)
        var large = u
        large.view.x *= 3
        large.view.y *= 3
        let scaled = r.captureSimulation(large)
        let same = draw()
        u.misc.z += 0.1
        let next = draw()
        // Read back only after the preview has advanced, as it can while a panel is open.
        checks.append((
            "\(name) exports the paused simulation",
            held != nil && held != first && held == export?.pixels()
        ))
        checks.append(("\(name) export leaves the preview intact", same == held && next != nil && next != held))
        let big = scaled?.pixels() ?? []
        let mean = redStats(held ?? []).mean
        checks.append((
            "\(name) export preserves exposure at triple scale",
            big.count == w * h * 36 && abs(mean - redStats(big).mean) <= max(3, mean / 5)
        ))
        u.misc.x += 1
        checks.append(("\(name) cannot export stale state after reseeding", r.captureSimulation(u) == nil))
    }

    let done = DispatchSemaphore(value: 0)
    let look = comboUniforms(0, 3, w: w, h: h)
    var result: RenderedStill?
    let submitted = r.snapshot(look) { frame in
        result = frame
        done.signal()
    }
    checks.append((
        "desktop snapshot completes asynchronously with the expected pixels",
        submitted && done.wait(timeout: .now() + 5) == .success &&
            result?.pixels() == r.render(look, w: w, h: h)
    ))
    return checks
}
