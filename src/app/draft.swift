import SwiftUI

final class EditorModel: ObservableObject {
    weak var app: AppDelegate?
    weak var preview: DishRenderer?
    @Published var displays: [DisplayChoice] = []
    @Published var selectedID = ""
    @Published var mirrored = false
    @Published var choosingPattern = false
    @Published var choosingDisplay = false
    @Published var playing = true
    @Published var message: String?
    @Published private(set) var draft = WallpaperLook(pattern: [:])
    private(set) var mirrorOnApply = false

    let undoManager = UndoManager()
    private var original = WallpaperLook(pattern: [:])
    private var dragStart: (look: WallpaperLook, mirror: Bool)?
    private var custom: [String]?

    var isDirty: Bool { mirrorOnApply || draft != original }

    func load(_ look: WallpaperLook, displayID: String, keepingPreview: Bool = false) {
        let previous = draft
        undoManager.removeAllActions()
        dragStart = nil
        message = nil
        selectedID = displayID
        original = look
        mirrorOnApply = false
        custom = look.pattern["custom"] as? [String]
        draft = look
        if keepingPreview { replaceDraft(previous, action: "Keep Preview") }
    }

    func newPattern(_ shape: String) {
        replaceDraft(WallpaperLook(["shape": shape, "seed": timeSeed()]), action: "New Pattern")
    }

    func stageMirror(_ look: WallpaperLook) {
        replaceDraft(look, action: "Mirror Main Display", mirror: true)
    }

    func replaceDraft(_ look: WallpaperLook, action: String = "Change Pattern", mirror: Bool = false) {
        guard look != draft || mirror != mirrorOnApply else { return }
        if dragStart == nil { registerUndo(draft, mirror: mirrorOnApply, action: action) }
        mirrorOnApply = mirror
        if message != nil { message = nil }
        if let colors = look.pattern["custom"] as? [String] { custom = colors }
        draft = look
    }

    // A drag can produce hundreds of preview frames, but is a single edit.
    func editingSlider(_ editing: Bool, label: String) {
        if editing {
            dragStart = (draft, mirrorOnApply)
        } else if let start = dragStart {
            dragStart = nil
            if start.look != draft || start.mirror != mirrorOnApply {
                registerUndo(start.look, mirror: start.mirror, action: "Change \(label)")
            }
        }
    }

    private func registerUndo(_ look: WallpaperLook, mirror: Bool, action: String) {
        undoManager.registerUndo(withTarget: self) { $0.replaceDraft(look, action: action, mirror: mirror) }
        undoManager.setActionName(action)
    }

    func set(_ key: String, _ value: Any, label: String) {
        var pattern = draft.pattern
        pattern["name"] = nil
        if key == "shape", value as? String != draft.shape { pattern["params"] = nil }
        if key == "palette", value as? String == "Custom" { pattern["custom"] = custom }
        if key == "custom" { pattern["palette"] = "Custom" }
        pattern[key] = value
        replaceDraft(WallpaperLook(pattern: pattern, photo: draft.photo), action: "Change \(label)")
    }

    var palettes: [String] {
        var names = kPalettes.map(\.0)
        if custom != nil, !names.contains("Custom") { names.append("Custom") }
        return names
    }

    var colors: [SIMD3<Float>] {
        if let hex = draft.pattern["custom"] as? [String] { return hex.compactMap(rgb) }
        return kPalettes[paletteIndex(draft.palette) ?? 1].1
    }
}
