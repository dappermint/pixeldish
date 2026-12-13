import SwiftUI

private typealias ViewState<Value> = State<Value>

struct NewPatternView: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var searching: Bool
    @ViewState private var query = ""
    @ViewState private var hovered: String?
    @ViewState private var thumbnails = GalleryThumbnails()
    let onCreate: (String) -> Void

    private static let samples = kShapeNames.sorted().map { WallpaperLook(pattern: ["shape": $0, "seed": 2.1]) }

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = Self.samples.filter { term.isEmpty || $0.shape.localizedCaseInsensitiveContains(term) }
        VStack(spacing: 14) {
            HStack {
                Text("New Pattern").font(.title2.bold())
                Spacer()
                TextField("Search generators", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                    .focused($searching)
                    .onSubmit { if let first = matches.first { create(first.shape) } }
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                    ForEach(matches) { look in
                        Button { create(look.shape) } label: {
                            VStack(spacing: 5) {
                                GalleryImage(look: look, thumbnails: thumbnails)
                                    .overlay {
                                        if hovered == look.id {
                                            RoundedRectangle(cornerRadius: 5).strokeBorder(.tint, lineWidth: 2)
                                        }
                                    }
                                Text(look.shape).fontWeight(.medium)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { hovered = $0 ? look.id : nil }
                        .accessibilityLabel("Start a new \(look.shape) pattern")
                    }
                }
            }
            .id(term)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if matches.isEmpty { ContentUnavailableView.search(text: term) }
            }
            HStack {
                Text("Choose a generator to start a draft.").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 560, height: 420)
        .onAppear { searching = true }
    }

    private func create(_ shape: String) {
        onCreate(shape)
        dismiss()
    }
}
