import SwiftUI

private typealias ViewState<Value> = State<Value>

struct EditorView: View {
    @ObservedObject var model: EditorModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("saved") private var savedData = Data()
    @ViewState private var library: [WallpaperLook] = []

    private var photo: Bool { model.draft.photo != nil }
    private var display: DisplayChoice? { model.displays.first { $0.id == model.selectedID } }

    var body: some View {
        let activeID = photo ? nil : model.draft.id
        let canSave = !photo && !library.contains { $0.id == activeID }
        HSplitView {
            VStack(spacing: 0) {
                Button {
                    model.choosingPattern = true
                } label: {
                    Label("New Pattern…", systemImage: "plus")
                        .fontWeight(.medium)
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .padding(12)
                Divider()
                GalleryView(
                    library: library,
                    activeID: activeID,
                    canReplace: canSave,
                    onApply: { model.replaceDraft(WallpaperLook(pattern: $0), action: "Select Pattern") },
                    onRename: { model.app?.renameSaved($0, to: $1) },
                    onDelete: { model.app?.deleteSaved($0) },
                    onReplace: { model.app?.saveDraft(replacing: $0) }
                )
            }
            .frame(minWidth: 220, idealWidth: 240, maxWidth: 270)
            VStack(spacing: 0) {
                preview
                Divider()
                Form {
                    source
                    colorControls
                    tuning
                    pattern
                }
                .formStyle(.grouped)
                .id(photo ? "Photo" : model.draft.shape)
                Divider()
                actions(canSave: canSave)
            }
            .frame(minWidth: 440, maxWidth: .infinity)
        }
        .frame(minWidth: 680, minHeight: 530)
        .sheet(isPresented: $model.choosingPattern) {
            NewPatternView(onCreate: model.newPattern)
        }
        .onChange(of: savedData, initial: true) { _, data in
            library = savedLooks(data).map(WallpaperLook.init)
        }
        .onChange(of: reduceMotion, initial: true) { _, on in
            if on { model.playing = false }
        }
    }

    private var preview: some View {
        VStack(spacing: 10) {
            DisplayControls(model: model)
            Color(nsColor: .underPageBackgroundColor)
                .aspectRatio(display?.aspect ?? 16 / 9, contentMode: .fit)
                .overlay {
                    LivePreview(look: model.draft, playing: model.playing && model.draft.animates) { [weak model] in
                        model?.preview = $0
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .containerRelativeFrame(.vertical) { height, _ in min(max(height * 0.27, 150), 220) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Wallpaper preview")
                .accessibilityValue(
                    "\(photo ? "Photo" : model.draft.shape), \(model.draft.palette), \(model.draft.dither)"
                )
            HStack {
                if model.draft.animates {
                    Button(
                        model.playing ? "Pause Preview" : "Play Preview",
                        systemImage: model.playing ? "pause.fill" : "play.fill"
                    ) { model.playing.toggle() }
                        .labelStyle(.iconOnly)
                        .help(model.playing ? "Pause Preview" : "Play Preview")
                }
                Text(photo ? "Photo" : model.draft.shape).font(.headline)
                if model.isDirty { Text("Edited").foregroundStyle(.secondary) }
                Spacer()
                Button("Revert") { model.app?.revertDraft() }.disabled(!model.isDirty)
                Button("Shuffle", systemImage: "shuffle") { model.app?.shuffleDraft() }
                    .help("Preview another pattern")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    @ViewBuilder private var source: some View {
        Section {
            HStack {
                if photo {
                    Button("Back to Generators") { model.replaceDraft(WallpaperLook(pattern: model.draft.pattern)) }
                } else {
                    picker("Shape", "shape", kShapeNames)
                }
                Spacer()
                Button(photo ? "Replace Photo…" : "Use Photo…", systemImage: "photo") { model.app?.pickPhoto() }
            }
            if photo {
                Text("Set Wallpaper keeps a local copy of this photo. You can export it as a PNG.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        let params = kShapeParams[model.draft.shape] ?? []
        if !photo, !params.isEmpty {
            Section(model.draft.shape) {
                parameterControls(params.filter { !$0.advanced })
                let advanced = params.filter(\.advanced)
                if !advanced.isEmpty {
                    DisclosureGroup("Advanced") { parameterControls(advanced) }
                }
                if model.draft.shape == "Crust" {
                    Text("The view scans calculated neutron and proton densities. Set Depth to 0 fm for one slice.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var colorControls: some View {
        Section("Colour") {
            picker("Dither", "dither", kDitherNames)
            picker("Palette", "palette", model.palettes)
            LabeledContent("Custom") {
                HStack(spacing: 6) {
                    ForEach(0 ..< 5, id: \.self) { i in
                        ColorPicker("Custom colour \(i + 1)", selection: customColor(i), supportsOpacity: false)
                            .labelsHidden()
                    }
                    Button("Palette from Photo…", systemImage: "photo.on.rectangle") { model.app?.pickPalettePhoto() }
                        .labelStyle(.iconOnly)
                        .help("Palette from Photo…")
                }
            }
            segmented("Colours", "colors", 2 ... 5)
            Toggle("Invert", isOn: binding("invert", false, "Invert"))
        }
    }

    private var tuning: some View {
        Section("Tuning") {
            segmented("Pixel Size", "pixelSize", 1 ... 6)
            if model.draft.supportsWarp { slider("Warp", "warp") }
            slider("Contrast", "contrast")
            slider("Grain", "grain")
            slider("Vignette", "vignette")
            if !photo { slider("Zoom", "zoom") }
            slider("Spread", "spread")
            if !photo { slider("Speed", "speed") }
        }
    }

    private var pattern: some View {
        Section("Pattern") {
            LabeledContent("Seed") {
                Text(String(format: "%.3f", model.draft.pattern["seed"] as? Double ?? 0))
                    .monospacedDigit().textSelection(.enabled)
                Button("Reseed") { model.set("seed", timeSeed(), label: "Seed") }
            }
            if !photo {
                LabeledContent("Pattern ID") {
                    Text(model.draft.id).font(.caption.monospaced()).textSelection(.enabled)
                }
            }
            HStack {
                Button("Copy Pattern") { model.app?.copyPattern() }.disabled(photo)
                Button("Paste Pattern") { model.app?.pastePattern() }
                Spacer()
                Button("View Still Frame") { model.app?.exportStill(save: false) }
            }
        }
    }

    private func actions(canSave: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let message = model.message { Text(message).font(.callout).textSelection(.enabled) }
            HStack {
                Button("Save Pattern") { model.app?.savePattern() }
                    .disabled(!canSave)
                    .help("Save a new pattern. To update an existing one, choose Replace with Preview in its menu.")
                Button("Export PNG…") { model.app?.exportStill(save: true) }
                Spacer()
                Button("Set Wallpaper") { model.app?.setWallpaper() }
                    .buttonStyle(.borderedProminent)
                    .disabled(display == nil)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

private extension EditorView {
    func binding<T>(_ key: String, _ fallback: T, _ label: String) -> Binding<T> {
        Binding(
            get: { model.draft.pattern[key] as? T ?? fallback },
            set: { model.set(key, $0, label: label) }
        )
    }

    func picker(_ label: String, _ key: String, _ options: [String]) -> some View {
        Picker(label, selection: binding(key, options[0], label)) {
            ForEach(options, id: \.self) { Text($0) }
        }
    }

    func customColor(_ i: Int) -> Binding<Color> {
        Binding(
            get: {
                let c = model.colors[i]
                return Color(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z))
            },
            set: { color in
                guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
                var colors = model.colors
                colors[i] = SIMD3(Float(c.redComponent), Float(c.greenComponent), Float(c.blueComponent))
                model.set("custom", colors.map(hexString), label: "Palette")
            }
        )
    }

    func segmented(_ label: String, _ key: String, _ range: ClosedRange<Int>) -> some View {
        LabeledContent(label) {
            Picker(label, selection: Binding(
                get: { (model.draft.pattern[key] as? NSNumber)?.intValue ?? range.lowerBound },
                set: { model.set(key, $0, label: label) }
            )) {
                ForEach(range, id: \.self) { Text("\($0)") }
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 245)
        }
    }

    func parameterControls(_ params: [ShapeParam]) -> some View {
        ForEach(params, id: \.key) { p in
            let values = binding("params", [String: Double](), p.label)
            let value = Binding(
                get: { values.wrappedValue[p.key] ?? p.def },
                set: { values.wrappedValue[p.key] = $0 }
            )
            if let choices = p.choices {
                Picker(p.label, selection: value) {
                    ForEach(choices.indices, id: \.self) { i in Text(choices[i]).tag(Double(i)) }
                }
            } else {
                slider(p.label, value, p.range)
            }
        }
    }

    func slider(_ label: String, _ key: String) -> some View {
        guard let range = kRanges[key] else { preconditionFailure("No range for \(key)") }
        return slider(label, binding(key, range.lowerBound, label), range)
    }

    func slider(_ label: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        let format = range.upperBound - range.lowerBound >= 10 ? "%.0f" : "%.2f"
        let formatted = String(format: format, value.wrappedValue)
        return LabeledContent(label) {
            HStack {
                Slider(value: value, in: range) { Text(label) } onEditingChanged: {
                    model.editingSlider($0, label: label)
                }
                .labelsHidden()
                .accessibilityValue(formatted)
                Text(formatted).monospacedDigit().foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing).accessibilityHidden(true)
            }
            .frame(maxWidth: 245)
        }
    }
}
