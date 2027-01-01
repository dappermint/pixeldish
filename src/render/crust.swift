import Foundation
import Metal

// Stable recipe indices. Each case refers to one calculation, never a morph between phases.
enum CrustSample: Int, CaseIterable {
    case bcc, rods, fcc, slabs, alternate

    var label: String {
        switch self {
        case .bcc: "Clusters (BCC) · 0.060 fm⁻³"
        case .rods: "Rods · 0.065 fm⁻³"
        case .fcc: "Clusters (FCC) · 0.070 fm⁻³"
        case .slabs: "Slabs · 0.074 fm⁻³"
        case .alternate: "Alternate state · 0.074 fm⁻³"
        }
    }
}

struct CrustMesh: Decodable {
    let mesh: [Int]
    let spacing: Float
    let neutrons: Int
    let protons: Int
    let ranges: [[Float]]

    func upload(_ bytes: Data, device: MTLDevice) -> MTLTexture? {
        guard mesh.count == 3, mesh.allSatisfy({ (1 ... 128).contains($0) }),
              bytes.count == 4 * mesh.reduce(1, *), spacing > 0, ranges.count == 3,
              ranges.allSatisfy({ $0.count == 2 && $0[0] < $0[1] })
        else { return nil }
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type3D
        descriptor.width = mesh[0]
        descriptor.height = mesh[1]
        descriptor.depth = mesh[2]
        descriptor.pixelFormat = .rg16Unorm
        descriptor.storageMode = .shared
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        bytes.withUnsafeBytes { ptr in
            if let base = ptr.baseAddress {
                texture.replace(
                    region: MTLRegionMake3D(0, 0, 0, mesh[0], mesh[1], mesh[2]),
                    mipmapLevel: 0, slice: 0, withBytes: base,
                    bytesPerRow: 4 * mesh[0], bytesPerImage: 4 * mesh[0] * mesh[1]
                )
            }
        }
        return texture
    }

    // Map the selected density to the extrema over the entire volume, never per frame.
    func pack(_ u: inout Uniforms) {
        let index = min(max(Int(u.shp.1.x), 0), 2)
        let n: Float = index == 2 ? 0 : 1, p: Float = index == 1 ? 0 : 1
        let count = n * Float(neutrons) + p * Float(protons)
        let side = 2 * spacing
        let mean = count / (Float(mesh.reduce(1, *)) * side * side * side)
        let low = ranges[index][0], span = ranges[index][1] - low
        u.shp.0.x = (mean - low) / span
        u.shp.1 = SIMD4(n / span, p / span, -low / span, 1 / spacing)
    }
}

final class CrustVolume {
    private let device: MTLDevice
    private let directory: URL
    private static let shape = kShapeNames.firstIndex(of: "Crust")
    private var current: (sample: CrustSample, mesh: CrustMesh, texture: MTLTexture)?
    var texture: MTLTexture? { current?.texture }

    init(device: MTLDevice, shader: String) {
        self.device = device
        directory = URL(fileURLWithPath: shader).deletingLastPathComponent().appending(path: "Crust")
    }

    func prepare(_ u: inout Uniforms) -> Bool {
        guard u.view.w == 0, Int(u.look.x) == Self.shape else {
            current = nil
            return true
        }
        guard let sample = CrustSample(rawValue: Int(u.shp.0.x)) else { return false }
        if sample != current?.sample {
            let name = String(describing: sample)
            guard let data = try? Data(contentsOf: directory.appending(path: "mesh.json")),
                  let catalog = try? JSONDecoder().decode([String: CrustMesh].self, from: data),
                  let mesh = catalog[name],
                  let bytes = try? Data(contentsOf: directory.appending(path: "\(name).rg16")),
                  let texture = mesh.upload(bytes, device: device)
            else {
                FileHandle.standardError.write(Data("Pixeldish: couldn’t load Crust sample \(name)\n".utf8))
                return false
            }
            current = (sample, mesh, texture)
        }
        guard let current else { return false }
        current.mesh.pack(&u)
        return true
    }
}
