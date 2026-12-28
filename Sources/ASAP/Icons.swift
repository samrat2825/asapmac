import AppKit

/// The SVGs in Assets/icons, which bundle.sh copies into the app: exported from the Figma design, or from lucide.dev where it has none.
enum Icons {
    static func load(_ name: String, in folder: URL? = Bundle.main.resourceURL) -> NSImage? {
        folder.flatMap { NSImage(contentsOf: $0.appending(path: "\(name).svg")) }
    }

    static let chatMascot = load("chat-mascot")
    static let send = load("send")
    static let copy = load("copy")
    /// Lucide's message-circle, tinted like the system symbols beside it.
    static func chat(_ side: CGFloat) -> NSImage? {
        let image = load("chat")
        image?.isTemplate = true
        image?.size = NSSize(width: side, height: side)
        return image
    }
}
