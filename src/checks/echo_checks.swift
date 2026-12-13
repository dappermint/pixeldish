// With depth at zero, the illuminated radius grows by 0.536 screen heights
// every 30 seconds. Each annulus should peak at its own light travel time.
private func echoExpands(_ early: [UInt8], _ late: [UInt8], w: Int, h: Int) -> Bool {
    guard early.count == 4 * w * h, late.count == early.count else { return false }
    var inner = 0, outer = 0
    for i in 0 ..< w * h {
        let x = (Double(i % w) + 0.5 - 0.378 * Double(w)) / Double(h)
        let y = (Double(i / w) + 0.5) / Double(h) - 0.537
        let radius = (x * x + y * y).squareRoot()
        let change = Int(late[i * 4]) - Int(early[i * 4])
        if abs(radius - 0.268) < 0.01 { inner += change }
        if abs(radius - 0.536) < 0.01 { outer += change }
    }
    return inner < 0 && outer > 0
}

func echoChecks(_ r: DishRenderer) -> [(String, Bool)] {
    guard let shape = kShapeNames.firstIndex(of: "Echo") else { return [("echo registered", false)] }
    let w = 160, h = 90
    var u = comboUniforms(shape, 0, w: w, h: h)
    u.tune = SIMD4(0.5, 1, 0, 0)
    u.misc = SIMD4(128.641, 0, 0, 0)
    func frame(_ seconds: Float) -> [UInt8] {
        u.misc.z = seconds * 0.35
        return r.render(u, w: w, h: h) ?? []
    }

    let initial = frame(0), half = frame(15), cycle = frame(30)
    var checks = [
        (
            "echo repeats after 30 seconds at default speed",
            !initial.isEmpty && initial.count == cycle.count
                && zip(initial, cycle).allSatisfy { abs(Int($0) - Int($1)) <= 1 }
        ),
        ("echo changes throughout the cycle", !half.isEmpty && half != initial)
    ]
    let defaults = u.shp.0
    for (i, param) in shapeParams(shape).enumerated() {
        u.shp.0 = defaults
        u.shp.0[i] = Float(param.range.lowerBound)
        let changed = frame(15)
        checks.append(("echo responds to \(param.key)", !changed.isEmpty && changed != half))
    }
    u.shp.0 = SIMD4(60, 0.25, 0, 1)
    checks.append(("echo expands at light speed in a flat sheet", echoExpands(frame(15), frame(30), w: w, h: h)))
    u.shp.0 = defaults
    u.misc.x += 1
    let reseeded = frame(15)
    checks.append(("echo seed changes the dust", !reseeded.isEmpty && reseeded != half))
    u.look.x = Float(kShapeNames.count)
    let unknown = frame(15), stats = redStats(unknown)
    checks.append(("unknown shape does not render Kali", !unknown.isEmpty && stats.lo == stats.hi))
    return checks
}
