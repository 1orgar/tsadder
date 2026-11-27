import Foundation
import AppKit

public final class DefaultAppHelper {
    public static let shared = DefaultAppHelper()

    public var currentBundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "com.kirill.TSAdder"
    }

    /// Checks if this app is currently registered as the default handler for magnet links
    public func isDefaultMagnetHandler() -> Bool {
        guard let testURL = URL(string: "magnet:?xt=urn:btih:0000000000000000000000000000000000000000"),
              let appURL = NSWorkspace.shared.urlForApplication(toOpen: testURL),
              let bundle = Bundle(url: appURL) else {
            return false
        }
        return bundle.bundleIdentifier?.caseInsensitiveCompare(currentBundleIdentifier) == .orderedSame
    }

    /// Sets this app as the default handler for magnet links using modern NSWorkspace API
    public func setDefaultMagnetHandler() async throws {
        let appURL = Bundle.main.bundleURL
        try await NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "magnet")
    }
}
