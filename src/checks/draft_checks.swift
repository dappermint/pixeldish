import Foundation

func draftChecks() -> [(String, Bool)] {
    let model = EditorModel()
    let start = WallpaperLook(pattern: ["shape": "Kerr", "params": ["inclination": 24]])
    let before = patternID(currentPattern()), custom = PhotoPalette.stored()
    model.load(start, displayID: "main")
    model.editingSlider(true, label: "Contrast")
    model.set("contrast", 1.2, label: "Contrast")
    model.set("contrast", 1.4, label: "Contrast")
    model.editingSlider(false, label: "Contrast")
    let edited = model.draft
    model.undoManager.undo()
    let reversed = model.draft == start && !model.isDirty && !model.undoManager.canUndo
    model.undoManager.redo()
    let redone = model.draft == edited && model.isDirty
    model.set("shape", "Binary", label: "Shape")
    let inclination = (model.draft.pattern["params"] as? [String: Double])?["inclination"]
    let colors = ["#001122", "#334455", "#667788", "#99aabb", "#ddeeff"]
    model.set("custom", colors, label: "Palette")
    model.set("palette", "Nord", label: "Palette")
    model.set("palette", "Custom", label: "Palette")
    let restored = model.colors.map(hexString) == colors
    let photo = URL(fileURLWithPath: "/tmp/preview-only.png")
    model.load(WallpaperLook(pattern: [:], photo: photo), displayID: "second")
    let cleared = !model.isDirty && !model.undoManager.canUndo && !model.undoManager.canRedo
    model.set("invert", true, label: "Invert")
    return mirrorDraftChecks() + newPatternChecks() + [
        ("one undo reverses a whole slider drag", reversed && redone),
        ("changing shapes clears previous shape parameters", inclination == 75),
        ("custom colours survive switching between palettes", restored),
        ("loading a display clears draft history", cleared && model.selectedID == "second"),
        ("tuning a photo retains its source", model.draft.photo == photo && model.isDirty),
        (
            "draft edits leave wallpaper settings untouched",
            patternID(currentPattern()) == before &&
                PhotoPalette.stored() == custom
        )
    ]
}

private func mirrorDraftChecks() -> [(String, Bool)] {
    let model = EditorModel()
    let look = WallpaperLook(pattern: ["shape": "Echo"])
    model.load(look, displayID: "secondary")
    model.stageMirror(look)
    let staged = model.mirrorOnApply && model.isDirty
    model.undoManager.undo()
    let undone = !model.mirrorOnApply && !model.isDirty
    model.undoManager.redo()
    model.editingSlider(true, label: "Zoom")
    model.set("zoom", 1.2, label: "Zoom")
    model.editingSlider(false, label: "Zoom")
    let customized = !model.mirrorOnApply && model.isDirty
    model.undoManager.undo()
    let restored = model.mirrorOnApply && model.draft == look
    model.load(look, displayID: "main")
    return [
        ("mirroring is undoable even with identical looks", staged && undone),
        ("custom edits undo back to staged mirroring", customized && restored),
        ("changing displays clears staged mirroring", !model.mirrorOnApply && !model.isDirty)
    ]
}

private func newPatternChecks() -> [(String, Bool)] {
    let model = EditorModel()
    let photo = WallpaperLook(pattern: ["name": "Example", "invert": true], photo: URL(fileURLWithPath: "/tmp/example"))
    let target = WallpaperLook(["shape": "Drift"])
    model.load(photo, displayID: "main")
    model.newPattern("Echo")
    let fresh = model.draft
    let valid = fresh.shape == "Echo" && fresh.photo == nil && fresh.pattern["name"] == nil
        && fresh.pattern["invert"] as? Bool == false && model.isDirty
    model.undoManager.undo()
    let restored = model.draft == photo && !model.isDirty
    model.undoManager.redo()
    model.load(target, displayID: "second", keepingPreview: true)
    let carried = model.draft == fresh && model.selectedID == "second" && model.isDirty
    model.undoManager.undo()
    let undone = model.draft == target && !model.isDirty && !model.undoManager.canUndo
    model.stageMirror(photo)
    model.load(target, displayID: "main", keepingPreview: true)
    return [
        ("new pattern uses generator defaults and drops the photo", valid),
        ("undoing a new pattern recovers the previous draft", restored),
        ("keeping a preview moves it to the chosen display", carried),
        ("undo after switching restores the destination wallpaper", undone),
        (
            "carrying a preview keeps the photo but does not transfer a mirror link",
            model.draft == photo && !model.mirrorOnApply
        )
    ]
}
