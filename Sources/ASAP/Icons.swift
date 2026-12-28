import AppKit

/// The SVGs in Assets/icons, which bundle.sh copies into the app: exported from the Figma design, or from lucide.dev where it has none.
enum Icons {
    static func load(_ name: String, in folder: URL? = Bundle.main.resourceURL) -> NSImage? {
        folder.flatMap { NSImage(contentsOf: $0.appending(path: "\(name).svg")) }
    }

    /// A provider's logo, the one raster kind here: the design has no vector of them.
    static func logo(_ name: String, in folder: URL? = Bundle.main.resourceURL) -> NSImage? {
        folder.flatMap { NSImage(contentsOf: $0.appending(path: "\(name).png")) }
    }

    static let chatMascot = load("chat-mascot")
    static let send = load("send")
    static let copy = load("copy")
    private static var sized: [String: NSImage] = [:]   // the pad redraws on every touch frame

    /// An icon at `side` points, tinted like the system symbols beside it.
    static func template(_ name: String, _ side: CGFloat) -> NSImage? {
        let key = "\(name) \(side)"
        if let image = sized[key] { return image }
        let image = load(name)
        image?.isTemplate = true
        image?.size = NSSize(width: side, height: side)
        sized[key] = image
        return image
    }
}
