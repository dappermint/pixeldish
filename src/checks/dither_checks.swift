import Metal

func ditherChecks(_ r: DishRenderer) -> [(String, Bool)] {
    let photo = r.photo
    defer { r.photo = photo }
    let grey = (0 ... 4).map { SIMD3<Float>(repeating: Float($0) / 4) }

    // A greyscale strip exercises the real fragment shader without a generator's shading.
    func strip(_ values: [UInt8], _ size: Int) -> Bool {
        let row = values.flatMap { [UInt8](repeating: $0, count: size) }
        let td = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: row.count, height: 1, mipmapped: false
        )
        guard let texture = r.device.makeTexture(descriptor: td) else { return false }
        var bytes: [UInt8] = row.flatMap { [$0, $0, $0, 255] }
        texture.replace(
            region: MTLRegionMake2D(0, 0, row.count, 1), mipmapLevel: 0, withBytes: &bytes, bytesPerRow: row.count * 4
        )
        r.photo = texture
        return true
    }

    func render(_ dither: Int, _ colors: Int, _ size: Int, w: Int, h: Int) -> [UInt8] {
        var u = comboUniforms(0, dither, w: w, h: h)
        u.view.w = 1
        u.look.z = Float(size)
        u.look.w = Float(colors)
        u.tune = SIMD4(0, 1, 0, 0)
        u.misc.w = 0
        u.setPalette(grey, colors: colors)
        guard let px = r.render(u, w: w, h: h) else { return [] }
        return stride(from: 0, to: px.count, by: 4).map { px[$0] }
    }

    var checks = [(String, Bool)]()
    let ramp: [UInt8] = [0, 1, 32, 64, 85, 96, 127, 128, 160, 170, 192, 224, 254, 255]
    for size in 1 ... 6 {
        guard strip(ramp, size) else { return [("dither strip allocation", false)] }
        let w = ramp.count * size
        for d in 5 ... 9 {
            for colors in 2 ... 5 {
                let red = render(d, colors, size, w: w, h: size)
                var ink = [Int](repeating: 0, count: ramp.count)
                for (i, v) in red.enumerated() {
                    ink[(i % w) / size] += Int(v)
                }
                let ok = ink.first == 0 && ink.last == 255 * size * size
                    && ink == ink.sorted() && (size > 1 || Set(red).count == colors)
                checks.append(("\(kDitherNames[d]) monotone ramp, size \(size), \(colors) colours", ok))
            }
        }
    }

    // At native atlas resolution each quarter step adds exactly 16 marks.
    guard let ascii = kDitherNames.firstIndex(of: "ASCII"), strip([0, 64, 128, 192, 255], 8)
    else { return [("ASCII strip allocation", false)] }
    let marks = render(ascii, 5, 8, w: 40, h: 8)
    var counts = [Int](repeating: 0, count: 5)
    for (i, value) in marks.enumerated() where value > 0 {
        counts[(i % 40) / 8] += 1
    }
    checks.append(("ASCII samples the whole atlas", counts == [0, 16, 32, 48, 64]))

    guard strip([88], 1) else { return [("Bayer strip allocation", false)] }
    var ranks = [0]
    for period in [2, 4, 8, 16] {
        let name = "Bayer \(period)"
        guard let d = kDitherNames.firstIndex(of: name) else { return [("\(name) registered", false)] }
        let red = render(d, 2, 1, w: period, h: 4_096)
        // Tile the smaller matrix into quadrants to check orientation as well as periodicity.
        let half = period / 2
        ranks = (0 ..< period * period).map { i in
            let x = i % period, y = i / period
            let quadrant = [0, 2, 3, 1][2 * (y / half) + x / half]
            return 4 * ranks[(y % half) * half + x % half] + quadrant
        }
        let tile: [UInt8] = ranks.map { rank in
            let threshold = (Double(rank) + 0.5) / Double(period * period)
            return threshold + 88.0 / 255 >= 1 ? 255 : 0
        }
        let ok = red.count == period * 4_096 && red.indices.allSatisfy { red[$0] == tile[$0 % tile.count] }
        checks.append(("\(name) repeats its reference matrix down a tall display", ok))
    }
    return checks + scaledFieldChecks(r)
}

private func scaledFieldChecks(_ r: DishRenderer) -> [(String, Bool)] {
    let w = 317, h = 175
    var ready = false
    r.field.configure(true) { ready = true }
    defer { r.field.configure(false) {} }
    let deadline = Date().addingTimeInterval(10)
    while !ready, Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.01))
    }
    guard ready else { return [("scaled wallpaper pipeline is ready", false)] }
    var checks = [(String, Bool)]()
    for name in ["Drift", "Kerr", "Cygnus", "Echo", "Wake", "Crust"] {
        guard let shape = kShapeNames.firstIndex(of: name) else { return [(name, false)] }
        var u = comboUniforms(shape, 5, w: w, h: h)
        u.look.w = 2
        u.setPalette([.zero, .one], colors: 2)
        let bytes = r.render(u, w: w, h: h) ?? []
        let red = stride(from: 0, to: bytes.count, by: 4).map { bytes[$0] }
        checks.append((
            "\(name) scales the field and keeps the two-colour dither at display resolution",
            r.field.texture?.width == 106 && r.field.texture?.height == 59 &&
                red.count == w * h && Set(red) == [0, 255]
        ))
        u.look.z = 1
        _ = r.render(u, w: w, h: h)
        checks.append(("\(name) releases the smaller field at size one", r.field.texture == nil))
    }
    for name in ["Pipes", "Protodisk", "Magnetar"] {
        guard let shape = kShapeNames.firstIndex(of: name) else { return [(name, false)] }
        let u = comboUniforms(shape, 3, w: w, h: h)
        checks.append(("\(name) keeps its geometry at native resolution", r.field.sampleSize(u).view == u.view))
    }
    return checks
}
