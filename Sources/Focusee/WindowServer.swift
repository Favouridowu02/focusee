import AppKit
import FocuseeCore

/// Reads the window stack. Needs no permission: only window titles and contents are protected.
enum WindowServer {
    private static let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]

    static func normalWindows() -> [WindowInfo] {
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  let id = info[kCGWindowNumber as String] as? UInt32,
                  let pid = info[kCGWindowOwnerPID as String] as? Int32,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            // Invisible helper windows don't count, but our own overlays do even while clear.
            let alpha = info[kCGWindowAlpha as String] as? Double ?? 1
            guard alpha > 0 || pid == getpid() else { return nil }
            return WindowInfo(id: id, pid: pid, frame: frame)
        }
    }

    /// Just the window numbers in order; much cheaper, for noticing that something changed.
    static func fingerprint() -> [Int] {
        (NSWindow.windowNumbers(options: .allApplications) ?? []).map(\.intValue)
    }
}
