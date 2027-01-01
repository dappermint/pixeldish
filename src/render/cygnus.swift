// Cygnus rotates the camera around a fixed Roche surface. Solve for its inner
// Lagrange point and polar gravity once per set of controls, in shader units.
func cygnusParameters(mass: Float, temperature: Float) -> SIMD4<Float> {
    let separation: Float = 40 // must match sep in fieldOf
    let omega2 = (mass + 1) / (separation * separation * separation)
    let star = -separation / (mass + 1), hole = separation * mass / (mass + 1)

    // The derivative of the potential decreases through zero between the bodies.
    var lo = star + 1, hi = hole - 1
    for _ in 0 ..< 24 {
        let x = (lo + hi) / 2, ds = x - star, db = hole - x
        if mass / (ds * ds) - 1 / (db * db) - omega2 * x > 0 { lo = x } else { hi = x }
    }
    let l1 = lo
    let surface = -mass / (l1 - star) - 1 / (hole - l1) - 0.5 * omega2 * l1 * l1

    // Find that equipotential along the star's spin axis, then its gradient.
    let span = hole - star
    lo = 1
    hi = l1 - star
    for _ in 0 ..< 16 {
        let z = (lo + hi) / 2, db = (span * span + z * z).squareRoot()
        if -mass / z - 1 / db - 0.5 * omega2 * star * star < surface { lo = z } else { hi = z }
    }
    let db = (span * span + lo * lo).squareRoot(), cube = db * db * db
    let gx = -span / cube - omega2 * star, gz = mass / (lo * lo) + lo / cube
    return SIMD4(temperature, l1, surface, (gx * gx + gz * gz).squareRoot())
}
