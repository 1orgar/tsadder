import Foundation
import AppKit

public enum ImageDataHelper {
    /// Converts raw image data or NSImage into a compact Base64 data URI suitable for TorrServer (`poster` field)
    public static func makePosterDataURI(from image: NSImage, maxDimension: CGFloat = 600, quality: CGFloat = 0.82) -> String? {
        let originalSize = image.size
        guard originalSize.width > 0, originalSize.height > 0 else { return nil }

        let scale = min(1.0, maxDimension / max(originalSize.width, originalSize.height))
        let targetSize = NSSize(
            width: max(1, round(originalSize.width * scale)),
            height: max(1, round(originalSize.height * scale))
        )

        let resized = NSImage(size: targetSize)
        resized.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(
            in: NSRect(origin: .zero, size: targetSize),
            from: NSRect(origin: .zero, size: originalSize),
            operation: .copy,
            fraction: 1.0
        )
        resized.unlockFocus()

        guard let tiffData = resized.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let jpegData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: quality]) else {
            return nil
        }

        return "data:image/jpeg;base64,\(jpegData.base64EncodedString())"
    }

    public static func makePosterDataURI(fromFileURL fileURL: URL) -> String? {
        guard let data = try? Data(contentsOf: fileURL),
              let image = NSImage(data: data) else {
            return nil
        }
        return makePosterDataURI(from: image)
    }

    /// Decodes a `data:image/...;base64,...` string into an `NSImage` for local preview rendering
    public static func decodeDataURI(_ uri: String) -> NSImage? {
        guard uri.lowercased().hasPrefix("data:image"),
              let commaIdx = uri.firstIndex(of: ",") else {
            return nil
        }
        let base64Part = String(uri[uri.index(after: commaIdx)...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = Data(base64Encoded: base64Part, options: .ignoreUnknownCharacters) else {
            return nil
        }
        return NSImage(data: data)
    }
}
