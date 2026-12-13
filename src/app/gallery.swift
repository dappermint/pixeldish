import SwiftUI

// Select SwiftUI's property wrapper. The State macro in newer SDKs starts
// a compiler plugin sandbox that cannot nest inside a Nix build.
private typealias ViewState<Value> = State<Value>

struct WallpaperLook: Identifiable, Equatable {
    let pattern: [String: Any]
    let id: String
    var photo: URL?

    init(pattern: [String: Any], photo: URL? = nil) {
        self.pattern = normalizePattern(pattern)
        id = patternID(self.pattern)
        self.photo = photo
    }

    init(_ raw: [String: Any]) { self.init(pattern: raw) }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id && lhs.photo == rhs.photo }

    var speed: Float { (pattern["speed"] as? NSNumber)?.floatValue ?? 0 }

    var name: String { pattern["name"] as? String ?? shape }
    var shape: String { pattern["shape"] as? String ?? "Drift" }
    var palette: String { pattern["palette"] as? String ?? "Dusk" }
    var dither: String { pattern["dither"] as? String ?? "Bayer 8" }

    func variations(_ axis: VariationAxis) -> [WallpaperLook] {
        let original = axis == .palette ? palette : dither
        let alternatives = axis == .palette ? ["Dracula", "Ember", "Nord", "Moss"] : [
            "Bayer 4",
            "Bayer 8",
            "R2",
            "Smooth"
        ]
        return [self] + alternatives.filter { $0 != original }.prefix(3).map { value in
            var variant = pattern
            variant[axis.rawValue] = value
            return WallpaperLook(variant)
        }
    }

    static let presets: [WallpaperLook] = {
        let wake: [String: Any] = ["shape": "Wake", "seed": 2.1, "pixelSize": 1, "grain": 0, "vignette": 0.15]
        return [
            [
                "name": "Light Echo", "shape": "Echo", "palette": "Void", "dither": "Bayer 8",
                "seed": 128.641, "pixelSize": 1, "grain": 0, "vignette": 0, "warp": 0.5
            ],
            wake.merging(["name": "Dracula Wake", "palette": "Dracula", "dither": "Bayer 4"]) { _, new in new },
            wake.merging(["name": "Ember Wake", "palette": "Ember", "dither": "Bayer 8"]) { _, new in new },
            [
                "name": "Iris Cells",
                "shape": "Voronoi",
                "palette": "Iris",
                "dither": "Bayer 16",
                "seed": 397.996,
                "warp": 0.2039,
                "zoom": 0.7
            ],
            ["name": "Van Helsing Pipes", "shape": "Pipes", "palette": "Van Helsing", "seed": 17.2, "pixelSize": 1],
            ["name": "Dust Lanes", "shape": "Protodisk", "palette": "Ember", "seed": 2.1, "pixelSize": 1],
            ["name": "Magnetar Flare", "shape": "Magnetar", "palette": "Mocha", "seed": 2.1, "pixelSize": 1]
        ].map(WallpaperLook.init)
    }()

    func thumbnailUniforms() -> Uniforms { uniforms(w: 384, h: 216, time: 24 * speed) }

    func uniforms(w: Int, h: Int, time: Float) -> Uniforms {
        func number(_ key: String) -> Float { (pattern[key] as? NSNumber)?.floatValue ?? 0 }
        let shapeIndex = kShapeNames.firstIndex(of: shape) ?? 0
        let colors = pattern["colors"] as? Int ?? 5
        var u = Uniforms()
        u.look = SIMD4(
            Float(shapeIndex),
            Float(kDitherNames.firstIndex(of: dither) ?? 3),
            number("pixelSize"),
            Float(colors)
        )
        u.tune = SIMD4(number("warp"), number("contrast"), number("grain"), number("vignette"))
        u.misc = SIMD4(
            number("seed"),
            pattern["invert"] as? Bool == true ? 1 : 0,
            time,
            number("spread")
        )
        u.view = SIMD4(Float(w), Float(h), number("zoom"), photo == nil ? 0 : 1)
        let params = pattern["params"] as? [String: Double] ?? [:]
        u.setParams(shapeIndex) { params[$0.key] ?? $0.def }
        if let hex = pattern["custom"] as? [String] {
            u.setPalette(PhotoPalette.sorted(hex.compactMap(rgb)), colors: colors)
        } else {
            u.setPalette(kPalettes[paletteIndex(palette) ?? 1].1, colors: colors)
        }
        return u
    }
}

// Thumbnails share one offscreen renderer and never advance the editor or desktop.
actor GalleryThumbnails {
    private var lastTime: Float?
    private lazy var renderer = DishRenderer(shader: kShaderPath)
    private let cache = NSCache<NSString, CGImage>()

    init() {
        cache.totalCostLimit = 24 * 1_024 * 1_024
    }

    func image(id: String, uniforms: Uniforms) -> CGImage? {
        if let cached = cache.object(forKey: id as NSString) { return cached }
        guard !Task.isCancelled, let renderer else { return nil }
        // Reuse the same simulated frame across palette and dither variations.
        if lastTime != uniforms.misc.z {
            renderer.particles.clear()
            renderer.wake.clear()
        }
        lastTime = uniforms.misc.z
        let w = Int(uniforms.view.x), h = Int(uniforms.view.y)
        guard let pixels = renderer.render(uniforms, w: w, h: h), let image = cgImage(pixels, w: w, h: h)
        else { return nil }
        cache.setObject(image, forKey: id as NSString, cost: image.bytesPerRow * image.height)
        return image
    }
}

struct GalleryView: View {
    @AppStorage("saved") private var savedData = Data()
    @ViewState private var saved: [WallpaperLook] = []
    @ViewState private var renaming: WallpaperLook?
    @ViewState private var varying: WallpaperLook?
    @ViewState private var deleting: WallpaperLook?
    @ViewState private var thumbnails = GalleryThumbnails()
    let activeID: String?
    let onApply: ([String: Any]) -> Void
    let onRename: (String, String) -> Void
    let onDelete: (String) -> Void

    var body: some View {
        // A saved preset still has the same pattern ID. Give it one selectable row.
        let presets = WallpaperLook.presets.filter { preset in !saved.contains { $0.id == preset.id } }
        let selection = Binding<String?>(get: { activeID }, set: { id in
            if let id, let look = (saved + presets).first(where: { $0.id == id }) { onApply(look.pattern) }
        })
        List(selection: selection) {
            Section("Presets") {
                ForEach(presets) { look in row(look, saved: false) }
            }
            Section("Saved") {
                if saved.isEmpty {
                    Text("Use Save Look to add a favourite.").font(.callout).foregroundStyle(.secondary)
                }
                ForEach(saved) { look in row(look, saved: true) }
            }
        }
        .listStyle(.sidebar)
        .accessibilityLabel("Library")
        .onChange(of: savedData, initial: true) { _, data in saved = savedLooks(data).map(WallpaperLook.init) }
        .sheet(item: $renaming) { look in
            RenameLookView(name: look.name) { onRename(look.id, $0) }
        }
        .sheet(item: $varying) { look in
            VariationsView(activeID: activeID, base: look, thumbnails: thumbnails, onApply: onApply)
        }
        .alert("Delete saved look?", isPresented: Binding(
            get: { deleting != nil },
            set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { look in
            Button("Delete", role: .destructive) { onDelete(look.id) }
            Button("Cancel", role: .cancel) {}
        } message: { look in
            Text("“\(look.name)” will be removed from your library.")
        }
    }

    private func row(_ look: WallpaperLook, saved: Bool) -> some View {
        let managed = saved && Config.managedIDs.contains(look.id)
        return HStack(spacing: 8) {
            GalleryImage(look: look, thumbnails: thumbnails).frame(width: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(look.name).fontWeight(.medium)
                Text(managed ? "Managed · \(look.palette)" : look.palette)
                    .font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Menu {
                Button("Variations…") { varying = look }
                if saved, !managed {
                    Divider()
                    Button("Rename…") { renaming = look }
                    Button("Delete…", role: .destructive) { deleting = look }
                }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Options for \(look.name)")
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .help("Preview \(look.name) · \(look.shape) · \(look.palette) · \(look.dither)")
        .tag(look.id)
    }
}

enum VariationAxis: String {
    case palette, dither
}

private struct VariationsView: View {
    @Environment(\.dismiss) private var dismiss
    @ViewState private var axis = VariationAxis.palette
    let activeID: String?
    let base: WallpaperLook
    let thumbnails: GalleryThumbnails
    let onApply: ([String: Any]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(base.name) variations").font(.title2.bold())
            Picker("Compare", selection: $axis) {
                Text("Palette").tag(VariationAxis.palette)
                Text("Dither").tag(VariationAxis.dither)
            }
            .pickerStyle(.segmented)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(base.variations(axis)) { look in
                    let title = axis == .palette ? look.palette : look.dither
                    let label = look.id == base.id ? "\(title) (original)" : title
                    Button {
                        onApply(look.pattern)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            GalleryImage(look: look, thumbnails: thumbnails)
                            HStack {
                                Text(label).font(.headline)
                                if activeID == look.id {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                                }
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Preview \(label) variation")
                    .accessibilityAddTraits(activeID == look.id ? .isSelected : [])
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}

private struct RenameLookView: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editingName: Bool
    @ViewState var name: String
    let onRename: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Rename look").font(.headline)
            TextField("Name", text: $name).focused($editingName)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Rename") {
                    onRename(name)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 320)
        .onAppear { editingName = true }
    }
}

private struct GalleryImage: View {
    let look: WallpaperLook
    let thumbnails: GalleryThumbnails
    @ViewState private var image: CGImage?
    @ViewState private var failed = false

    var body: some View {
        Color(nsColor: .underPageBackgroundColor)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1).resizable()
                } else if failed {
                    Image(systemName: "photo.badge.exclamationmark")
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .accessibilityHidden(true)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .task(id: look.id) {
                let preview = await thumbnails.image(id: look.id, uniforms: look.thumbnailUniforms())
                guard !Task.isCancelled else { return }
                image = preview
                failed = preview == nil
            }
    }
}
