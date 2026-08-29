import Foundation
import CoreServices
import AppKit

public final class DefaultAppHelper {
    public static let shared = DefaultAppHelper()

    public var currentBundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "com.kirill.TSAdder"
    }

    /// Checks if this app is currently registered as the default handler for magnet links
    public func isDefaultMagnetHandler() -> Bool {
        if let testURL = URL(string: "magnet:?xt=urn:btih:0000000000000000000000000000000000000000"),
           let appURL = NSWorkspace.shared.urlForApplication(toOpen: testURL),
           let bundle = Bundle(url: appURL) {
            return bundle.bundleIdentifier?.caseInsensitiveCompare(currentBundleIdentifier) == .orderedSame
        }
        return false
    }

    /// Sets this app as the default handler for magnet links
    @discardableResult
    public func setDefaultMagnetHandler() -> Bool {
        let status = LSSetDefaultHandlerForURLScheme("magnet" as CFString, currentBundleIdentifier as CFString)
        return status == noErr
    }
}
