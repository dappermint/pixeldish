import AppKit

func dishIcon() -> NSImage {
    let image = NSImage(named: "DishTemplate")
        ?? NSImage(systemSymbolName: "antenna.radiowaves.left.and.right", accessibilityDescription: "Pixeldish")
        ?? NSImage()
    image.isTemplate = true
    return image
}

func dishIconChecks() -> Bool {
    let image = dishIcon()
    return Bundle.main.url(forResource: "AppIcon", withExtension: "icns") != nil
        && image.isTemplate && image.size == NSSize(width: 18, height: 16)
        && [1, 2].allSatisfy { scale in
            image.representations.contains { $0.pixelsWide == 18 * scale && $0.pixelsHigh == 16 * scale }
        }
}
