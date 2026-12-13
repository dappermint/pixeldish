import SwiftUI

private typealias ViewState<Value> = State<Value>

struct DisplayControls: View {
    @ObservedObject var model: EditorModel
    @ViewState private var switchingTo: DisplayChoice?

    private var isMain: Bool { model.selectedID == model.displays.first?.id }
    private var followsMain: Bool { model.mirrorOnApply || (model.mirrored && !model.isDirty) }

    private var status: String {
        if isMain { return "Main display" }
        if model.mirrorOnApply { return "Will mirror main display" }
        if followsMain { return "Mirroring main display" }
        if model.mirrored { return "Will use its own wallpaper" }
        return "Independent wallpaper"
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.displays.first(where: { $0.id == model.selectedID })?.name ?? "No display")
                    .font(.headline).lineLimit(1)
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if !isMain, !followsMain {
                Button("Mirror Main Display") { model.app?.mirrorMain() }
                    .help("Preview the main wallpaper. Choose Set Wallpaper to keep the displays linked.")
            }
            Button("Displays…", systemImage: "display.2") { model.choosingDisplay.toggle() }
                .controlSize(.large)
                .popover(isPresented: $model.choosingDisplay, arrowEdge: .bottom) {
                    DisplayList(model: model) { display in
                        model.choosingDisplay = false
                        guard display.id != model.selectedID else { return }
                        if model.isDirty {
                            switchingTo = display
                        } else {
                            model.app?.selectDisplay(display.id)
                        }
                    }
                }
        }
        .alert("Switch to \(switchingTo?.name ?? "another display")?", isPresented: Binding(
            get: { switchingTo != nil },
            set: { if !$0 { switchingTo = nil } }
        ), presenting: switchingTo) { display in
            Button("Keep Preview") { model.app?.selectDisplay(display.id, keepingPreview: true) }
            Button("Discard Edits", role: .destructive) { model.app?.selectDisplay(display.id) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Discarding edits loads that display’s wallpaper. Your desktop stays unchanged.")
        }
    }
}

private struct DisplayList: View {
    @ObservedObject var model: EditorModel
    @ViewState private var thumbnails = GalleryThumbnails()
    let select: (DisplayChoice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Displays").font(.title3.bold())
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(model.displays) { display in row(display) }
                }
            }
            .frame(height: min(CGFloat(model.displays.count) * 60, 300))
            Divider()
            Text(model.displays.count == 1
                ? "Connect another display to give it a different wallpaper. New displays mirror the main display."
                : "Choose a display, then set a wallpaper to give it its own pattern.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 360)
    }

    private func row(_ display: DisplayChoice) -> some View {
        let main = model.displays.first?.id ?? ""
        let look = model.app?.assignments.look(for: display.id, main: main)
        let linked = model.app?.assignments.followsMain(display.id, main: main) == true
        let role = display.id == main ? "Main" : (linked ? "Mirrors main" : "Independent")
        let title = look?.photo != nil ? "Photo" : (look?.name ?? "No wallpaper set")
        let selected = model.selectedID == display.id
        return Button { select(display) } label: {
            HStack(spacing: 10) {
                if let look, look.photo == nil {
                    GalleryImage(look: look, thumbnails: thumbnails).frame(width: 64)
                } else {
                    Image(systemName: look == nil ? "display" : "photo")
                        .font(.title2).frame(width: 64).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(display.name).fontWeight(.medium)
                    Text("\(role) · \(title)").font(.caption).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
            }
            .padding(.horizontal, 10)
            .frame(height: 56)
            .background(selected ? Color.accentColor.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
